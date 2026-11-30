//
//  PDFPortfolio.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Adobe PDF portfolios (PDF "collections"): a PDF whose only page is a
//  cover that says "open this PDF portfolio in Acrobat X", with the real
//  documents stored inside as embedded files. Agencies produce them when
//  they export a mail folder or bundle a release in Acrobat. Preview,
//  Quick Look and every other app show only the cover.
//
//  This reads a portfolio with Core Graphics (the catalog's /Collection
//  and its /Names /EmbeddedFiles tree), and builds one ordinary PDF of the
//  documents inside, in the portfolio's own order, with a bookmark per
//  document. Files attached to a document inside (an email's attachments,
//  as paper-clip annotations) follow it, bookmarked beneath it. Files that
//  can't become pages (spreadsheets, Word files, email) come back
//  separately so they can be kept as files of their own.
//  Nothing here writes to disk.
//

import AppKit
import CoreGraphics
import CoreText
import Foundation
import PDFKit
import UniformTypeIdentifiers

nonisolated enum PDFPortfolio {
    /// One file stored inside a portfolio.
    struct EmbeddedFile: Sendable, Equatable {
        /// The name the portfolio shows for it.
        var name: String
        var data: Data
        var modifiedAt: Date?
    }

    /// A portfolio, taken apart.
    struct Unpacked: Sendable {
        /// One PDF of every document that can be shown as pages, in the
        /// portfolio's order, with a bookmark per document; nil when no
        /// file inside could be shown as pages.
        var readablePDF: Data?
        /// Names of the documents in `readablePDF`, in order.
        var documentNames: [String]
        /// Files that can't be shown as pages, to keep as files of their own.
        var otherFiles: [EmbeddedFile]
    }

    /// Portfolios inside portfolios are opened this deep, no deeper.
    static let maximumNesting = 3
    /// A name tree deeper than this is malformed (or hostile); stop.
    private static let maximumTreeDepth = 32

    // MARK: Detection

    /// True for a PDF portfolio: a catalog with a /Collection and at least
    /// one embedded file. An ordinary PDF with an attachment isn't one.
    static func isPortfolio(_ document: CGPDFDocument) -> Bool {
        guard let catalog = unlockedCatalog(of: document) else { return false }
        var collection: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(catalog, "Collection", &collection) else { return false }
        return embeddedFilesTree(in: catalog) != nil
    }

    static func isPortfolio(data: Data) -> Bool {
        guard let document = document(from: data) else { return false }
        return isPortfolio(document)
    }

    /// Reads only what detection needs; a large file isn't loaded.
    static func isPortfolio(at url: URL) -> Bool {
        guard let document = CGPDFDocument(url as CFURL) else { return false }
        return isPortfolio(document)
    }

    // MARK: Reading

    /// The files stored in a PDF's /EmbeddedFiles tree, in the order a
    /// portfolio's /Sort asks for (name-tree order when it sets none).
    static func embeddedFiles(in document: CGPDFDocument) -> [EmbeddedFile] {
        guard let catalog = unlockedCatalog(of: document),
              let tree = embeddedFilesTree(in: catalog) else { return [] }
        var specs: [CGPDFDictionaryRef] = []
        collectFileSpecs(in: tree, into: &specs, depth: 0)

        var entries: [(file: EmbeddedFile, spec: CGPDFDictionaryRef, position: Int)] = []
        for (position, spec) in specs.enumerated() {
            guard let file = embeddedFile(from: spec) else { continue }
            entries.append((file, spec, position))
        }

        var collection: CGPDFDictionaryRef?
        if CGPDFDictionaryGetDictionary(catalog, "Collection", &collection), let collection {
            let keys = sortKeys(in: collection)
            if !keys.isEmpty {
                entries.sort { lhs, rhs in
                    for key in keys {
                        let order = compare(
                            sortValue(key.field, of: lhs.spec, file: lhs.file, collection: collection),
                            sortValue(key.field, of: rhs.spec, file: rhs.file, collection: collection)
                        )
                        if order != .orderedSame {
                            return key.ascending ? order == .orderedAscending : order == .orderedDescending
                        }
                    }
                    return lhs.position < rhs.position
                }
            }
        }
        return entries.map(\.file)
    }

    /// Takes a portfolio apart. Nil when `data` isn't a portfolio.
    static func unpack(data: Data, title: String = "") -> Unpacked? {
        guard let document = document(from: data), isPortfolio(document) else { return nil }
        let files = flatten(embeddedFiles(in: document), depth: 1)
        return assemble(files, title: title)
    }

    /// A portfolio's documents as one PDFDocument, for reading its text;
    /// any other PDF comes back as it is.
    static func readableDocument(_ document: PDFDocument) -> PDFDocument {
        guard let reference = document.documentRef, isPortfolio(reference) else { return document }
        let files = flatten(embeddedFiles(in: reference), depth: 1)
        guard let data = assemble(files, title: "").readablePDF,
              let readable = PDFDocument(data: data) else { return document }
        return readable
    }

    // MARK: Assembling

    /// Opens portfolios nested inside the portfolio, so their documents
    /// take their place in order. Too-deep ones stay as they are.
    private static func flatten(_ files: [EmbeddedFile], depth: Int) -> [EmbeddedFile] {
        files.flatMap { file -> [EmbeddedFile] in
            guard depth < maximumNesting, isPDF(file),
                  let nested = document(from: file.data), isPortfolio(nested) else { return [file] }
            return flatten(embeddedFiles(in: nested), depth: depth + 1)
        }
    }

    private static func assemble(_ files: [EmbeddedFile], title: String) -> Unpacked {
        let merged = PDFDocument()
        let outline = PDFOutline()
        var names: [String] = []
        var others: [EmbeddedFile] = []
        // Copied pages can still lean on their source; keep each open
        // until the merged PDF is written.
        var sources: [PDFDocument] = []
        defer { withExtendedLifetime(sources) {} }

        /// Adds a file's pages with a bookmark under `parent`. Files
        /// attached to it (an email's attachments, typically) follow it,
        /// bookmarked beneath it. False when it can't be shown as pages.
        func append(_ file: EmbeddedFile, under parent: PDFOutline, depth: Int) -> Bool {
            let start = merged.pageCount
            var attached: [EmbeddedFile] = []
            if isPDF(file), let source = PDFDocument(data: file.data), unlock(source) {
                sources.append(source)
                // Read before copying pages: PDFKit's edits reach the source.
                attached = document(from: file.data).map(attachedFiles(in:)) ?? []
                for index in 0..<source.pageCount {
                    guard let page = source.page(at: index)?.copy() as? PDFPage else { continue }
                    // A copied paper clip loses its file; the file follows
                    // as pages or as a file of its own instead.
                    for annotation in page.annotations where annotation.type == "FileAttachment" {
                        page.removeAnnotation(annotation)
                    }
                    merged.insert(page, at: merged.pageCount)
                }
            } else if isImage(file), let image = NSImage(data: file.data), let page = PDFPage(image: image) {
                merged.insert(page, at: merged.pageCount)
            }
            guard merged.pageCount > start, let first = merged.page(at: start) else { return false }
            let bookmark = PDFOutline()
            bookmark.label = file.name
            bookmark.destination = PDFDestination(page: first, at: CGPoint(x: 0, y: first.bounds(for: .mediaBox).maxY))
            parent.insertChild(bookmark, at: parent.numberOfChildren)
            for child in attached {
                let shown = depth < maximumNesting && append(child, under: bookmark, depth: depth + 1)
                if !shown { others.append(child) }
            }
            return true
        }

        for file in files {
            if append(file, under: outline, depth: 1) {
                names.append(file.name)
            } else {
                others.append(file)
            }
        }

        if merged.pageCount == 0 {
            // Nothing inside can be shown as pages: say what it held, so
            // the attachment stops being a cover nobody can open.
            guard !others.isEmpty, let page = contentsPage(title: title, listing: others.map(\.name)) else {
                return Unpacked(readablePDF: nil, documentNames: [], otherFiles: others)
            }
            return Unpacked(readablePDF: page, documentNames: [], otherFiles: others)
        }
        merged.outlineRoot = outline
        if !title.isEmpty {
            merged.documentAttributes = [PDFDocumentAttribute.titleAttribute: title]
        }
        return Unpacked(readablePDF: merged.dataRepresentation(), documentNames: names, otherFiles: others)
    }

    /// Files attached to a PDF: its /EmbeddedFiles, then the files behind
    /// each page's paper-clip (file attachment) annotations, page by page.
    /// Acrobat's mail-to-PDF puts an email's attachments in those.
    static func attachedFiles(in document: CGPDFDocument) -> [EmbeddedFile] {
        var files = embeddedFiles(in: document)
        guard unlockedCatalog(of: document) != nil, document.numberOfPages > 0 else { return files }
        for number in 1...document.numberOfPages {
            guard let page = document.page(at: number)?.dictionary else { continue }
            var annotations: CGPDFArrayRef?
            guard CGPDFDictionaryGetArray(page, "Annots", &annotations), let annotations else { continue }
            for index in 0..<CGPDFArrayGetCount(annotations) {
                var annotation: CGPDFDictionaryRef?
                var subtype: UnsafePointer<CChar>?
                var spec: CGPDFDictionaryRef?
                guard CGPDFArrayGetDictionary(annotations, index, &annotation), let annotation,
                      CGPDFDictionaryGetName(annotation, "Subtype", &subtype), let subtype,
                      String(cString: subtype) == "FileAttachment",
                      CGPDFDictionaryGetDictionary(annotation, "FS", &spec), let spec,
                      let file = embeddedFile(from: spec),
                      !files.contains(where: { $0.name == file.name && $0.data == file.data }) else { continue }
                files.append(file)
            }
        }
        return files
    }

    /// A one-page PDF listing the files a portfolio held.
    private static func contentsPage(title: String, listing names: [String]) -> Data? {
        let text = NSMutableAttributedString(
            string: (title.isEmpty ? "PDF Portfolio" : title) + "\n\n",
            attributes: [.font: NSFont.boldSystemFont(ofSize: 16), .foregroundColor: NSColor.black]
        )
        let intro = "This PDF portfolio held these files. Each one is attached to the same request as a file of its own.\n\n"
        text.append(NSAttributedString(string: intro, attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.black]))
        text.append(NSAttributedString(
            string: names.map { "•  \($0)" }.joined(separator: "\n"),
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.black]
        ))

        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        context.beginPDFPage(nil)
        let framesetter = CTFramesetterCreateWithAttributedString(text)
        let frame = CTFramesetterCreateFrame(
            framesetter, CFRange(location: 0, length: 0), CGPath(rect: box.insetBy(dx: 72, dy: 72), transform: nil), nil
        )
        CTFrameDraw(frame, context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    private static func isPDF(_ file: EmbeddedFile) -> Bool {
        (file.name as NSString).pathExtension.lowercased() == "pdf" || file.data.starts(with: Data("%PDF".utf8))
    }

    private static func isImage(_ file: EmbeddedFile) -> Bool {
        UTType(filenameExtension: (file.name as NSString).pathExtension)?.conforms(to: .image) ?? false
    }

    /// Unlocks a PDF that is encrypted without a password (permissions
    /// only), as Preview does. One that needs a password stays locked.
    private static func unlock(_ document: PDFDocument) -> Bool {
        !document.isLocked || document.unlock(withPassword: "")
    }

    // MARK: Core Graphics plumbing

    private static func document(from data: Data) -> CGPDFDocument? {
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGPDFDocument(provider)
    }

    private static func unlockedCatalog(of document: CGPDFDocument) -> CGPDFDictionaryRef? {
        if document.isEncrypted, !document.isUnlocked, !document.unlockWithPassword("") { return nil }
        return document.catalog
    }

    private static func embeddedFilesTree(in catalog: CGPDFDictionaryRef) -> CGPDFDictionaryRef? {
        var names: CGPDFDictionaryRef?
        var tree: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(catalog, "Names", &names), let names,
              CGPDFDictionaryGetDictionary(names, "EmbeddedFiles", &tree), let tree else { return nil }
        var specs: [CGPDFDictionaryRef] = []
        collectFileSpecs(in: tree, into: &specs, depth: 0, limit: 1)
        return specs.isEmpty ? nil : tree
    }

    /// Walks a name tree (/Names leaves, /Kids nodes) in order.
    private static func collectFileSpecs(
        in node: CGPDFDictionaryRef,
        into specs: inout [CGPDFDictionaryRef],
        depth: Int,
        limit: Int = 10_000
    ) {
        guard depth < maximumTreeDepth, specs.count < limit else { return }
        var names: CGPDFArrayRef?
        if CGPDFDictionaryGetArray(node, "Names", &names), let names {
            let count = CGPDFArrayGetCount(names)
            var index = 1
            while index < count, specs.count < limit {
                var spec: CGPDFDictionaryRef?
                if CGPDFArrayGetDictionary(names, index, &spec), let spec { specs.append(spec) }
                index += 2
            }
        }
        var kids: CGPDFArrayRef?
        if CGPDFDictionaryGetArray(node, "Kids", &kids), let kids {
            for index in 0..<CGPDFArrayGetCount(kids) {
                var kid: CGPDFDictionaryRef?
                if CGPDFArrayGetDictionary(kids, index, &kid), let kid {
                    collectFileSpecs(in: kid, into: &specs, depth: depth + 1, limit: limit)
                }
            }
        }
    }

    private static func embeddedFile(from spec: CGPDFDictionaryRef) -> EmbeddedFile? {
        var streams: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(spec, "EF", &streams), let streams else { return nil }
        var stream: CGPDFStreamRef?
        guard CGPDFDictionaryGetStream(streams, "UF", &stream) || CGPDFDictionaryGetStream(streams, "F", &stream),
              let stream else { return nil }
        var format = CGPDFDataFormat.raw
        guard let data = CGPDFStreamCopyData(stream, &format) as Data?, format == .raw else { return nil }

        var modified: Date?
        if let streamDictionary = CGPDFStreamGetDictionary(stream) {
            var params: CGPDFDictionaryRef?
            if CGPDFDictionaryGetDictionary(streamDictionary, "Params", &params), let params {
                modified = date(params, "ModDate")
            }
        }
        let name = text(spec, "UF") ?? text(spec, "F") ?? "Document"
        return EmbeddedFile(name: displayName(name), data: data, modifiedAt: modified)
    }

    /// Portfolio folders prefix stored names with "<n>"; paths are cut to
    /// the last component.
    static func displayName(_ raw: String) -> String {
        var name = raw.replacingOccurrences(of: "\\", with: "/").split(separator: "/").last.map(String.init) ?? raw
        if name.hasPrefix("<"), let close = name.firstIndex(of: ">"),
           name[name.index(after: name.startIndex)..<close].allSatisfy(\.isNumber) {
            name = String(name[name.index(after: close)...])
        }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Document" : name
    }

    private static func text(_ dictionary: CGPDFDictionaryRef, _ key: String) -> String? {
        var string: CGPDFStringRef?
        guard CGPDFDictionaryGetString(dictionary, key, &string), let string,
              let value = CGPDFStringCopyTextString(string) as String?, !value.isEmpty else { return nil }
        return value
    }

    private static func date(_ dictionary: CGPDFDictionaryRef, _ key: String) -> Date? {
        var string: CGPDFStringRef?
        guard CGPDFDictionaryGetString(dictionary, key, &string), let string else { return nil }
        return CGPDFStringCopyDate(string) as Date?
    }

    private static func name(_ object: CGPDFObjectRef) -> String? {
        var pointer: UnsafePointer<CChar>?
        guard CGPDFObjectGetValue(object, .name, &pointer), let pointer else { return nil }
        return String(cString: pointer)
    }

    // MARK: Sort order

    private struct SortKey {
        var field: String
        var ascending: Bool
    }

    private enum SortValue {
        case text(String)
        case number(Double)
        case date(Date)
        case none
    }

    /// /Collection /Sort: /S is a field name or an array of them, /A a
    /// boolean or an array of booleans (ascending by default).
    private static func sortKeys(in collection: CGPDFDictionaryRef) -> [SortKey] {
        var sort: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(collection, "Sort", &sort), let sort else { return [] }
        var fields: [String] = []
        var single: UnsafePointer<CChar>?
        var array: CGPDFArrayRef?
        if CGPDFDictionaryGetName(sort, "S", &single), let single {
            fields = [String(cString: single)]
        } else if CGPDFDictionaryGetArray(sort, "S", &array), let array {
            for index in 0..<CGPDFArrayGetCount(array) {
                var object: CGPDFObjectRef?
                if CGPDFArrayGetObject(array, index, &object), let object, let field = name(object) { fields.append(field) }
            }
        }
        var ascending: [Bool] = []
        var flag: CGPDFBoolean = 1
        var flags: CGPDFArrayRef?
        if CGPDFDictionaryGetBoolean(sort, "A", &flag) {
            ascending = Array(repeating: flag != 0, count: fields.count)
        } else if CGPDFDictionaryGetArray(sort, "A", &flags), let flags {
            for index in 0..<CGPDFArrayGetCount(flags) {
                var value: CGPDFBoolean = 1
                ascending.append(CGPDFArrayGetBoolean(flags, index, &value) ? value != 0 : true)
            }
        }
        return fields.enumerated().map { index, field in
            SortKey(field: field, ascending: index < ascending.count ? ascending[index] : true)
        }
    }

    /// A file's value for a sort field: a built-in property when the
    /// collection's schema says so, otherwise its /CI collection item.
    private static func sortValue(
        _ field: String,
        of spec: CGPDFDictionaryRef,
        file: EmbeddedFile,
        collection: CGPDFDictionaryRef
    ) -> SortValue {
        var subtype = ""
        var schema: CGPDFDictionaryRef?
        var fieldDictionary: CGPDFDictionaryRef?
        var subtypeName: UnsafePointer<CChar>?
        if CGPDFDictionaryGetDictionary(collection, "Schema", &schema), let schema,
           CGPDFDictionaryGetDictionary(schema, field, &fieldDictionary), let fieldDictionary,
           CGPDFDictionaryGetName(fieldDictionary, "Subtype", &subtypeName), let subtypeName {
            subtype = String(cString: subtypeName)
        }
        switch subtype {
        case "F": return .text(file.name)
        case "Desc": return text(spec, "Desc").map(SortValue.text) ?? .none
        case "ModDate": return file.modifiedAt.map(SortValue.date) ?? .none
        case "Size": return .number(Double(file.data.count))
        default: break
        }
        var item: CGPDFDictionaryRef?
        var object: CGPDFObjectRef?
        guard CGPDFDictionaryGetDictionary(spec, "CI", &item), let item,
              CGPDFDictionaryGetObject(item, field, &object), var object else { return .none }
        // A collection subitem wraps its value in /D.
        var subitem: CGPDFDictionaryRef?
        var inner: CGPDFObjectRef?
        if CGPDFObjectGetValue(object, .dictionary, &subitem), let subitem,
           CGPDFDictionaryGetObject(subitem, "D", &inner), let inner {
            object = inner
        }
        var real: CGPDFReal = 0
        var integer: CGPDFInteger = 0
        var string: CGPDFStringRef?
        if CGPDFObjectGetValue(object, .integer, &integer) { return .number(Double(integer)) }
        if CGPDFObjectGetValue(object, .real, &real) { return .number(Double(real)) }
        if CGPDFObjectGetValue(object, .string, &string), let string {
            if subtype == "D", let date = CGPDFStringCopyDate(string) as Date? { return .date(date) }
            if let value = CGPDFStringCopyTextString(string) as String? { return .text(value) }
        }
        return .none
    }

    /// Missing values sort last.
    private static func compare(_ lhs: SortValue, _ rhs: SortValue) -> ComparisonResult {
        switch (lhs, rhs) {
        case let (.text(a), .text(b)): a.localizedStandardCompare(b)
        case let (.number(a), .number(b)): a == b ? .orderedSame : (a < b ? .orderedAscending : .orderedDescending)
        case let (.date(a), .date(b)): a.compare(b)
        case (.none, .none): .orderedSame
        case (.none, _): .orderedDescending
        case (_, .none): .orderedAscending
        default: .orderedSame
        }
    }
}
