//
//  DocumentScanner.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The read-only half of a document import. Walks what the user chose
//  (files, folders recursively, zip archives, emails and the files
//  attached to them), fingerprints each item, reads enough text to match
//  it, classifies it, and matches it to a request. Nothing is copied or
//  saved here, so the user sees the whole plan before anything changes.
//
//  Memory stays bounded: items are processed one at a time, large files
//  are hashed in chunks and never loaded, and only a short excerpt of each
//  document's text is kept.
//

import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers
import Vision

/// Where an import item's bytes are.
nonisolated struct DocumentItemSource: Codable, Hashable, Sendable {
    /// Index into the plan's roots (the files and folders the user chose).
    var root: Int
    /// Path components below the root; empty when the root is the file.
    var path: [String]
    /// The entry inside a zip archive at `path`.
    var zipEntry: String?
    /// The attachment's index inside the email at `path` (or `zipEntry`).
    var mailAttachment: Int?
}

/// One file the import will bring in, with what was worked out about it.
nonisolated struct DocumentImportItem: Codable, Sendable, Identifiable {
    var id: Int
    var source: DocumentItemSource
    /// The name on disk (or in the archive or email).
    var fileName: String
    /// The cleaned-up name shown in Custodian.
    var displayName: String
    var folders: [String]
    var byteCount: Int64
    var modifiedAt: Date?
    var contentType: String
    var sha256: String
    var isEmail: Bool
    var email: EmailFacts?
    /// The document's own date (an email's Date header, else the file's).
    var date: Date?
    /// The first few hundred characters of text, for the review list.
    var excerpt: String
    var kind: DocumentKind
    var suggestions: [DocumentSuggestion]
    var match: DocumentMatch
    /// Set when the same file is already in Custodian: where it is.
    var duplicateOf: String?
    /// Set when the item couldn't be read; it is skipped.
    var problem: String?
    /// For a file attached to an email: that email's item id.
    var parentID: Int?

    var isImportable: Bool { duplicateOf == nil && problem == nil }
}

nonisolated struct DocumentScanProgress: Sendable {
    var found: Int
    var examined: Int
    var currentName: String
}

nonisolated enum DocumentScanner {
    /// Names never worth importing.
    static func isJunk(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower == ".ds_store" || lower == "thumbs.db" || lower == "desktop.ini" || lower.hasPrefix("~$")
            || lower.hasPrefix("._") || lower == "icon\r"
    }

    /// Files larger than this are hashed but not read for text (videos).
    static let textReadLimit: Int64 = 60 << 20

    /// Lists every item under `roots` without reading contents: files in
    /// folders (recursively), entries in zip archives. Email attachments
    /// are found later, when the email is read.
    static func enumerate(roots: [URL]) -> [DocumentImportItem] {
        var items: [DocumentImportItem] = []
        func add(_ source: DocumentItemSource, name: String, folders: [String], size: Int64, modified: Date?) {
            items.append(DocumentImportItem(
                id: items.count, source: source, fileName: name,
                displayName: DocumentClassifier.cleanDisplayName(name), folders: folders,
                byteCount: size, modifiedAt: modified,
                contentType: UTType(filenameExtension: (name as NSString).pathExtension)?.identifier ?? "",
                sha256: "", isEmail: ["eml", "emlx"].contains((name as NSString).pathExtension.lowercased()),
                email: nil, date: modified, excerpt: "", kind: .other, suggestions: [], match: .unmatched,
                duplicateOf: nil, problem: nil, parentID: nil
            ))
        }
        func addFile(_ url: URL, root: Int, path: [String], folders: [String]) {
            let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = Int64(values?.fileSize ?? 0)
            if url.pathExtension.lowercased() == "zip", let zip = try? ZipReader(url: url) {
                let zipFolder = (url.lastPathComponent as NSString).deletingPathExtension
                for entry in zip.entries where !entry.isDirectory && !entry.path.hasPrefix("__MACOSX/") && !isJunk(entry.fileName) {
                    let inner = entry.path.split(separator: "/").dropLast().map(String.init)
                    add(DocumentItemSource(root: root, path: path, zipEntry: entry.path, mailAttachment: nil),
                        name: entry.fileName, folders: folders + [zipFolder] + inner,
                        size: Int64(entry.uncompressedSize), modified: entry.modifiedAt)
                }
                return
            }
            add(DocumentItemSource(root: root, path: path, zipEntry: nil, mailAttachment: nil),
                name: url.lastPathComponent, folders: folders, size: size, modified: values?.contentModificationDate)
        }

        for (rootIndex, root) in roots.enumerated() {
            let accessing = root.startAccessingSecurityScopedResource()
            defer { if accessing { root.stopAccessingSecurityScopedResource() } }
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) else { continue }
            if !isDirectory.boolValue {
                if !isJunk(root.lastPathComponent) { addFile(root, root: rootIndex, path: [], folders: []) }
                continue
            }
            guard let enumerator = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            let rootComponents = root.standardizedFileURL.pathComponents
            for case let url as URL in enumerator {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
                      !isJunk(url.lastPathComponent) else { continue }
                let path = Array(url.standardizedFileURL.pathComponents.dropFirst(rootComponents.count))
                addFile(url, root: rootIndex, path: path, folders: [root.lastPathComponent] + path.dropLast())
            }
        }
        return items
    }

    // MARK: Reading

    /// Reads items' bytes, keeping the zip archive and email currently in
    /// use open between consecutive items from the same container.
    struct Reader {
        let roots: [URL]
        private var zipCache: (url: URL, reader: ZipReader)?
        private var mailCache: (key: String, attachments: [MailAttachment])?

        init(roots: [URL]) { self.roots = roots }

        func fileURL(of source: DocumentItemSource) -> URL? {
            guard roots.indices.contains(source.root) else { return nil }
            return source.path.reduce(roots[source.root]) { $0.appending(path: $1) }
        }

        /// Bytes of a zip entry or mail attachment; nil for plain files
        /// (read those from `fileURL`).
        mutating func data(of source: DocumentItemSource) throws -> Data? {
            guard let url = fileURL(of: source) else { throw CocoaError(.fileNoSuchFile) }
            var container: Data?
            var containerName = url.lastPathComponent
            if let entryPath = source.zipEntry {
                if zipCache?.url != url { zipCache = (url, try ZipReader(url: url)) }
                guard let zip = zipCache?.reader, let entry = zip.entry(named: entryPath) else { throw CocoaError(.fileNoSuchFile) }
                container = try zip.contents(of: entry)
                containerName = entry.fileName
            }
            guard let index = source.mailAttachment else { return container }
            let key = url.path + "#" + (source.zipEntry ?? "")
            if mailCache?.key != key {
                let raw = try container ?? Data(contentsOf: url)
                let message = MailFile.messageData(from: raw, fileExtension: (containerName as NSString).pathExtension)
                mailCache = (key, MailFile.attachments(in: message))
            }
            guard let attachments = mailCache?.attachments, attachments.indices.contains(index) else {
                throw CocoaError(.fileNoSuchFile)
            }
            return attachments[index].data
        }
    }

    // MARK: Examining

    /// Fingerprints, reads, classifies and matches every item. Emails are
    /// matched after everything else, oldest first, so a reply finds the
    /// message it answers. Returns the items with email attachments added.
    /// Runs off the main actor: reading and hashing thousands of files
    /// must not stall the window.
    @concurrent
    static func examine(
        _ enumerated: [DocumentImportItem],
        roots: [URL],
        requests: [RequestFacts],
        existingHashes: [String: String],
        readScans: Bool,
        isCancelled: @Sendable () -> Bool,
        progress: @Sendable (DocumentScanProgress) -> Void
    ) async -> [DocumentImportItem] {
        let accessing = roots.map { $0.startAccessingSecurityScopedResource() }
        defer { for (root, open) in zip(roots, accessing) where open { root.stopAccessingSecurityScopedResource() } }

        var reader = Reader(roots: roots)
        var matcher = DocumentMatcher(requests: requests)
        var hashes = existingHashes
        var items: [DocumentImportItem] = []
        var texts: [Int: String] = [:]
        var queue = enumerated

        var position = 0
        while position < queue.count {
            if isCancelled() { break }
            var item = queue[position]
            item.id = items.count
            position += 1
            if position % 5 == 1 {
                progress(DocumentScanProgress(found: queue.count, examined: items.count, currentName: item.fileName))
            }

            var text = ""
            var fromOCR = false
            await Task.yield()
            do {
                let data = try reader.data(of: item.source)
                let url = reader.fileURL(of: item.source)
                if let data {
                    item.byteCount = Int64(data.count)
                    item.sha256 = FileHasher.sha256(of: data)
                } else if let url {
                    item.sha256 = try FileHasher.sha256(ofFileAt: url)
                }
                if let existing = hashes[item.sha256] {
                    item.duplicateOf = existing
                    items.append(item)
                    continue
                }
                hashes[item.sha256] = "earlier in this import (\(item.fileName))"

                if item.isEmail {
                    let raw = try data ?? Data(contentsOf: url ?? URL(fileURLWithPath: "/"))
                    let message = MailFile.messageData(from: raw, fileExtension: (item.fileName as NSString).pathExtension)
                    let parsed = EMLParser.parse(data: message)
                    item.email = EmailFacts(subject: parsed.subject, messageID: parsed.messageID,
                                            inReplyTo: parsed.inReplyTo, references: parsed.references)
                    item.date = parsed.date ?? item.date
                    text = String(EMLParser.searchableText(data: message).prefix(20_000))
                    // The files it carries become items of their own, right after it.
                    for (index, attachment) in MailFile.attachments(in: message).enumerated() {
                        var source = item.source
                        source.mailAttachment = index
                        let child = DocumentImportItem(
                            id: -1, source: source, fileName: attachment.fileName,
                            displayName: DocumentClassifier.cleanDisplayName(attachment.fileName),
                            folders: item.folders, byteCount: Int64(attachment.data.count), modifiedAt: item.date,
                            contentType: UTType(filenameExtension: (attachment.fileName as NSString).pathExtension)?.identifier ?? "",
                            sha256: "", isEmail: false, email: nil, date: item.date, excerpt: "", kind: .other,
                            suggestions: [], match: .unmatched, duplicateOf: nil, problem: nil, parentID: item.id
                        )
                        queue.insert(child, at: position + index)
                    }
                } else if item.byteCount <= textReadLimit {
                    (text, fromOCR) = await documentText(data: data, url: url, fileName: item.fileName, readScans: readScans)
                }
            } catch {
                item.problem = error.localizedDescription
                items.append(item)
                continue
            }

            item.excerpt = String(text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).prefix(280))
            item.kind = DocumentClassifier.kind(fileName: item.fileName, text: text, isEmail: item.isEmail)
            item.suggestions = DocumentClassifier.suggestions(kind: item.kind, text: text, date: item.date)
            if item.isEmail {
                texts[item.id] = String(text.prefix(8_000))
            } else {
                item.match = matcher.match(facts(for: item, text: text, fromOCR: fromOCR))
            }
            items.append(item)
        }

        // Emails, oldest first, so replies follow the message they answer.
        let emailIDs = items.filter { $0.isEmail && $0.isImportable }
            .sorted { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }
            .map(\.id)
        for id in emailIDs {
            var item = items[id]
            item.match = matcher.match(facts(for: item, text: texts[id] ?? ""))
            if let uid = item.match.requestUID, let email = item.email {
                matcher.remember(messageID: email.messageID, subject: email.subject, on: uid)
            }
            items[id] = item
        }
        // A file attached to an email goes where the email goes, unless it
        // found a better match of its own.
        for index in items.indices {
            guard let parent = items[index].parentID, items.indices.contains(parent) else { continue }
            let parentMatch = items[parent].match
            if parentMatch.score > items[index].match.score, parentMatch.requestUID != nil {
                items[index].match = DocumentMatch(
                    requestUID: parentMatch.requestUID, score: parentMatch.score,
                    reason: "Attached to an email: \(parentMatch.reason)"
                )
            }
        }
        progress(DocumentScanProgress(found: items.count, examined: items.count, currentName: ""))
        return items
    }

    private static func facts(for item: DocumentImportItem, text: String, fromOCR: Bool = false) -> DocumentFacts {
        DocumentFacts(
            folders: item.folders, fileName: item.fileName, text: text,
            textIsFromOCR: fromOCR, email: item.email, date: item.date
        )
    }

    /// Text to match on: a PDF's text layer (first pages), plain text, or,
    /// when `readScans` is on, Vision text recognition of a scan's first page.
    /// The flag says whether the text came from recognition.
    static func documentText(data: Data?, url: URL?, fileName: String, readScans: Bool) async -> (String, Bool) {
        let ext = (fileName as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf":
            let opened = data.flatMap(PDFDocument.init(data:)) ?? url.flatMap(PDFDocument.init(url:))
            // A portfolio's cover says nothing; match on the documents inside.
            guard let document = opened.map(PDFPortfolio.readableDocument) else { return ("", false) }
            var pages: [String] = []
            for index in 0..<min(document.pageCount, 6) {
                if let page = document.page(at: index)?.string { pages.append(page) }
            }
            let text = pages.joined(separator: "\n")
            if text.trimmingCharacters(in: .whitespacesAndNewlines).count > 20 || !readScans { return (text, false) }
            guard let page = document.page(at: 0) else { return ("", false) }
            let bounds = page.bounds(for: .mediaBox)
            let image = page.thumbnail(of: CGSize(width: bounds.width * 2, height: bounds.height * 2), for: .mediaBox)
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return ("", false) }
            return (await recognize(cgImage), true)
        case "txt", "text", "md", "csv", "rtf", "html", "htm", "json", "xml":
            guard let bytes = data ?? url.flatMap({ try? Data(contentsOf: $0) }) else { return ("", false) }
            return (String(VisionOCRProvider.decodeText(bytes).prefix(40_000)), false)
        case "png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp":
            guard readScans else { return ("", false) }
            let image = data.flatMap(NSImage.init(data:)) ?? url.flatMap(NSImage.init(contentsOf:))
            guard let cgImage = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return ("", false) }
            return (await recognize(cgImage), true)
        default:
            return ("", false)
        }
    }

    private static func recognize(_ image: CGImage) async -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        let observations = (try? await request.perform(on: image)) ?? []
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}
