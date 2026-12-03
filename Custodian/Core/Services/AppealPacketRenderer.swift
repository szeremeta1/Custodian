//
//  AppealPacketRenderer.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Sets an appeal packet on pages and writes the PDF. The front of the
//  packet (summary, request, chronology, ledgers, exhibit index) is
//  typeset with CoreText on US Letter pages. Each exhibit follows behind
//  a cover page: a PDF's own pages are copied in untouched, so their text
//  can still be searched and nothing about them is redrawn; an image
//  becomes a page; a saved email or a text file is typeset. A file that
//  can't be shown as pages (a spreadsheet, a recording) is listed in the
//  index as not in the file, with its fingerprint, to be sent beside it.
//
//  The index gives each exhibit's page in the finished file, and the PDF
//  carries bookmarks for every section and exhibit. Apple frameworks
//  only; pure file work, safe off the main actor.
//

import AppKit
import CoreText
import PDFKit
import UniformTypeIdentifiers

nonisolated enum AppealPacketRenderer {
    static let pageSize = CGSize(width: 612, height: 792)
    static let margin: CGFloat = 72

    // MARK: Write

    /// Builds the packet and writes it to `destination`, replacing a file
    /// that is there.
    static func write(_ input: AppealPacketInput, to destination: URL) throws -> AppealPacketResult {
        let dates = AppealPacket.Dates(calendar: input.calendar, locale: input.locale)
        var exhibits = input.exhibits.enumerated().map { index, exhibit in
            prepare(exhibit, label: AppealPacket.exhibitLabel(index), dates: dates)
        }
        // Copied pages can still lean on their source; keep each open
        // until the packet is written.
        defer { withExtendedLifetime(exhibits) {} }

        // The index prints page numbers, and the page numbers depend on
        // how long the front runs. Lay out until the two agree.
        var frontPageCount = 1
        var front = Flow(text: NSAttributedString())
        var outline = AppealPacket.outline(for: input, exhibits: exhibits.map(\.entry))
        for _ in 0..<6 {
            var page = frontPageCount + 1
            for index in exhibits.indices {
                guard exhibits[index].entry.isIncluded else { continue }
                exhibits[index].entry.firstPage = page
                page += exhibits[index].cover.pages.count + exhibits[index].entry.pageCount
            }
            outline = AppealPacket.outline(for: input, exhibits: exhibits.map(\.entry))
            front = Flow(text: frontText(outline))
            if front.pages.count == frontPageCount { break }
            frontPageCount = front.pages.count
        }
        let totalPages = frontPageCount + exhibits.reduce(0) { total, exhibit in
            exhibit.entry.isIncluded ? total + exhibit.cover.pages.count + exhibit.entry.pageCount : total
        }

        // Everything the packet sets itself is drawn into one PDF; the
        // finished file takes those pages and the exhibits' own in order.
        let footer = AppealPacket.footer(for: input)
        var typeset: [(flow: Flow, firstPage: Int)] = [(front, 1)]
        for exhibit in exhibits where exhibit.entry.isIncluded {
            guard let first = exhibit.entry.firstPage else { continue }
            typeset.append((exhibit.cover, first))
            if let body = exhibit.typesetBody {
                typeset.append((body, first + exhibit.cover.pages.count))
            }
        }
        guard let drawn = PDFDocument(data: draw(typeset, footer: footer, totalPages: totalPages, title: outline.title)) else {
            throw AppealPacketError.couldNotWrite("the pages could not be set.")
        }
        defer { withExtendedLifetime(drawn) {} }

        let packet = PDFDocument()
        var nextDrawn = 0
        func takeDrawn(_ count: Int) {
            for _ in 0..<count {
                if let page = drawn.page(at: nextDrawn)?.copy() as? PDFPage {
                    packet.insert(page, at: packet.pageCount)
                }
                nextDrawn += 1
            }
        }

        let bookmarks = PDFOutline()
        func bookmark(_ label: String, pageIndex: Int) {
            guard let page = packet.page(at: pageIndex) else { return }
            let item = PDFOutline()
            item.label = label
            item.destination = PDFDestination(page: page, at: CGPoint(x: 0, y: page.bounds(for: .mediaBox).maxY))
            bookmarks.insertChild(item, at: bookmarks.numberOfChildren)
        }

        takeDrawn(front.pages.count)
        for section in outline.sections {
            bookmark(section.title, pageIndex: front.pageIndex(ofMarker: section.id))
        }
        for exhibit in exhibits where exhibit.entry.isIncluded {
            let start = packet.pageCount
            takeDrawn(exhibit.cover.pages.count)
            if let body = exhibit.typesetBody {
                takeDrawn(body.pages.count)
            }
            for page in exhibit.pages {
                packet.insert(page, at: packet.pageCount)
            }
            bookmark("Exhibit \(exhibit.entry.label): \(exhibit.entry.name)", pageIndex: start)
        }
        packet.outlineRoot = bookmarks
        packet.documentAttributes = [
            PDFDocumentAttribute.titleAttribute: "\(input.title): \(outline.subtitle)",
            PDFDocumentAttribute.creatorAttribute: "Custodian \(input.appVersion)",
        ]

        let accessing = destination.startAccessingSecurityScopedResource()
        defer { if accessing { destination.stopAccessingSecurityScopedResource() } }
        guard packet.write(to: destination) else {
            throw AppealPacketError.couldNotWrite("the file could not be saved at \(destination.lastPathComponent).")
        }
        do {
            return AppealPacketResult(
                pageCount: packet.pageCount,
                exhibits: exhibits.map(\.entry),
                fingerprint: try FileHasher.sha256(ofFileAt: destination)
            )
        } catch {
            throw AppealPacketError.couldNotWrite(error.localizedDescription)
        }
    }

    // MARK: Exhibits

    /// An exhibit read from disk: its entry for the index, its cover
    /// page, and its pages.
    private struct PreparedExhibit {
        var entry: AppealPacketExhibitEntry
        var cover: Flow
        /// A PDF's or an image's own pages.
        var pages: [PDFPage] = []
        /// An email or a text file, typeset.
        var typesetBody: Flow?
        /// The document `pages` were copied from.
        var source: PDFDocument?
    }

    private static func prepare(
        _ exhibit: AppealPacketInput.Exhibit, label: String, dates: AppealPacket.Dates
    ) -> PreparedExhibit {
        var entry = AppealPacketExhibitEntry(
            label: label, name: exhibit.name, detail: exhibit.detail, date: exhibit.date,
            sha256: "", status: .missing, firstPage: nil, pageCount: 0,
            leftOutBecause: "The file could not be found."
        )
        var prepared = PreparedExhibit(entry: entry, cover: Flow(text: NSAttributedString()))
        guard let content = exhibit.contentURL else { return prepared }
        let accessing = content.startAccessingSecurityScopedResource()
        defer { if accessing { content.stopAccessingSecurityScopedResource() } }
        guard FileManager.default.fileExists(atPath: content.path) else { return prepared }

        // The fingerprint is of the file as it was filed: for an unpacked
        // portfolio, the original kept beside the readable PDF.
        let original = exhibit.originalURL.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil } ?? content
        if let current = try? FileHasher.sha256(ofFileAt: original) {
            entry.sha256 = current
            let recorded = exhibit.recordedSHA256.lowercased()
            entry.status = recorded.isEmpty ? .unrecorded : (current == recorded ? .verified : .changed)
        }

        entry.leftOutBecause = ""
        let type = UTType(filenameExtension: content.pathExtension)
        if exhibit.kind == .email {
            if let data = try? Data(contentsOf: content) {
                let message = MailFile.messageData(from: data, fileExtension: content.pathExtension)
                prepared.typesetBody = Flow(text: messageText(message, dates: dates))
            } else {
                entry.leftOutBecause = "The saved message could not be read."
            }
        } else if type?.conforms(to: .image) == true {
            if let image = NSImage(contentsOf: content), let page = PDFPage(image: image) {
                prepared.pages = [page]
            } else {
                entry.leftOutBecause = "The image could not be read."
            }
        } else if type?.conforms(to: .plainText) == true {
            if let text = try? String(contentsOf: content, encoding: .utf8) {
                prepared.typesetBody = Flow(text: plainText(text))
            } else {
                entry.leftOutBecause = "The text could not be read."
            }
        } else if let document = PDFDocument(url: content) {
            if document.isLocked {
                entry.leftOutBecause = "The PDF needs a password to open."
            } else {
                prepared.source = document
                prepared.pages = (0..<document.pageCount).compactMap { document.page(at: $0)?.copy() as? PDFPage }
                if prepared.pages.isEmpty {
                    entry.leftOutBecause = "The PDF has no pages."
                }
            }
        } else {
            entry.leftOutBecause = "This kind of file can’t be shown as pages; send it with the packet."
        }

        if entry.isIncluded {
            entry.pageCount = prepared.pages.count + (prepared.typesetBody?.pages.count ?? 0)
            prepared.cover = Flow(text: coverText(entry, dates: dates, isTypeset: prepared.typesetBody != nil))
        }
        prepared.entry = entry
        return prepared
    }

    // MARK: Typesetting

    /// Marks where a section starts, so its bookmark finds the page.
    private static let markerKey = NSAttributedString.Key("CustodianPacketSection")
    /// A heading must not be the last thing on a page.
    private static let keepWithNextKey = NSAttributedString.Key("CustodianPacketKeepWithNext")

    private static var ink: NSColor { .black }
    private static var quietInk: NSColor { NSColor(white: 0.3, alpha: 1) }

    private static func font(
        _ size: CGFloat, weight: NSFont.Weight = .regular, design: NSFontDescriptor.SystemDesign = .serif
    ) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(design).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }

    private static func paragraphStyle(
        indent: CGFloat = 0, before: CGFloat = 0, after: CGFloat = 6, lineSpacing: CGFloat = 2,
        alignment: NSTextAlignment = .left
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.paragraphSpacingBefore = before
        style.paragraphSpacing = after
        style.alignment = alignment
        if indent > 0 {
            style.headIndent = indent
            style.tabStops = [NSTextTab(textAlignment: .left, location: indent)]
            style.defaultTabInterval = indent
        }
        return style
    }

    private static func run(
        _ string: String, _ font: NSFont, color: NSColor = ink, style: NSParagraphStyle,
        extra: [NSAttributedString.Key: Any] = [:]
    ) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: style]
        attributes.merge(extra) { _, new in new }
        return NSAttributedString(string: string, attributes: attributes)
    }

    /// Line breaks inside one indented block must not start a new
    /// paragraph, or the block loses its indent.
    private static func oneParagraph(_ string: String) -> String {
        string.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\u{2028}")
    }

    private static func append(_ blocks: [AppealPacketOutline.Block], to text: NSMutableAttributedString) {
        let body = font(11)
        for block in blocks {
            switch block {
            case .paragraph(let string):
                text.append(run(string + "\n", body, style: paragraphStyle(after: 8)))
            case .field(let label, let value):
                let style = paragraphStyle(indent: 150, after: 4)
                text.append(run(label + "\t", font(11, weight: .semibold), style: style))
                text.append(run(oneParagraph(value) + "\n", body, style: style))
            case .entry(let lead, let string, let detail):
                let style = paragraphStyle(indent: 96, after: 7)
                text.append(run(lead + "\t", font(10.5, weight: .semibold), style: style))
                text.append(run(oneParagraph(string), body, style: style))
                if !detail.isEmpty {
                    text.append(run("\u{2028}" + oneParagraph(detail), font(10), color: quietInk, style: style))
                }
                text.append(run("\n", body, style: style))
            case .note(let string):
                text.append(run(string + "\n", font(9.5), color: quietInk, style: paragraphStyle(after: 6)))
            case .fingerprint(let string):
                text.append(run(
                    string + "\n", font(8.5, design: .monospaced), color: quietInk,
                    style: paragraphStyle(indent: 96, after: 8)
                ))
            }
        }
    }

    /// The front of the packet as one run of text.
    private static func frontText(_ outline: AppealPacketOutline) -> NSAttributedString {
        let text = NSMutableAttributedString()
        text.append(run(outline.title + "\n", font(24, weight: .bold), style: paragraphStyle(after: 4)))
        if !outline.subtitle.isEmpty {
            text.append(run(outline.subtitle + "\n", font(13), color: quietInk, style: paragraphStyle(after: 14)))
        }
        for (index, section) in outline.sections.enumerated() {
            // The summary sits straight under the title, with no heading
            // of its own; its marker goes on its first line.
            if index == 0 {
                let start = text.length
                append(section.blocks, to: text)
                if text.length > start {
                    text.addAttribute(markerKey, value: section.id, range: NSRange(location: start, length: 1))
                }
                continue
            }
            text.append(run(
                section.title + "\n", font(15, weight: .bold), style: paragraphStyle(before: 18, after: 8),
                extra: [markerKey: section.id, keepWithNextKey: true]
            ))
            append(section.blocks, to: text)
        }
        return text
    }

    /// The page in front of an exhibit: its letter, what it is, and its
    /// fingerprint.
    private static func coverText(
        _ entry: AppealPacketExhibitEntry, dates: AppealPacket.Dates, isTypeset: Bool
    ) -> NSAttributedString {
        let text = NSMutableAttributedString()
        let centered = paragraphStyle(before: 0, after: 10, alignment: .center)
        text.append(run("\n\n\n\n\n\n\n", font(24), style: centered))
        text.append(run("Exhibit \(entry.label)\n", font(34, weight: .bold), style: centered))
        text.append(run(entry.name + "\n", font(15), style: centered))
        let facts = [entry.detail, dates.long(entry.date), "\(entry.pageCount) page\(entry.pageCount == 1 ? "" : "s")"]
            .filter { !$0.isEmpty }.joined(separator: "\n")
        text.append(run(oneParagraph(facts) + "\n", font(11), color: quietInk, style: centered))
        if isTypeset {
            text.append(run(
                "Set on pages from the saved file, which is kept byte for byte.\n",
                font(9.5), color: quietInk, style: centered
            ))
        }
        if !entry.sha256.isEmpty {
            text.append(run(
                "\nSHA-256 of the file\n", font(9.5), color: quietInk, style: paragraphStyle(after: 2, alignment: .center)
            ))
            text.append(run(
                entry.sha256 + "\n", font(8.5, design: .monospaced), color: quietInk,
                style: paragraphStyle(after: 2, alignment: .center)
            ))
            text.append(run(entry.fingerprintText + "\n", font(9.5), color: quietInk, style: centered))
        }
        return text
    }

    /// A saved email as a reader sees it: who, when, what, then the body.
    private static func messageText(_ data: Data, dates: AppealPacket.Dates) -> NSAttributedString {
        let email = EMLParser.parse(data: data)
        let text = NSMutableAttributedString()
        var fields: [AppealPacketOutline.Block] = []
        if !email.from.isEmpty { fields.append(.field(label: "From", value: email.from)) }
        if !email.to.isEmpty { fields.append(.field(label: "To", value: email.to)) }
        if let date = email.date { fields.append(.field(label: "Date", value: dates.moment(date))) }
        fields.append(.field(label: "Subject", value: email.subject.isEmpty ? "(No Subject)" : email.subject))
        append(fields, to: text)
        text.append(run("\n", font(11), style: paragraphStyle(after: 6)))
        let body = EMLParser.bodyText(data: data)
        text.append(run((body.isEmpty ? "(The message has no text.)" : body) + "\n", font(11), style: paragraphStyle(after: 8)))
        return text
    }

    private static func plainText(_ string: String) -> NSAttributedString {
        run(
            (string.isEmpty ? " " : string) + "\n", font(10, design: .monospaced),
            style: paragraphStyle(after: 0, lineSpacing: 1)
        )
    }

    // MARK: Pages

    /// A run of text broken onto pages.
    private struct Flow {
        let text: NSAttributedString
        /// One frame per page, in order.
        let pages: [CTFrame]
        /// Where each page's text starts.
        private let starts: [Int]

        init(text: NSAttributedString) {
            self.text = text
            var pages: [CTFrame] = []
            var starts: [Int] = []
            let length = text.length
            guard length > 0 else {
                self.pages = []
                self.starts = []
                return
            }
            let framesetter = CTFramesetterCreateWithAttributedString(text)
            let box = CGRect(origin: .zero, size: AppealPacketRenderer.pageSize)
                .insetBy(dx: AppealPacketRenderer.margin, dy: AppealPacketRenderer.margin)
            let path = CGPath(rect: box, transform: nil)
            let string = text.string as NSString
            var location = 0
            while location < length {
                var frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: 0), path, nil)
                var visible = CTFrameGetVisibleStringRange(frame).length
                guard visible > 0 else { break }
                // A heading left alone at the foot of a page moves to the
                // next page with the text it introduces.
                let end = location + visible
                if end < length {
                    let last = string.paragraphRange(for: NSRange(location: end - 1, length: 0))
                    if NSMaxRange(last) == end, last.location > location,
                       text.attribute(AppealPacketRenderer.keepWithNextKey, at: last.location, effectiveRange: nil) != nil {
                        visible = last.location - location
                        frame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: visible), path, nil)
                    }
                }
                pages.append(frame)
                starts.append(location)
                location += visible
            }
            self.pages = pages
            self.starts = starts
        }

        /// The page (from 0) the section marked `marker` starts on.
        func pageIndex(ofMarker marker: String) -> Int {
            var found = 0
            text.enumerateAttribute(
                AppealPacketRenderer.markerKey, in: NSRange(location: 0, length: text.length)
            ) { value, range, stop in
                guard value as? String == marker else { return }
                found = starts.lastIndex { $0 <= range.location } ?? 0
                stop.pointee = true
            }
            return found
        }
    }

    /// Draws each flow's pages, in order, into one PDF, with the packet's
    /// own page number at the foot of each.
    private static func draw(
        _ flows: [(flow: Flow, firstPage: Int)], footer: String, totalPages: Int, title: String
    ) -> Data {
        let data = NSMutableData()
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, [kCGPDFContextTitle: title] as CFDictionary)
        else { return Data() }

        let footerFont = font(8.5, design: .default)
        let footerAttributes: [NSAttributedString.Key: Any] = [.font: footerFont, .foregroundColor: quietInk]
        let width = pageSize.width - margin * 2
        for (flow, firstPage) in flows {
            for (offset, frame) in flow.pages.enumerated() {
                context.beginPDFPage(nil)
                context.setFillColor(CGColor.white)
                context.fill(mediaBox)
                context.textMatrix = .identity
                CTFrameDraw(frame, context)

                let number = CTLineCreateWithAttributedString(NSAttributedString(
                    string: "Page \(firstPage + offset) of \(totalPages)", attributes: footerAttributes
                ))
                let numberWidth = CGFloat(CTLineGetTypographicBounds(number, nil, nil, nil))
                context.textPosition = CGPoint(x: pageSize.width - margin - numberWidth, y: 44)
                CTLineDraw(number, context)

                let full = CTLineCreateWithAttributedString(NSAttributedString(string: footer, attributes: footerAttributes))
                let ellipsis = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: footerAttributes))
                let line = CTLineCreateTruncatedLine(full, Double(width - numberWidth - 24), .end, ellipsis) ?? full
                context.textPosition = CGPoint(x: margin, y: 44)
                CTLineDraw(line, context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return data as Data
    }
}
