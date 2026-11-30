//
//  RequestImportEngineTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Importing requests through ImportEngine: reading zips and workbooks,
//  column aliases, status wording, agency name matching, the dedupe tiers,
//  the dry run's counts, and one-step undo and revert of a batch.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Import readers: zip and Excel")
struct ImportReaderTests {
    @Test("Deflated and stored zip entries read back byte for byte")
    func zipRoundTrip() throws {
        let text = Data(String(repeating: "Responsive records attached. ", count: 200).utf8)
        for deflate in [true, false] {
            let zip = try ZipReader(data: TestZip.make([("Folder/letter.txt", text), ("empty.txt", Data())], deflate: deflate))
            #expect(zip.entries.map(\.path) == ["Folder/letter.txt", "empty.txt"])
            let entry = try #require(zip.entry(named: "Folder/letter.txt"))
            #expect(entry.fileName == "letter.txt")
            #expect(try zip.contents(of: entry) == text)
        }
    }

    @Test("Bytes that aren't a zip are refused, not guessed at")
    func zipRejectsGarbage() {
        #expect(throws: (any Error).self) { try ZipReader(data: Data("not a zip".utf8)) }
    }

    @Test("A workbook's first sheet reads as rows, with shared strings, numbers and dates")
    func workbookRows() throws {
        let data = TestWorkbook.make([
            [.text("Title"), .text("Agency"), .text("Filed"), .text("Fee")],
            [.text("Payroll records"), .text("Township of Example"), .date(45658), .number(12.5)],
            [.text("Police logs"), .text(""), .date(45700), .number(0)],
        ])
        let rows = try XLSXReader.rows(of: data)
        #expect(rows.count == 3)
        #expect(rows[0] == ["Title", "Agency", "Filed", "Fee"])
        #expect(rows[1][0] == "Payroll records")
        #expect(rows[1][2] == "2025-01-01")
        #expect(rows[1][3] == "12.5")
    }

    @Test("The 1904 date system shifts serials by four years")
    func workbook1904() {
        #expect(XLSXReader.dateText(fromSerial: 0, date1904: true) == "1904-01-01")
        #expect(XLSXReader.dateText(fromSerial: 45658, date1904: false) == "2025-01-01")
        #expect(XLSXReader.columnIndex(ofReference: "AB12") == 27)
    }

    @Test("A workbook becomes an import preview")
    func workbookPreview() throws {
        let data = TestWorkbook.make([
            [.text("Request"), .text("Agency Name"), .text("Date Filed")],
            [.text("Budget"), .text("Example County"), .date(45658)],
        ])
        let preview = try ImportService.preview(xlsxData: data)
        #expect(preview.headers == ["Request", "Agency Name", "Date Filed"])
        #expect(preview.rows.count == 1)
    }

    @Test("A table pasted from a spreadsheet (tabs) or as CSV previews the same")
    func pastedTables() throws {
        let tabs = try ImportService.preview(pastedText: "Title\tAgency\nBudget\tExample County\n")
        let commas = try ImportService.preview(pastedText: "Title,Agency\nBudget,Example County\n")
        #expect(tabs.headers == commas.headers)
        #expect(tabs.rows == commas.rows)
    }
}

@Suite("Import mapping: column aliases and status wording")
struct ImportAliasTests {
    @Test("Messy real-world headers map to the right fields")
    func aliases() {
        let headers = ["Request (Description)", "Agency Name", "Date Filed", "OPRA #", "Current Status",
                       "Response Due", "Date Closed", "Records Custodian", "Notes"]
        let mapping = ImportService.guessMapping(headers: headers)
        #expect(mapping.columns[.title] == 0)
        #expect(mapping.columns[.agencyName] == 1)
        #expect(mapping.columns[.submittedDate] == 2)
        #expect(mapping.columns[.confirmationNumber] == 3)
        #expect(mapping.columns[.statusName] == 4)
        #expect(mapping.columns[.dueDate] == 5)
        #expect(mapping.columns[.completedDate] == 6)
        #expect(mapping.columns[.custodianName] == 7)
    }

    @Test("Status wording maps to built-in statuses")
    func statuses() {
        #expect(StatusMapper.builtInStatus(for: "Denied in part") == .partialResponse)
        #expect(StatusMapper.builtInStatus(for: "DENIED") == .denied)
        #expect(StatusMapper.builtInStatus(for: "Records rec'd") == .completed)
        #expect(StatusMapper.builtInStatus(for: "Withdrawn by requester") == .withdrawn)
        #expect(StatusMapper.builtInStatus(for: "No responsive records") == .noResponsiveRecords)
        #expect(StatusMapper.builtInStatus(for: "pending") == .awaitingResponse)
        #expect(StatusMapper.builtInStatus(for: "Sent") == .submitted)
        #expect(StatusMapper.builtInStatus(for: "purple") == nil)
    }

    @Test("Dates come in many shapes")
    func dates() {
        let expected = ImportDateParser.parse("2025-01-06")
        #expect(expected != nil)
        for text in ["1/6/2025", "01/06/2025", "Jan 6, 2025", "January 6, 2025", "2025/01/06", "1/6/25"] {
            #expect(ImportDateParser.parse(text) == expected, "\(text)")
        }
        #expect(ImportDateParser.parse("soon") == nil)
    }
}

@Suite("Import agencies: matching near-duplicate names")
struct AgencyMatcherTests {
    @Test("NJDOT, NJ Dept of Transportation and the full name are one agency")
    func njdot() throws {
        let matcher = AgencyMatcher(names: ["New Jersey Department of Transportation", "Township of Example"])
        for name in ["NJDOT", "NJ Dept of Transportation", "N.J. Department of Transportation"] {
            let match = try #require(matcher.bestMatch(for: name), "\(name)")
            #expect(match.index == 0, "\(name)")
            #expect(match.confidence >= AgencyMatcher.automatic, "\(name)")
        }
    }

    @Test("Different agencies stay apart")
    func distinct() {
        let matcher = AgencyMatcher(names: ["Example County Sheriff's Office", "Township of Example"])
        #expect(matcher.bestMatch(for: "Department of Health")?.confidence ?? 0 < AgencyMatcher.automatic)
    }

    @Test("Spellings of one agency in a sheet cluster together")
    func clusters() {
        let groups = AgencyMatcher.clusters(["Example Twp", "Township of Example", "Example County", "Example Twp."])
        #expect(groups.contains { Set($0) == [0, 1, 3] })
    }
}

@Suite("Import requests: dry run, dedupe, merge, undo and revert")
@MainActor
struct RequestImportEngineTests {
    private func makePlan(_ csv: String, _ environment: AppEnvironment) throws -> (ImportPreview, RequestImportOptions, RequestImportPlan) {
        let context = environment.modelContainer.mainContext
        let preview = try ImportService.preview(csvData: Data(csv.utf8))
        let options = environment.importEngine.automaticOptions(for: preview, context: context)
        return (preview, options, environment.importEngine.planRequests(preview: preview, options: options, context: context))
    }

    @discardableResult
    private func importCSV(_ csv: String, _ environment: AppEnvironment) throws -> ImportBatch {
        let (preview, options, plan) = try makePlan(csv, environment)
        return environment.importEngine.applyRequests(
            plan: plan, preview: preview, options: options, workspace: nil,
            sourceSummary: "test.csv", context: environment.modelContainer.mainContext
        )
    }

    private let header = "Title,Agency,Filed,Status,Confirmation #,Due\n"

    @Test("The dry run counts without writing anything")
    func dryRun() throws {
        let environment = makeImportEnvironment()
        let csv = header + "Budget,Example County,2025-01-06,Pending,W100,\nPayroll,Example County,2025-01-07,Denied,W101,\n,,,,,\n"
        let (_, _, plan) = try makePlan(csv, environment)
        #expect(plan.counts() == RequestImportCounts(add: 2, update: 0, skip: 0, needsReview: 0))
        #expect(try environment.modelContainer.mainContext.fetch(FetchDescriptor<RecordsRequest>()).isEmpty)
    }

    @Test("Importing the same sheet twice adds nothing the second time")
    func exactDuplicates() throws {
        let environment = makeImportEnvironment()
        let csv = header + "Budget,Example County,2025-01-06,Pending,W100,\nPayroll,Example County,2025-01-07,Denied,,\n"
        try importCSV(csv, environment)
        let (_, _, again) = try makePlan(csv, environment)
        #expect(again.counts().add == 0)
        #expect(again.counts().skip + again.counts().update == 2)
    }

    @Test("Confirmation number + agency, then title + agency + filed date, find the same request")
    func dedupeTiers() throws {
        let environment = makeImportEnvironment()
        try importCSV(header + "Budget,Example County,2025-01-06,Pending,W100,\nPayroll,Example County,2025-01-07,Pending,,\n", environment)
        // Retitled but same number: tier 2. Same title/agency/date, no number: tier 3.
        let (_, _, plan) = try makePlan(header + "2025 budget docs,Example County,2025-01-06,Pending,W-100,\nPayroll,Example County,2025-01-07,Pending,,2025-01-20\n", environment)
        #expect(plan.counts().add == 0)
        #expect(plan.rows.allSatisfy { if case .add = $0.suggestion { false } else { true } })
    }

    @Test("Rows that only look similar wait for a person and are skipped until decided")
    func looksSimilar() throws {
        let environment = makeImportEnvironment()
        try importCSV(header + "Police overtime records,Example County,2025-01-06,Pending,,\n", environment)
        let (_, _, plan) = try makePlan(header + "Police overtime record,Example County,2025-01-08,Pending,,\n", environment)
        #expect(plan.counts().needsReview == 1)
        #expect(plan.counts(decisions: [0: .add]).add == 1)
    }

    @Test("A repeated row inside one sheet is imported once")
    func inFileRepeats() throws {
        let environment = makeImportEnvironment()
        let (_, _, plan) = try makePlan(header + "Budget,Example County,2025-01-06,Pending,W100,\nBudget,Example County,2025-01-06,Pending,W100,\n", environment)
        #expect(plan.counts().add == 1)
        #expect(plan.counts().skip == 1)
    }

    @Test("Missing due dates are computed from the law and marked computed; given ones are kept")
    func dueDates() throws {
        let environment = makeImportEnvironment()
        try importCSV(header + "Budget,Example County,2025-01-06,Pending,W100,\nPayroll,Example County,2025-01-06,Pending,W101,2025-03-01\n", environment)
        let requests = try environment.modelContainer.mainContext.fetch(FetchDescriptor<RecordsRequest>())
        let budget = try #require(requests.first { $0.confirmationNumber == "W100" })
        let payroll = try #require(requests.first { $0.confirmationNumber == "W101" })
        #expect(budget.statutoryDueAt != nil)
        #expect(budget.importedDueDateSource == .computed)
        #expect(payroll.importedDueDateSource == .given)
    }

    @Test("A merge fills only empty fields, and reverting puts them back")
    func mergeAndRevert() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        try importCSV(header + "Budget,Example County,2025-01-06,Pending,W100,\n", environment)
        let request = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
        request.custodianName = "Jordan Clerk"
        try context.save()

        let csv = "Title,Agency,Confirmation #,Custodian,Notes\nBudget,Example County,W100,Someone Else,\n"
        let (preview, options, plan) = try makePlan(csv, environment)
        guard case .merge = plan.rows[0].suggestion else {
            Issue.record("Expected a merge, got \(plan.rows[0].suggestion)")
            return
        }
        let batch = environment.importEngine.applyRequests(plan: plan, preview: preview, options: options,
                                                            workspace: nil, sourceSummary: "more.csv", context: context)
        #expect(request.custodianName == "Jordan Clerk")
        #expect(batch.requestsUpdated + batch.skipped == 1)

        let csvWithText = "Title,Agency,Confirmation #,Request Text\nBudget,Example County,W100,All 2025 budget workpapers\n"
        let (p2, o2, plan2) = try makePlan(csvWithText, environment)
        let fill = environment.importEngine.applyRequests(plan: plan2, preview: p2, options: o2,
                                                           workspace: nil, sourceSummary: "text.csv", context: context)
        #expect(request.requestText == "All 2025 budget workpapers")
        await environment.importEngine.revert(fill, context: context)
        #expect(request.requestText.isEmpty)
        #expect(fill.state == .reverted)
        #expect(try context.fetch(FetchDescriptor<RecordsRequest>()).count == 1)
    }

    @Test("Reverting an import removes its requests, agencies, workspaces and timeline, and nothing else")
    func revertRemovesBatch() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let keep = environment.workflow.createRequest(title: "Kept", in: nil, agency: nil, context: context)
        let agenciesBefore = try context.fetchCount(FetchDescriptor<Agency>())
        let batch = try importCSV("Title,Agency,Workspace,Filed\nBudget,Brand New Agency,Imported Work,2025-01-06\n", environment)
        #expect(batch.requestsAdded == 1)
        #expect(try context.fetchCount(FetchDescriptor<Agency>()) == agenciesBefore + 1)

        await environment.importEngine.revert(batch, context: context)
        let remaining = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(remaining.map(\.uid) == [keep.uid])
        #expect(try context.fetchCount(FetchDescriptor<Agency>()) == agenciesBefore)
        #expect(try context.fetch(FetchDescriptor<Workspace>()).allSatisfy { $0.name != "Imported Work" })
        let batchID: UUID? = batch.uid
        #expect(try context.fetchCount(FetchDescriptor<TimelineEvent>(predicate: #Predicate { $0.importBatchID == batchID })) == 0)
        #expect(environment.importEngine.history(context: context).first?.state == .reverted)
    }

    @Test("Undo takes back a whole import in one step")
    func undoWholeBatch() async throws {
        let environment = makeImportEnvironment()
        let context = environment.modelContainer.mainContext
        let undoManager = UndoManager()
        context.undoManager = undoManager
        let batch = try importCSV(header + "Budget,Example County,2025-01-06,Pending,W100,\nPayroll,Example County,2025-01-07,Pending,W101,\n", environment)
        environment.importEngine.registerUndo(for: batch, context: context)
        #expect(undoManager.canUndo)
        #expect(undoManager.undoActionName == "Import of 2 Requests")

        undoManager.undo()
        for _ in 0..<50 where batch.state != .reverted { try await Task.sleep(for: .milliseconds(20)) }
        #expect(batch.state == .reverted)
        #expect(try context.fetchCount(FetchDescriptor<RecordsRequest>()) == 0)
    }
}
