//
//  DocumentImportEngineTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Importing documents: matching by folder, by a confirmation number in
//  the name or the text, by email thread; classification; fingerprint
//  dedupe; and filing, undo, revert and resume of a batch.
//

import AppKit
import Foundation
import PDFKit
import SwiftData
import Testing
@testable import Custodian

@Suite("Document matching")
struct DocumentMatcherTests {
    private let budget = UUID()
    private let payroll = UUID()

    private var matcher: DocumentMatcher {
        DocumentMatcher(requests: [
            RequestFacts(uid: budget, title: "2025 Budget Workpapers", agencyName: "Township of Example",
                         confirmationNumber: "W123456", filedAt: nil, closedAt: nil),
            RequestFacts(uid: payroll, title: "Payroll Register", agencyName: "Example County",
                         confirmationNumber: "OPRA-2025-0042", filedAt: nil, closedAt: nil),
        ])
    }

    @Test("A folder named for the request files everything in it")
    func folderName() {
        let match = matcher.match(DocumentFacts(folders: ["OPRA", "Payroll Register"], fileName: "scan001.pdf"))
        #expect(match.requestUID == payroll)
        #expect(match.isConfident)
    }

    @Test("A confirmation number in the file name is a confident match")
    func numberInName() {
        let match = matcher.match(DocumentFacts(fileName: "Response W123456 final.pdf"))
        #expect(match.requestUID == budget)
        #expect(match.isConfident)
    }

    @Test("A confirmation number in the document's text matches; from OCR it's flagged for review")
    func numberInText() {
        let text = "Re: Your request OPRA-2025-0042. Enclosed please find the responsive records."
        let fromPDF = matcher.match(DocumentFacts(fileName: "letter.pdf", text: text))
        #expect(fromPDF.requestUID == payroll)
        #expect(fromPDF.isConfident)
        let fromOCR = matcher.match(DocumentFacts(fileName: "IMG_0001.jpg", text: text, textIsFromOCR: true))
        #expect(fromOCR.requestUID == payroll)
        #expect(fromOCR.needsReview)
    }

    @Test("A reply joins the thread of the message it answers")
    func emailThreading() {
        var matcher = matcher
        matcher.remember(messageID: "first@example.gov", subject: "Your records request", on: budget)
        let reply = matcher.match(DocumentFacts(
            fileName: "Re.eml",
            email: EmailFacts(subject: "RE: Your records request", messageID: "second@example.gov",
                              inReplyTo: "first@example.gov", references: ["first@example.gov"])
        ))
        #expect(reply.requestUID == budget)
        #expect(reply.isConfident)
    }

    @Test("Nothing to go on leaves the document in the Inbox")
    func unmatched() {
        let match = matcher.match(DocumentFacts(fileName: "IMG_2231.HEIC"))
        #expect(match.requestUID == nil)
    }

    @Test("Documents are classified, and an invoice suggests its fee")
    func classification() {
        #expect(DocumentClassifier.kind(fileName: "invoice.pdf", text: "Amount due: $12.50", isEmail: false) == .invoice)
        #expect(DocumentClassifier.kind(fileName: "ack.pdf", text: "We have received your request", isEmail: false) == .acknowledgement)
        #expect(DocumentClassifier.kind(fileName: "letter.pdf", text: "The records are exempt from disclosure and denied.", isEmail: false) == .denial)
        #expect(DocumentClassifier.feeAmount(in: "Balance due $1,234.50 by Friday") == Decimal(string: "1234.50"))
        let suggestions = DocumentClassifier.suggestions(kind: .invoice, text: "Amount due: $12.50", date: nil)
        #expect(suggestions == [.addFee(amount: Decimal(string: "12.50")!)])
        #expect(DocumentClassifier.cleanDisplayName("Copy of response_letter__final.pdf") == "response letter final.pdf")
    }

    @Test("A letter enclosing records suggests the response, and its copying fee")
    func recordsWithFee() throws {
        let text = "The overtime payroll summaries you requested are enclosed. A copying fee of $12.50 applies."
        #expect(DocumentClassifier.kind(fileName: "letter.pdf", text: text, isEmail: false) == .recordsReleased)
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        let suggestions = DocumentClassifier.suggestions(kind: .recordsReleased, text: text, date: day)
        #expect(suggestions == [.recordResponse(on: day), .addFee(amount: try #require(Decimal(string: "12.50")))])
        // An unlabelled figure in a records letter isn't taken for a fee.
        let plain = DocumentClassifier.suggestions(kind: .recordsReleased, text: "Payroll totalled $48,000 in May.", date: day)
        #expect(plain == [.recordResponse(on: day)])
    }

    @Test("An agency with several requests: the one whose subject the letter names")
    func agencyAndSubject() {
        let bids = UUID(), invoices = UUID()
        let matcher = DocumentMatcher(requests: [
            RequestFacts(uid: bids, title: "Bid tabulations and contract award", agencyName: "Borough of Sampleton",
                         confirmationNumber: "", filedAt: nil, closedAt: nil),
            RequestFacts(uid: invoices, title: "Change orders and contractor invoices", agencyName: "Borough of Sampleton",
                         confirmationNumber: "", filedAt: nil, closedAt: nil),
        ])
        let letter = "BOROUGH OF SAMPLETON. The bid tabulations for the park renovation are attached."
        let match = matcher.match(DocumentFacts(fileName: "Scan_0042.pdf", text: letter))
        #expect(match.requestUID == bids)
        #expect(!match.isConfident)
        #expect(DocumentMatcher.titlePhrase("2027 preliminary budget worksheets") == "preliminary budget")
        let neither = matcher.match(DocumentFacts(fileName: "Scan_0043.pdf", text: "Borough of Sampleton newsletter"))
        #expect(neither.requestUID == nil)
    }
}

@Suite("Document import: scan, file, undo, revert, resume")
@MainActor
struct DocumentImportEngineTests {
    private func makeRequest(_ title: String, number: String, in environment: AppEnvironment) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.confirmationNumber = number
        try? context.save()
        return request
    }

    private func scan(_ urls: [URL], _ environment: AppEnvironment) async throws -> (DocumentImportPlan, DocumentImportProgress) {
        let progress = DocumentImportProgress()
        let plan = await environment.importEngine.planDocuments(
            urls, options: DocumentImportOptions(readScans: false), progress: progress,
            context: environment.modelContainer.mainContext
        )
        return (try #require(plan), progress)
    }

    private static func pdf(saying text: String) -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        context.beginPDFPage(nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: text, attributes: [.font: NSFont.systemFont(ofSize: 12)]
        ))
        context.textPosition = CGPoint(x: 72, y: 700)
        CTLineDraw(line, context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    @Test("A folder, a zip and an email with an attachment are planned and matched")
    func scanPlansEverything() async throws {
        let environment = makeImportEnvironment()
        let budget = makeRequest("Budget Workpapers", number: "W123456", in: environment)
        let payroll = makeRequest("Payroll Register", number: "OPRA-2025-0042", in: environment)
        let folder = try ScratchFolder("OPRA")
        try folder.write("Payroll Register/notes.txt", "Notes from the call.")
        try folder.write("W123456 response.txt", "Here is your response.")
        try folder.write("letter.pdf", Self.pdf(saying: "Regarding request OPRA-2025-0042, records enclosed."))
        try folder.write("archive.zip", TestZip.make([("inner/W123456 invoice.txt", Data("Amount due: $5.00".utf8))]))
        try folder.write(".DS_Store", "junk")
        try folder.write("mail.eml", testEmail(subject: "Records for W123456", messageID: "a1@example.gov"))

        let (plan, progress) = try await scan([folder.url], environment)
        #expect(progress.phase == .reviewing)
        let byName = Dictionary(plan.items.map { ($0.fileName, $0) }) { first, _ in first }
        #expect(byName[".DS_Store"] == nil)
        #expect(byName["notes.txt"]?.match.requestUID == payroll.uid)
        #expect(byName["W123456 response.txt"]?.match.requestUID == budget.uid)
        #expect(byName["letter.pdf"]?.match.requestUID == payroll.uid)
        #expect(byName["W123456 invoice.txt"]?.match.requestUID == budget.uid)
        #expect(byName["W123456 invoice.txt"]?.kind == .invoice)
        #expect(byName["mail.eml"]?.match.requestUID == budget.uid)
        #expect(plan.counts(decisions: .init()).toImport == plan.items.count)
    }

    @Test("Filing honours the plan; undo takes the whole import back; files already here are skipped")
    func fileAndUndo() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let undoManager = UndoManager()
        context.undoManager = undoManager
        let budget = makeRequest("Budget Workpapers", number: "W123456", in: environment)
        let folder = try ScratchFolder()
        try folder.write("W123456 letter.txt", "Response letter.")
        try folder.write("mystery.txt", "Something else entirely.")
        try folder.write("reply.eml", testEmail(subject: "Re: W123456", messageID: "b2@example.gov"))

        let (plan, progress) = try await scan([folder.url], environment)
        let batch = await environment.importEngine.importDocuments(
            plan: plan, decisions: .init(), options: .init(readScans: false), progress: progress, context: context
        )
        environment.importEngine.registerUndo(for: batch, context: context)
        #expect(batch.state == .completed)
        #expect(batch.documentsAdded == 2)
        #expect(batch.emailsAdded == 1)
        #expect(budget.attachmentList.map(\.fileName) == ["W123456 letter.txt"])
        #expect(budget.emailList.count == 1)
        let inbox = try context.fetch(FetchDescriptor<Custodian.Attachment>()).filter { $0.request == nil }
        #expect(inbox.map(\.fileName) == ["mystery.txt"])
        #expect(inbox.first?.needsReview == true)
        #expect(budget.attachmentList.first?.sha256.count == 64)

        // Scanning the same folder again finds everything already here.
        let (again, _) = try await scan([folder.url], environment)
        #expect(again.items.allSatisfy { $0.duplicateOf != nil })

        #expect(undoManager.undoActionName == "Import of 3 Documents")
        undoManager.undo()
        for _ in 0..<50 where batch.state != .reverted { try await Task.sleep(for: .milliseconds(20)) }
        #expect(batch.state == .reverted)
        #expect(try context.fetchCount(FetchDescriptor<Custodian.Attachment>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<EmailMessage>()) == 0)
        #expect(budget.eventList.allSatisfy { $0.importBatchID == nil })
    }

    @Test("The user's choices win over the scan's, and accepted suggestions are recorded and reverted")
    func decisionsAndSuggestions() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let budget = makeRequest("Budget Workpapers", number: "W123456", in: environment)
        let folder = try ScratchFolder()
        try folder.write("invoice.txt", "Amount due: $12.50")
        try folder.write("skip me.txt", "Not this one.")

        let (plan, progress) = try await scan([folder.url], environment)
        let invoice = try #require(plan.items.first { $0.fileName == "invoice.txt" })
        let skipped = try #require(plan.items.first { $0.fileName == "skip me.txt" })
        var decisions = DocumentImportDecisions()
        decisions.placements[invoice.id] = .request(budget.uid)
        decisions.placements[skipped.id] = .skip
        decisions.acceptedSuggestions[invoice.id] = invoice.suggestions
        #expect(plan.counts(decisions: decisions).filed == 1)

        let batch = await environment.importEngine.importDocuments(
            plan: plan, decisions: decisions, options: .init(readScans: false), progress: progress, context: context
        )
        #expect(batch.documentsAdded == 1)
        #expect(batch.skipped == 1)
        #expect(budget.attachmentList.first?.needsReview == false)
        #expect(budget.attachmentList.first?.matchNote == "Filed by you.")
        #expect(budget.feeList.map(\.amount) == [Decimal(string: "12.50")!])

        await environment.importEngine.revert(batch, context: context)
        #expect(budget.feeList.isEmpty)
        #expect(budget.attachmentList.isEmpty)
    }

    @Test("An interrupted import carries on without filing anything twice")
    func resume() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let folder = try ScratchFolder()
        for index in 1...6 { try folder.write("file \(index).txt", "Document number \(index).") }
        let (plan, _) = try await scan([folder.url], environment)

        // A first run stopped after two files: simulate with a two-item plan
        // filed into the batch, then a quit with the full plan kept.
        var partial = plan
        partial.items = Array(plan.items.prefix(2))
        let batch = await environment.importEngine.importDocuments(
            plan: partial, decisions: .init(), options: .init(readScans: false),
            progress: DocumentImportProgress(), context: context
        )
        batch.state = .running
        batch.resumeData = try JSONEncoder().encode(DocumentImportResume(plan: plan, decisions: .init(), options: .init(readScans: false)))
        try context.save()

        #expect(environment.importEngine.interruptedImports(context: context).map(\.uid) == [batch.uid])
        await environment.importEngine.resume(batch, progress: DocumentImportProgress(), context: context)
        #expect(batch.state == .completed)
        #expect(batch.resumeData == nil)
        let filed = try context.fetch(FetchDescriptor<Custodian.Attachment>())
        #expect(filed.count == 6)
        #expect(Set(filed.map(\.sha256)).count == 6)
        #expect(environment.importEngine.interruptedImports(context: context).isEmpty)
    }

    @Test("Filing from the review tray: an email becomes correspondence")
    func reviewTray() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let request = makeRequest("Budget Workpapers", number: "", in: environment)
        let folder = try ScratchFolder()
        try folder.write("unknown.eml", testEmail(subject: "Hello", messageID: "c3@example.gov"))
        try folder.write("unknown.txt", "Who knows.")
        let (plan, progress) = try await scan([folder.url], environment)
        await environment.importEngine.importDocuments(plan: plan, decisions: .init(), options: .init(readScans: false),
                                                       progress: progress, context: context)
        let tray = try context.fetch(FetchDescriptor<Custodian.Attachment>()).filter(\.needsReview)
        #expect(tray.count == 2)
        for attachment in tray { await environment.importEngine.file(attachment, on: request, context: context) }
        #expect(request.emailList.map(\.subject) == ["Hello"])
        #expect(request.attachmentList.map(\.fileName) == ["unknown.txt"])
        #expect(request.attachmentList.allSatisfy { !$0.needsReview })
    }
}
