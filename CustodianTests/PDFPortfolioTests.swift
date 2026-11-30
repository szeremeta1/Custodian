//
//  PDFPortfolioTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Acrobat PDF portfolios: reading the files inside (names, order, Flate
//  streams, nested name trees and portfolios), building one readable PDF
//  of them, and unpacking them on attach, on import and for the library,
//  with the original always kept. Every name and number here is made up.
//

import AppKit
import Compression
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

// MARK: - Fixtures

/// Builds PDF portfolios byte by byte, the way Acrobat lays them out: a
/// cover page, a /Collection, and the documents in /Names /EmbeddedFiles.
enum TestPortfolio {
    struct File {
        var name: String
        var data: Data
        var deflate = false
        /// The /CI "order" value, for /Sort tests.
        var order: Int?
    }

    static let coverText = "For the best experience, open this PDF portfolio in Acrobat X or Adobe Reader X, or later."

    /// `split` puts the files in two /Kids leaves instead of one /Names array.
    static func make(_ files: [File], sortByOrder: Bool = false, descending: Bool = false,
                     collection: Bool = true, split: Bool = false) -> Data {
        var objects: [Int: Data] = [:]
        var next = 7
        var entries: [(key: String, spec: Int)] = []
        for (index, file) in files.enumerated() {
            let streamNumber = next
            let specNumber = next + 1
            next += 2
            let payload = file.deflate ? zlib(file.data) : file.data
            var stream = Data("<< /Type /EmbeddedFile /Length \(payload.count)".utf8)
            if file.deflate { stream += Data(" /Filter /FlateDecode".utf8) }
            stream += Data(" /Params << /Size \(file.data.count) /ModDate (D:20250811093000-04'00') >> >>\nstream\n".utf8)
            stream += payload
            stream += Data("\nendstream".utf8)
            objects[streamNumber] = stream
            let item = file.order.map { " /CI << /order \($0) >>" } ?? ""
            objects[specNumber] = Data(
                "<< /Type /Filespec /F \(literal(file.name)) /UF \(utf16(file.name)) /EF << /F \(streamNumber) 0 R >>\(item) >>".utf8
            )
            // Acrobat's folder-style keys: "<n>name".
            entries.append((key: "<\(index + 1)>\(file.name)", spec: specNumber))
        }

        func leaf(_ slice: ArraySlice<(key: String, spec: Int)>) -> String {
            "/Names [" + slice.map { "\(literal($0.key)) \($0.spec) 0 R" }.joined(separator: " ") + "]"
        }
        if split, entries.count > 1 {
            let half = entries.count / 2
            objects[next] = Data("<< \(leaf(entries[..<half])) >>".utf8)
            objects[next + 1] = Data("<< \(leaf(entries[half...])) >>".utf8)
            objects[3] = Data("<< /Kids [\(next) 0 R \(next + 1) 0 R] >>".utf8)
            next += 2
        } else {
            objects[3] = Data("<< \(leaf(entries[...])) >>".utf8)
        }

        let sort = sortByOrder ? " /Sort << /S /order /A \(descending ? "false" : "true") >>" : ""
        let schema = " /Schema << /order << /Subtype /N /N (Order) >> /name << /Subtype /F /N (Name) >> >>"
        let collectionEntry = collection ? " /Collection << /Type /Collection /View /D\(schema)\(sort) >>" : ""
        objects[1] = Data("<< /Type /Catalog /Pages 2 0 R /Names << /EmbeddedFiles 3 0 R >>\(collectionEntry) >>".utf8)
        objects[2] = Data("<< /Type /Pages /Kids [4 0 R] /Count 1 >>".utf8)
        objects[4] = Data("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 5 0 R /Resources << /Font << /F1 6 0 R >> >> >>".utf8)
        let content = Data("BT /F1 10 Tf 72 400 Td \(literal(coverText)) Tj ET".utf8)
        objects[5] = Data("<< /Length \(content.count) >>\nstream\n".utf8) + content + Data("\nendstream".utf8)
        objects[6] = Data("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>".utf8)

        return write(objects)
    }

    /// An email as Acrobat's mail-to-PDF makes it: one page of text, with
    /// each attachment behind a paper-clip annotation.
    static func emailPDF(saying text: String, attachments: [(name: String, data: Data)]) -> Data {
        var objects: [Int: Data] = [:]
        var annotations: [String] = []
        var next = 7
        for attachment in attachments {
            objects[next] = Data("<< /Type /EmbeddedFile /Length \(attachment.data.count) >>\nstream\n".utf8)
                + attachment.data + Data("\nendstream".utf8)
            objects[next + 1] = Data("<< /Type /Filespec /F \(literal(attachment.name)) /UF \(utf16(attachment.name)) /EF << /F \(next) 0 R >> >>".utf8)
            objects[next + 2] = Data("<< /Type /Annot /Subtype /FileAttachment /Rect [72 600 90 620] /Name /PushPin /FS \(next + 1) 0 R >>".utf8)
            annotations.append("\(next + 2) 0 R")
            next += 3
        }
        objects[1] = Data("<< /Type /Catalog /Pages 2 0 R >>".utf8)
        objects[2] = Data("<< /Type /Pages /Kids [4 0 R] /Count 1 >>".utf8)
        objects[4] = Data("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 5 0 R /Annots [\(annotations.joined(separator: " "))] /Resources << /Font << /F1 6 0 R >> >> >>".utf8)
        let content = Data("BT /F1 12 Tf 72 700 Td \(literal(text)) Tj ET".utf8)
        objects[5] = Data("<< /Length \(content.count) >>\nstream\n".utf8) + content + Data("\nendstream".utf8)
        objects[6] = Data("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>".utf8)
        return write(objects)
    }

    /// Numbered objects, laid out with a cross-reference table.
    private static func write(_ objects: [Int: Data]) -> Data {
        var pdf = Data("%PDF-1.7\n%\u{E2}\u{E3}\u{CF}\u{D3}\n".utf8)
        var offsets: [Int: Int] = [:]
        for number in objects.keys.sorted() {
            offsets[number] = pdf.count
            pdf += Data("\(number) 0 obj\n".utf8) + (objects[number] ?? Data()) + Data("\nendobj\n".utf8)
        }
        let size = (objects.keys.max() ?? 0) + 1
        let xref = pdf.count
        pdf += Data("xref\n0 \(size)\n0000000000 65535 f \n".utf8)
        for number in 1..<size {
            if let offset = offsets[number] {
                pdf += Data(String(format: "%010d 00000 n \n", offset).utf8)
            } else {
                pdf += Data("0000000000 65535 f \n".utf8)
            }
        }
        pdf += Data("trailer\n<< /Size \(size) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n".utf8)
        return pdf
    }

    /// A one-page PDF that says `text`.
    static func pdf(saying text: String, pages: Int = 1) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        for page in 0..<pages {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(
                string: pages == 1 ? text : "\(text) page \(page + 1)", attributes: [.font: NSFont.systemFont(ofSize: 12)]
            ))
            context.textPosition = CGPoint(x: 72, y: 700)
            CTLineDraw(line, context)
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    static func png() -> Data {
        let image = NSImage(size: NSSize(width: 40, height: 30), flipped: false) { rect in
            NSColor.systemBlue.setFill()
            rect.fill()
            return true
        }
        guard let tiff = image.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return Data() }
        return bitmap.representation(using: .png, properties: [:]) ?? Data()
    }

    private static func literal(_ text: String) -> String {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "(", with: "\\(").replacingOccurrences(of: ")", with: "\\)")
        // Only ASCII goes in literal strings here; the real name is in /UF.
        return "(" + String(escaped.unicodeScalars.map { $0.isASCII ? Character($0) : "_" }) + ")"
    }

    private static func utf16(_ text: String) -> String {
        "<FEFF" + text.utf16.map { String(format: "%04X", $0) }.joined() + ">"
    }

    /// FlateDecode wants zlib framing around the deflate stream.
    private static func zlib(_ data: Data) -> Data {
        let capacity = data.count + 1024
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { out in
            data.withUnsafeBytes { input in
                compression_encode_buffer(
                    out.bindMemory(to: UInt8.self).baseAddress!, capacity,
                    input.bindMemory(to: UInt8.self).baseAddress!, data.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        var a: UInt32 = 1
        var b: UInt32 = 0
        for byte in data {
            a = (a + UInt32(byte)) % 65521
            b = (b + a) % 65521
        }
        let adler = (b << 16) | a
        return Data([0x78, 0x9C]) + output.prefix(written)
            + Data([UInt8(adler >> 24), UInt8(adler >> 16 & 0xFF), UInt8(adler >> 8 & 0xFF), UInt8(adler & 0xFF)])
    }
}

private func pageTexts(_ data: Data?) -> [String] {
    guard let data, let document = PDFDocument(data: data) else { return [] }
    return (0..<document.pageCount).map { document.page(at: $0)?.string ?? "" }
}

// MARK: - Reading

@Suite("PDF portfolios: reading")
struct PDFPortfolioReadingTests {
    @Test("A portfolio is recognized; an ordinary PDF, or one with an attachment but no collection, isn't")
    func detection() {
        let portfolio = TestPortfolio.make([.init(name: "Letter.pdf", data: TestPortfolio.pdf(saying: "Hello"))])
        #expect(PDFPortfolio.isPortfolio(data: portfolio))
        #expect(!PDFPortfolio.isPortfolio(data: TestPortfolio.pdf(saying: "Just a letter")))
        let attached = TestPortfolio.make([.init(name: "Letter.pdf", data: TestPortfolio.pdf(saying: "Hello"))], collection: false)
        #expect(!PDFPortfolio.isPortfolio(data: attached))
        #expect(!PDFPortfolio.isPortfolio(data: Data("not a pdf".utf8)))
        // The fixture really is what other apps choke on: only the cover shows.
        #expect(pageTexts(portfolio).joined().contains("open this PDF portfolio"))
    }

    @Test("Files come out with their names, bytes and dates, from stored and Flate streams and split name trees")
    func files() throws {
        let sheet = Data("Name,Amount\nPaving,100\n".utf8)
        let letter = TestPortfolio.pdf(saying: "Response letter")
        let data = TestPortfolio.make([
            .init(name: "Response – final.pdf", data: letter, deflate: true),
            .init(name: "Costs.csv", data: sheet),
            .init(name: "Notes.txt", data: Data("Call the clerk.".utf8), deflate: true),
        ], split: true)
        let document = try #require(CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init))
        let files = PDFPortfolio.embeddedFiles(in: document)
        #expect(files.map(\.name) == ["Response – final.pdf", "Costs.csv", "Notes.txt"])
        #expect(files[0].data == letter)
        #expect(files[1].data == sheet)
        #expect(files[2].data == Data("Call the clerk.".utf8))
        let date = try #require(files[0].modifiedAt)
        #expect(date == ISO8601DateFormatter().date(from: "2025-08-11T13:30:00Z"))
    }

    @Test("The portfolio's /Sort decides the order, either way")
    func sortOrder() throws {
        let files: [TestPortfolio.File] = [
            .init(name: "a.txt", data: Data("a".utf8), order: 3),
            .init(name: "b.txt", data: Data("b".utf8), order: 1),
            .init(name: "c.txt", data: Data("c".utf8), order: 2),
        ]
        func names(_ data: Data) throws -> [String] {
            let document = try #require(CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init))
            return PDFPortfolio.embeddedFiles(in: document).map(\.name)
        }
        #expect(try names(TestPortfolio.make(files)) == ["a.txt", "b.txt", "c.txt"])
        #expect(try names(TestPortfolio.make(files, sortByOrder: true)) == ["b.txt", "c.txt", "a.txt"])
        #expect(try names(TestPortfolio.make(files, sortByOrder: true, descending: true)) == ["a.txt", "c.txt", "b.txt"])
    }

    @Test("Folder prefixes and paths are taken off display names")
    func displayNames() {
        #expect(PDFPortfolio.displayName("<12>Email 1.pdf") == "Email 1.pdf")
        #expect(PDFPortfolio.displayName("Inbox/2025/Email.pdf") == "Email.pdf")
        #expect(PDFPortfolio.displayName("<note> 1.pdf") == "<note> 1.pdf")
        #expect(PDFPortfolio.displayName("  ") == "Document")
    }
}

// MARK: - Unpacking

@Suite("PDF portfolios: unpacking")
struct PDFPortfolioUnpackTests {
    @Test("Documents and images merge into one PDF in order, a bookmark each; other files come out separately")
    func merge() throws {
        let data = TestPortfolio.make([
            .init(name: "Email 1.pdf", data: TestPortfolio.pdf(saying: "First email about the airport")),
            .init(name: "Email 2.pdf", data: TestPortfolio.pdf(saying: "Second email", pages: 2), deflate: true),
            .init(name: "Site photo.png", data: TestPortfolio.png()),
            .init(name: "Budget.xlsx", data: Data("PK fake workbook".utf8)),
        ])
        let unpacked = try #require(PDFPortfolio.unpack(data: data, title: "FAA Emails"))
        #expect(unpacked.documentNames == ["Email 1.pdf", "Email 2.pdf", "Site photo.png"])
        #expect(unpacked.otherFiles.map(\.name) == ["Budget.xlsx"])

        let readable = try #require(unpacked.readablePDF)
        #expect(!PDFPortfolio.isPortfolio(data: readable))
        let texts = pageTexts(readable)
        #expect(texts.count == 4)
        #expect(texts[0].contains("First email about the airport"))
        #expect(texts[1].contains("Second email page 1"))
        #expect(texts[2].contains("Second email page 2"))
        #expect(!texts.joined().contains("open this PDF portfolio"))

        let document = try #require(PDFDocument(data: readable))
        let outline = try #require(document.outlineRoot)
        let bookmarks = (0..<outline.numberOfChildren).compactMap { outline.child(at: $0) }
        #expect(bookmarks.map(\.label) == ["Email 1.pdf", "Email 2.pdf", "Site photo.png"])
        #expect(bookmarks.compactMap { $0.destination?.page }.map { document.index(for: $0) } == [0, 1, 3])
        #expect(document.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == "FAA Emails")
    }

    @Test("An email's paper-clip attachments follow it, bookmarked beneath it; ones that can't be pages come out as files")
    func emailAttachments() throws {
        let email = TestPortfolio.emailPDF(saying: "Email with attachments", attachments: [
            (name: "Letter.pdf", data: TestPortfolio.pdf(saying: "Attached letter")),
            (name: "Budget.xlsx", data: Data("PK fake workbook".utf8)),
        ])
        let data = TestPortfolio.make([
            .init(name: "Email 1.pdf", data: email),
            .init(name: "Email 2.pdf", data: TestPortfolio.pdf(saying: "Second email")),
        ])
        let unpacked = try #require(PDFPortfolio.unpack(data: data))
        #expect(unpacked.documentNames == ["Email 1.pdf", "Email 2.pdf"])
        #expect(unpacked.otherFiles.map(\.name) == ["Budget.xlsx"])
        #expect(unpacked.otherFiles.first?.data == Data("PK fake workbook".utf8))

        let readable = try #require(unpacked.readablePDF)
        let texts = pageTexts(readable)
        #expect(texts.count == 3)
        #expect(texts[0].contains("Email with attachments"))
        #expect(texts[1].contains("Attached letter"))
        #expect(texts[2].contains("Second email"))

        let document = try #require(PDFDocument(data: readable))
        let outline = try #require(document.outlineRoot)
        let first = try #require(outline.child(at: 0))
        #expect(first.label == "Email 1.pdf")
        #expect(first.numberOfChildren == 1)
        #expect(first.child(at: 0)?.label == "Letter.pdf")
        #expect(outline.child(at: 1)?.label == "Email 2.pdf")
        // No dead paper clips are left on the email's page.
        #expect(document.page(at: 0)?.annotations.contains { $0.type == "FileAttachment" } == false)
    }

    @Test("A portfolio inside a portfolio is opened in place")
    func nested() throws {
        let inner = TestPortfolio.make([
            .init(name: "Inner A.pdf", data: TestPortfolio.pdf(saying: "Inner A")),
            .init(name: "Inner B.pdf", data: TestPortfolio.pdf(saying: "Inner B")),
        ])
        let outer = TestPortfolio.make([
            .init(name: "Cover letter.pdf", data: TestPortfolio.pdf(saying: "Cover letter")),
            .init(name: "Bundle.pdf", data: inner),
        ])
        let unpacked = try #require(PDFPortfolio.unpack(data: outer))
        #expect(unpacked.documentNames == ["Cover letter.pdf", "Inner A.pdf", "Inner B.pdf"])
        let texts = pageTexts(unpacked.readablePDF)
        #expect(texts.count == 3)
        #expect(texts[2].contains("Inner B"))
    }

    @Test("A portfolio of files that can't be pages gets a page listing them")
    func nothingShowable() throws {
        let data = TestPortfolio.make([
            .init(name: "Budget.xlsx", data: Data("PK one".utf8)),
            .init(name: "Memo.docx", data: Data("PK two".utf8)),
        ])
        let unpacked = try #require(PDFPortfolio.unpack(data: data, title: "Spreadsheets"))
        #expect(unpacked.documentNames.isEmpty)
        #expect(unpacked.otherFiles.map(\.name) == ["Budget.xlsx", "Memo.docx"])
        let text = pageTexts(unpacked.readablePDF).joined()
        #expect(text.contains("Budget.xlsx"))
        #expect(text.contains("Memo.docx"))
    }

    @Test("An ordinary PDF isn't unpacked, and reads as itself")
    func ordinary() throws {
        let letter = TestPortfolio.pdf(saying: "Just a letter")
        #expect(PDFPortfolio.unpack(data: letter) == nil)
        let document = try #require(PDFDocument(data: letter))
        #expect(PDFPortfolio.readableDocument(document) === document)
    }
}

// MARK: - In the app

@Suite("PDF portfolios: attach, import and the library")
@MainActor
struct PortfolioUnpackerTests {
    private static func airportPortfolio() -> Data {
        TestPortfolio.make([
            .init(name: "Email 1.pdf", data: TestPortfolio.pdf(saying: "Runway project, request W123456")),
            .init(name: "Email 2.pdf", data: TestPortfolio.pdf(saying: "Follow-up on the runway")),
            .init(name: "Budget.xlsx", data: Data("PK fake workbook".utf8)),
        ])
    }

    @Test("Attaching a portfolio keeps its name and place, makes it readable, keeps the original and adds the other files")
    func attach() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Airport", in: nil, agency: nil, context: context)
        let folder = try ScratchFolder()
        let original = Self.airportPortfolio()
        let file = try folder.write("FAA Emails.pdf", original)

        await environment.workflow.attachFiles([file], to: request, context: context)

        let attachments = request.attachmentList.sorted { $0.fileName < $1.fileName }
        #expect(attachments.map(\.fileName) == ["Budget.xlsx", "FAA Emails.pdf"])
        let unpacked = try #require(attachments.last)
        let url = try #require(environment.ocr.fileURL(for: unpacked))
        let readable = try Data(contentsOf: url)
        #expect(!PDFPortfolio.isPortfolio(data: readable))
        #expect(pageTexts(readable).count == 2)
        #expect(unpacked.byteCount == Int64(readable.count))
        #expect(unpacked.sha256 == FileHasher.sha256(of: original))

        let kept = try #require(environment.portfolios.originalURL(for: unpacked))
        #expect(try Data(contentsOf: kept) == original)
        #expect(kept.deletingLastPathComponent().lastPathComponent == "Original Portfolio")
        // The file the user chose is never touched.
        #expect(try Data(contentsOf: file) == original)

        let other = try #require(attachments.first)
        #expect(other.matchNote == "From the PDF portfolio “FAA Emails.pdf”.")
        #expect(other.sha256 == FileHasher.sha256(of: Data("PK fake workbook".utf8)))
        #expect(request.eventList.contains { $0.title == "PDF Portfolio Unpacked" })

        // Removing the attachment takes the kept original with it, nothing else.
        await environment.workflow.removeAttachment(unpacked, context: context)
        #expect(!FileManager.default.fileExists(atPath: kept.path))
        #expect(FileManager.default.fileExists(atPath: try #require(environment.ocr.fileURL(for: other)).path))
    }

    @Test("A linked portfolio becomes a stored PDF; the linked file stays exactly where and as it was")
    func linked() async throws {
        let environment = makeImportEnvironment()
        environment.settings.attachmentStorageMode = .referenced
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Airport", in: nil, agency: nil, context: context)
        let folder = try ScratchFolder()
        let original = Self.airportPortfolio()
        let file = try folder.write("Linked portfolio.pdf", original)

        await environment.workflow.attachFiles([file], to: request, context: context)

        let unpacked = try #require(request.attachmentList.first { $0.fileName == "Linked portfolio.pdf" })
        #expect(unpacked.storageMode == .copied)
        #expect(unpacked.bookmarkData == nil)
        #expect(!PDFPortfolio.isPortfolio(data: try Data(contentsOf: try #require(environment.ocr.fileURL(for: unpacked)))))
        #expect(try Data(contentsOf: try #require(environment.portfolios.originalURL(for: unpacked))) == original)
        #expect(try Data(contentsOf: file) == original)
    }

    @Test("Portfolios already in the library are found, unpacked once, and ordinary PDFs are left alone")
    func library() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Airport", in: nil, agency: nil, context: context)
        let original = Self.airportPortfolio()

        // As they were before this release: stored as they arrived.
        func store(_ data: Data, _ name: String) async throws -> Custodian.Attachment {
            let stored = try await environment.attachmentStore.store(data: data, fileName: name, contentType: .pdf)
            let attachment = environment.workflow.makeAttachment(from: stored)
            attachment.request = request
            context.insert(attachment)
            return attachment
        }
        let portfolio = try await store(original, "FAA Emails.pdf")
        let letter = try await store(TestPortfolio.pdf(saying: "A letter"), "Letter.pdf")
        try context.save()

        let found = await environment.portfolios.portfolios(context: context)
        #expect(found == [portfolio])
        #expect(await environment.portfolios.unpack(found, context: context) == 1)
        #expect(await environment.portfolios.portfolios(context: context).isEmpty)
        #expect(await environment.portfolios.unpack([portfolio, letter], context: context) == 0)

        #expect(pageTexts(try Data(contentsOf: try #require(environment.ocr.fileURL(for: portfolio)))).count == 2)
        #expect(try Data(contentsOf: try #require(environment.portfolios.originalURL(for: portfolio))) == original)
        #expect(environment.portfolios.originalURL(for: letter) == nil)
        // The other file came out once, not again on the second pass.
        #expect(request.attachmentList.count(where: { $0.fileName == "Budget.xlsx" }) == 1)
    }

    @Test("Imports match on the documents inside a portfolio, file it unpacked, and revert takes it all back")
    func importMatchesInside() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Runway records", in: nil, agency: nil, context: context)
        request.confirmationNumber = "W123456"
        try context.save()
        let folder = try ScratchFolder()
        try folder.write("Scan 0042.pdf", Self.airportPortfolio())

        let progress = DocumentImportProgress()
        let plan = try #require(await environment.importEngine.planDocuments(
            [folder.url], options: DocumentImportOptions(readScans: false), progress: progress, context: context
        ))
        let item = try #require(plan.items.first)
        #expect(item.match.requestUID == request.uid)

        let batch = await environment.importEngine.importDocuments(
            plan: plan, decisions: DocumentImportDecisions(), options: DocumentImportOptions(readScans: false),
            progress: progress, context: context
        )
        let filed = request.attachmentList
        #expect(Set(filed.map(\.fileName)) == ["Scan 0042.pdf", "Budget.xlsx"])
        #expect(filed.allSatisfy { $0.importBatchID == batch.uid })
        #expect(batch.documentsAdded == 2)
        let scan = try #require(filed.first { $0.fileName == "Scan 0042.pdf" })
        let scanURL = try #require(environment.ocr.fileURL(for: scan))
        #expect(!PDFPortfolio.isPortfolio(data: try Data(contentsOf: scanURL)))

        await environment.importEngine.revert(batch, context: context)
        #expect(request.attachmentList.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: scanURL.path))
        // The file on disk the import read from is untouched.
        #expect(PDFPortfolio.isPortfolio(data: try Data(contentsOf: folder.url.appending(path: "Scan 0042.pdf"))))
    }
}
