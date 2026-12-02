//
//  RedactionCheckServiceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  PDFs are checked for failed redactions as they arrive (attached,
//  imported, unpacked from a portfolio), the result is kept outside the
//  library, and the file itself is never changed. PDFs are drawn in
//  memory; the words are made up.
//

import AppKit
import CoreText
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

/// PDFs for the redaction check: one line of made-up text, covered or not.
enum TestRedactionPDF {
    static let secret = "Jordan Sample, 100 Example Street"

    /// `pages` pages, each with a line of text; on the pages listed in
    /// `covered` (zero-based) a black box is drawn over it.
    static func make(pages: Int = 1, covered: Set<Int> = []) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12)]
        for page in 0..<pages {
            context.beginPDFPage(nil)
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: secret, attributes: attributes))
            context.textPosition = CGPoint(x: 72, y: 700)
            CTLineDraw(line, context)
            if covered.contains(page) {
                context.setFillColor(.black)
                context.fill(CGRect(x: 66, y: 694, width: 260, height: 20))
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}

/// Counts scans, and answers with a canned report.
private nonisolated final class ScanCounter: @unchecked Sendable {
    // Guarded by `lock`: the scan runs off the main actor.
    private let lock = NSLock()
    private var urls: [URL] = []
    var count: Int { lock.withLock { urls.count } }
    func record(_ url: URL) { lock.withLock { urls.append(url) } }
}

@Suite("Redaction check: results")
struct RedactionCheckResultTests {
    private func finding(page: Int, _ kind: RedactionFinding.Kind = .coveredText, characters: Int = 20) -> RedactionFinding {
        RedactionFinding(pageIndex: page, kind: kind, bounds: CGRect(x: 0, y: 0, width: 50, height: 10), characterCount: characters)
    }

    private func result(_ findings: [RedactionFinding], pages: Int = 9) -> RedactionCheckResult {
        RedactionCheckResult(
            report: RedactionReport(pageCount: pages, findings: findings),
            byteCount: 1_000, scannerVersion: RedactionCheckService.scannerVersion, checkedAt: .distantPast
        )
    }

    @Test("A report with findings is flagged, with pages, areas, characters and kinds counted")
    func flagged() {
        let result = result([
            finding(page: 1), finding(page: 1, .annotationOverText, characters: 5), finding(page: 4, .unappliedRedaction, characters: 7),
        ])
        #expect(result.outcome == .flagged)
        #expect(result.isFlagged)
        #expect(result.affectedPages == [2, 5])
        #expect(result.findingCount == 3)
        #expect(result.hiddenCharacterCount == 32)
        #expect(result.count(of: .coveredText) == 1)
        #expect(result.count(of: .annotationOverText) == 1)
        #expect(result.count(of: .unappliedRedaction) == 1)
    }

    @Test("A report with no findings is clean; no report at all is unreadable; neither is flagged")
    func cleanAndUnreadable() {
        #expect(result([]).outcome == .clean)
        #expect(!result([]).isFlagged)
        let unreadable = RedactionCheckResult(
            report: nil, byteCount: 10, scannerVersion: RedactionCheckService.scannerVersion, checkedAt: .distantPast
        )
        #expect(unreadable.outcome == .unreadable)
        #expect(!unreadable.isFlagged)
    }

    @Test("Wording counts areas and names pages, singular and plural")
    func wording() {
        #expect(result([finding(page: 0)]).placeText == "1 covered area on page 1")
        #expect(result([finding(page: 0), finding(page: 0)]).placeText == "2 covered areas on page 1")
        #expect(result([finding(page: 1), finding(page: 4)]).placeText == "2 covered areas on pages 2 and 5")
        let many = result((0..<8).map { finding(page: $0) })
        #expect(many.placeText == "8 covered areas on 8 pages")
    }

    @Test("A result survives the cache file and carries no text from the document")
    func codable() throws {
        let original = result([finding(page: 2)])
        let data = try JSONEncoder().encode(original)
        #expect(try JSONDecoder().decode(RedactionCheckResult.self, from: data) == original)
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("Jordan"))
    }
}

@Suite("Redaction check: on intake")
@MainActor
struct RedactionCheckServiceTests {
    private nonisolated static func flaggedReport(_ url: URL) -> RedactionReport? {
        RedactionReport(pageCount: 3, findings: [
            RedactionFinding(pageIndex: 1, kind: .coveredText, bounds: .init(x: 0, y: 0, width: 40, height: 10), characterCount: 12),
        ])
    }

    /// A stored PDF attachment in a fresh in-memory library.
    private func library(
        cacheURL: URL? = nil,
        scan: RedactionCheckService.Scan? = nil
    ) -> (container: ModelContainer, store: AttachmentStore, service: RedactionCheckService) {
        let container = PersistenceController.makeInMemoryContainer()
        let store = AttachmentStore.makeEphemeral()
        let locate: (Custodian.Attachment) -> URL? = { attachment in
            attachment.relativePath.isEmpty ? nil : store.url(forRelativePath: attachment.relativePath)
        }
        let service = scan.map { RedactionCheckService(cacheURL: cacheURL, locate: locate, scan: $0) }
            ?? RedactionCheckService(cacheURL: cacheURL, locate: locate)
        return (container, store, service)
    }

    private func addPDF(
        _ data: Data, named name: String = "Response.pdf", hashed: Bool = true,
        store: AttachmentStore, context: ModelContext
    ) async throws -> Custodian.Attachment {
        let stored = try await store.store(data: data, fileName: name, contentType: .pdf)
        let attachment = Custodian.Attachment(fileName: stored.fileName)
        attachment.relativePath = stored.relativePath
        attachment.contentTypeIdentifier = stored.contentTypeIdentifier
        attachment.byteCount = stored.byteCount
        if hashed { attachment.sha256 = FileHasher.sha256(of: data) }
        context.insert(attachment)
        try context.save()
        return attachment
    }

    @Test("A PDF with a box over live text is flagged; the stored file is byte for byte what it was")
    func flagsAndNeverChangesTheFile() async throws {
        let (container, store, service) = library()
        let data = TestRedactionPDF.make(pages: 2, covered: [1])
        let attachment = try await addPDF(data, store: store, context: container.mainContext)

        #expect(service.result(for: attachment) == nil)
        service.check(attachment)
        await service.waitUntilIdle()

        let result = try #require(service.result(for: attachment))
        #expect(result.isFlagged)
        #expect(result.affectedPages == [2])
        #expect(result.pageCount == 2)
        #expect(try Data(contentsOf: store.url(forRelativePath: attachment.relativePath)) == data)
        // Nothing about the check is written to the library.
        #expect(!container.mainContext.hasChanges)
    }

    @Test("A PDF with nothing covered is checked and not flagged")
    func clean() async throws {
        let (container, store, service) = library()
        let attachment = try await addPDF(TestRedactionPDF.make(), store: store, context: container.mainContext)
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(service.result(for: attachment)?.outcome == .clean)
        #expect(service.flagged(among: [attachment]).isEmpty)
    }

    @Test("A file that isn't a PDF is never scanned")
    func onlyPDFs() async throws {
        let counter = ScanCounter()
        let (container, store, service) = library(scan: { counter.record($0); return nil })
        let stored = try await store.store(data: Data("hello".utf8), fileName: "Notes.txt", contentType: .plainText)
        let attachment = Custodian.Attachment(fileName: stored.fileName)
        attachment.relativePath = stored.relativePath
        attachment.contentTypeIdentifier = stored.contentTypeIdentifier
        container.mainContext.insert(attachment)
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(counter.count == 0)
        #expect(service.result(for: attachment) == nil)
    }

    @Test("A damaged or locked PDF is recorded as unreadable, not flagged and not rescanned")
    func unreadable() async throws {
        let counter = ScanCounter()
        let (container, store, service) = library(scan: { counter.record($0); return nil })
        let attachment = try await addPDF(Data("%PDF-1.4 broken".utf8), store: store, context: container.mainContext)
        service.check(attachment)
        await service.waitUntilIdle()
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(service.result(for: attachment)?.outcome == .unreadable)
        #expect(counter.count == 1)
    }

    @Test("A checked file isn't scanned again, unless asked to")
    func scansOnce() async throws {
        let counter = ScanCounter()
        let (container, store, service) = library(scan: { counter.record($0); return Self.flaggedReport($0) })
        let attachment = try await addPDF(TestRedactionPDF.make(), store: store, context: container.mainContext)
        service.check(attachment)
        service.check(attachment)
        await service.waitUntilIdle()
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(counter.count == 1)

        service.check(attachment, force: true)
        await service.waitUntilIdle()
        #expect(counter.count == 2)
    }

    @Test("Results are kept in the cache file and come back at the next launch without a scan")
    func cacheSurvivesRelaunch() async throws {
        let folder = try ScratchFolder("Caches")
        let cacheURL = folder.url.appending(path: "Custodian/RedactionChecks.json")
        let counter = ScanCounter()
        let (container, store, service) = library(cacheURL: cacheURL, scan: { counter.record($0); return Self.flaggedReport($0) })
        let attachment = try await addPDF(TestRedactionPDF.make(), store: store, context: container.mainContext)
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(FileManager.default.fileExists(atPath: cacheURL.path))
        // Page numbers and counts only: never words from the document.
        #expect(!String(decoding: try Data(contentsOf: cacheURL), as: UTF8.self).contains("Jordan"))

        let relaunched = RedactionCheckService(cacheURL: cacheURL, locate: { _ in nil }, scan: { counter.record($0); return nil })
        #expect(relaunched.result(for: attachment)?.isFlagged == true)
        relaunched.check(attachment)
        await relaunched.waitUntilIdle()
        #expect(counter.count == 1)
    }

    @Test("A result from an older scanner is thrown away and the file is scanned again")
    func olderScannerRescans() async throws {
        let folder = try ScratchFolder("Caches")
        let cacheURL = folder.url.appending(path: "RedactionChecks.json")
        let (container, store, _) = library()
        let data = TestRedactionPDF.make(covered: [0])
        let attachment = try await addPDF(data, store: store, context: container.mainContext)
        let stale = RedactionCheckResult(
            report: RedactionReport(pageCount: 1, findings: []), byteCount: attachment.byteCount,
            scannerVersion: RedactionCheckService.scannerVersion - 1, checkedAt: .distantPast
        )
        try JSONEncoder().encode(RedactionCheckCache(entries: [attachment.sha256: stale])).write(to: cacheURL)

        let service = RedactionCheckService(cacheURL: cacheURL, locate: { store.url(forRelativePath: $0.relativePath) })
        #expect(service.result(for: attachment) == nil)
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(service.result(for: attachment)?.isFlagged == true)
    }

    @Test("When the file behind an attachment changes size (a portfolio unpacked in place), the old result no longer applies")
    func changedFileRescans() async throws {
        let counter = ScanCounter()
        let (container, store, service) = library(scan: { counter.record($0); return Self.flaggedReport($0) })
        let attachment = try await addPDF(TestRedactionPDF.make(), store: store, context: container.mainContext)
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(service.result(for: attachment) != nil)

        // Same attachment, same recorded hash, different file.
        attachment.byteCount += 512
        #expect(service.result(for: attachment) == nil)
        service.check(attachment)
        await service.waitUntilIdle()
        #expect(counter.count == 2)
        #expect(service.result(for: attachment) != nil)
    }

    @Test("A file added before hashes were recorded is hashed for the cache; the library isn't touched")
    func unhashedAttachment() async throws {
        let folder = try ScratchFolder("Caches")
        let cacheURL = folder.url.appending(path: "RedactionChecks.json")
        let (container, store, service) = library(cacheURL: cacheURL)
        let data = TestRedactionPDF.make(covered: [0])
        let attachment = try await addPDF(data, hashed: false, store: store, context: container.mainContext)
        service.check(attachment)
        await service.waitUntilIdle()

        #expect(service.result(for: attachment)?.isFlagged == true)
        #expect(attachment.sha256.isEmpty)
        #expect(!container.mainContext.hasChanges)
        let cache = try JSONDecoder().decode(RedactionCheckCache.self, from: Data(contentsOf: cacheURL))
        #expect(cache.entries.keys.sorted() == [FileHasher.sha256(of: data)])
    }

    @Test("Checking the library scans every PDF that has no result yet, and only those")
    func checkLibrary() async throws {
        let counter = ScanCounter()
        let (container, store, service) = library(scan: { counter.record($0); return Self.flaggedReport($0) })
        let context = container.mainContext
        let first = try await addPDF(TestRedactionPDF.make(pages: 1), named: "A.pdf", store: store, context: context)
        let second = try await addPDF(TestRedactionPDF.make(pages: 2), named: "B.pdf", store: store, context: context)
        service.check(first)
        await service.waitUntilIdle()

        service.checkLibrary(context: context)
        await service.waitUntilIdle()
        #expect(counter.count == 2)
        #expect(service.flagged(among: [first, second]).count == 2)
    }

    @Test("An attachment removed while it waits is skipped")
    func removedWhileWaiting() async throws {
        let counter = ScanCounter()
        let (container, store, service) = library(scan: { counter.record($0); return nil })
        let context = container.mainContext
        let attachment = try await addPDF(TestRedactionPDF.make(), store: store, context: context)
        service.check(attachment)
        context.delete(attachment)
        try context.save()
        await service.waitUntilIdle()
        #expect(counter.count == 0)
    }
}

@Suite("Redaction check: wired into attaching and importing")
@MainActor
struct RedactionCheckIntakeTests {
    @Test("Attaching a PDF to a request checks it; a covered one is flagged and the file is untouched")
    func attach() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Police logs", in: nil, agency: nil, context: context)
        let folder = try ScratchFolder()
        let covered = TestRedactionPDF.make(pages: 3, covered: [0, 2])
        let file = try folder.write("Released records.pdf", covered)
        let plain = try folder.write("Cover letter.pdf", TestRedactionPDF.make())

        await environment.workflow.attachFiles([file, plain], to: request, context: context)
        await environment.redactions.waitUntilIdle()

        let released = try #require(request.attachmentList.first { $0.fileName == "Released records.pdf" })
        let letter = try #require(request.attachmentList.first { $0.fileName == "Cover letter.pdf" })
        #expect(environment.redactions.result(for: released)?.affectedPages == [1, 3])
        #expect(environment.redactions.result(for: letter)?.outcome == .clean)
        #expect(environment.redactions.flagged(among: request.attachmentList).map(\.fileName) == ["Released records.pdf"])
        let stored = try #require(environment.ocr.fileURL(for: released))
        #expect(try Data(contentsOf: stored) == covered)
        #expect(try Data(contentsOf: file) == covered)
    }

    @Test("Bytes handed to Custodian (a dragged file, an assistant's upload) are checked too")
    func attachData() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Contracts", in: nil, agency: nil, context: context)
        await environment.workflow.attachData(
            TestRedactionPDF.make(covered: [0]), fileName: "Contract.pdf", to: request, context: context
        )
        await environment.redactions.waitUntilIdle()
        let attachment = try #require(request.attachmentList.first)
        #expect(environment.redactions.result(for: attachment)?.isFlagged == true)
    }

    @Test("Assistants can ask for the same check: pages and counts, never the covered text")
    func assistantTool() async throws {
        let fixture = AssistantFixture()
        let attach = await fixture.call("attach_file", [
            "request": .string(fixture.overdue.uid.uuidString),
            "content_base64": .string(TestRedactionPDF.make(pages: 2, covered: [1]).base64EncodedString()),
            "file_name": "Released.pdf",
        ])
        let id = try #require(attach["attachment_id"]?.stringValue)

        let result = await fixture.call("check_redactions", ["attachment": .string(id)])
        #expect(result.isError == false)
        #expect(result["status"]?.stringValue == "hidden-text")
        #expect(result["pages_with_hidden_text"]?.arrayValue?.count == 1)
        #expect(result["covered_areas"] == .int(1))
        #expect(!result.structured.text().contains("Jordan"))

        let again = await fixture.call("check_redactions", ["attachment": .string(id), "again": true])
        #expect(again["status"]?.stringValue == "hidden-text")
    }

    @Test("On-demand checking answers for one PDF without waiting for the queue")
    func checkNow() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Minutes", in: nil, agency: nil, context: context)
        await environment.workflow.attachData(TestRedactionPDF.make(), fileName: "Minutes.pdf", to: request, context: context)
        let attachment = try #require(request.attachmentList.first)
        #expect(await environment.redactions.checkNow(attachment)?.outcome == .clean)
        #expect(await environment.redactions.checkNow(attachment, again: true)?.outcome == .clean)
    }

    @Test("The Documents filter shows only flagged documents")
    func documentsFilter() {
        let attachment = Custodian.Attachment(fileName: "Released.pdf")
        #expect(DocumentReviewFilter.hiddenText.includes(attachment, hasHiddenText: true))
        #expect(!DocumentReviewFilter.hiddenText.includes(attachment, hasHiddenText: false))
        #expect(DocumentReviewFilter.all.includes(attachment, hasHiddenText: false))
    }
}
