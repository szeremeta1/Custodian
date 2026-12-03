//
//  RequestBatchTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One request sent to many agencies (schema V10): making a batch, filing
//  it, reading it as a grid, its letters and CSV, export and import, the
//  assistant tools and where the window was. All records are invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

// MARK: - Pure

@Suite("Batches: stages and progress")
struct BatchProgressTests {
    private func row(_ stage: BatchStage, pages: ReleaseTotals = ReleaseTotals(), fees: FeeSettlement = .zero) -> BatchRow {
        BatchRow(
            requestUID: UUID(), agencyName: "Agency", referenceNumber: "", lawName: "OPRA", statusName: "",
            stage: stage, filedOn: nil, dueOn: nil, businessDaysOverdue: nil, answeredOn: nil,
            confirmationNumber: "", pages: pages, fees: fees
        )
    }

    @Test("Resolved wins over everything, a draft is never late, and a late response wins over a partial reply")
    func stages() {
        #expect(BatchStage.stage(isOpen: false, isFiled: true, isOverdue: true, hasReply: true) == .resolved)
        #expect(BatchStage.stage(isOpen: false, isFiled: false, isOverdue: false, hasReply: false) == .resolved)
        #expect(BatchStage.stage(isOpen: true, isFiled: false, isOverdue: true, hasReply: true) == .notFiled)
        #expect(BatchStage.stage(isOpen: true, isFiled: true, isOverdue: true, hasReply: true) == .overdue)
        #expect(BatchStage.stage(isOpen: true, isFiled: true, isOverdue: false, hasReply: true) == .replied)
        #expect(BatchStage.stage(isOpen: true, isFiled: true, isOverdue: false, hasReply: false) == .waiting)
    }

    @Test("Progress counts each stage once and adds pages and fees up")
    func progress() {
        let rows = [
            row(.notFiled),
            row(.waiting),
            row(.overdue),
            row(.replied, pages: ReleaseTotals(releasedInFull: 10, releasedInPart: 2, withheld: 1)),
            row(.resolved, pages: ReleaseTotals(releasedInFull: 30, releasedInPart: 0, withheld: 4),
                fees: FeeSettlement(paid: 12.5, outstanding: 5, waived: 2)),
            row(.resolved, fees: FeeSettlement(paid: 0, outstanding: 7.25, waived: 0)),
        ]
        let progress = BatchProgress(rows: rows)
        #expect(progress.requestCount == 6)
        #expect(progress.notFiledCount == 1)
        #expect(progress.filedCount == 5)
        #expect(progress.answeredCount == 3)
        #expect(progress.overdueCount == 1)
        #expect(progress.resolvedCount == 2)
        #expect(progress.resolvedShare == 2.0 / 6.0)
        #expect(progress.pages == ReleaseTotals(releasedInFull: 40, releasedInPart: 2, withheld: 5))
        #expect(progress.fees.paid == 12.5)
        #expect(progress.fees.outstanding == 12.25)
        #expect(progress.fees.waived == 2)
        #expect(progress.fees.billed == progress.fees.paid + progress.fees.outstanding + progress.fees.waived)
        #expect(progress.summary == "6 requests · 5 filed · 3 answered · 1 overdue")
    }

    @Test("An empty batch has no share to divide, and the summary leaves overdue out when nothing is late")
    func edges() {
        let empty = BatchProgress(rows: [])
        #expect(empty.requestCount == 0)
        #expect(empty.resolvedShare == 0)
        #expect(BatchProgress(rows: [row(.waiting)]).summary == "1 request · 1 filed · 0 answered")
    }

    @Test("Letter file names are safe on any volume")
    func fileNames() {
        #expect(RequestBatchService.fileName(referenceNumber: "R-042", agencyName: "Township of Example") == "R-042 Township of Example")
        #expect(RequestBatchService.fileName(referenceNumber: "", agencyName: "Clerk/Records: North") == "Clerk-Records- North")
        #expect(RequestBatchService.fileName(referenceNumber: " ", agencyName: "") == "Letter")
        #expect(RequestBatchService.fileName(referenceNumber: "R-1", agencyName: String(repeating: "x", count: 300)).count == 120)
    }
}

// MARK: - Workflow

@Suite("Batches: creating and filing")
@MainActor
struct RequestBatchWorkflowTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var workflow: RequestWorkflowService { environment.workflow }

    private func agency(_ name: String, law: String = "") -> Agency {
        let agency = Agency(name: name)
        agency.defaultLawID = law
        context.insert(agency)
        return agency
    }

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    @Test("A batch makes one draft per agency, each under its agency's law, with the batch's wording")
    func createsOnePerAgency() throws {
        let town = agency("Township of Example")
        let bureau = agency("Federal Bureau of Examples", law: FederalFOIA.lawID)
        let workspace = Workspace(name: "Body Cameras")
        context.insert(workspace)

        let batch = try workflow.createBatch(
            BatchDraft(name: "  Body camera policies  ", requestText: "All body camera policies.", note: " first wave ", isCommercialUse: true),
            agencies: [town, bureau, town],
            in: workspace,
            context: context
        )

        #expect(batch.name == "Body camera policies")
        #expect(batch.note == "first wave")
        #expect(batch.requestText == "All body camera policies.")
        let requests = batch.requestsByAgency
        #expect(requests.count == 2, "an agency named twice gets one request")
        #expect(requests.map { $0.agency?.name } == ["Federal Bureau of Examples", "Township of Example"])
        let toBureau = try #require(requests.first { $0.agency === bureau })
        let toTown = try #require(requests.first { $0.agency === town })
        #expect(toBureau.lawID == FederalFOIA.lawID)
        #expect(toTown.lawID == workspace.defaultLawID)
        for request in requests {
            #expect(request.title == "Body camera policies")
            #expect(request.requestText == "All body camera policies.")
            #expect(request.isCommercialUse)
            #expect(request.workspace === workspace)
            #expect(request.batch === batch)
            #expect(request.submittedAt == nil, "nothing is filed by making a batch")
            #expect(request.statutoryDueAt == nil)
            #expect(request.eventList.contains { $0.kind == .created })
        }
        #expect(try context.fetch(FetchDescriptor<RequestBatch>()).count == 1)
    }

    @Test("Each request takes the library's next reference number, and no two share one")
    func referenceNumbers() throws {
        workflow.createRequest(title: "Earlier", in: nil, agency: nil, referenceNumber: "R-041", context: context)
        let agencies = ["Alpha", "Bravo", "Charlie"].map { agency($0) }
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "Overtime records."), agencies: agencies, in: nil, context: context)
        #expect(batch.requestsByAgency.map(\.registerID) == ["R-042", "R-043", "R-044"])

        let added = workflow.addAgencies([agency("Delta")], to: batch, in: nil, context: context)
        #expect(added.map(\.registerID) == ["R-045"])
        let all = try context.fetch(FetchDescriptor<RecordsRequest>()).map(\.registerID)
        #expect(Set(all).count == all.count)
    }

    @Test("A batch needs a name and at least one agency, and a refused batch leaves nothing behind")
    func refusals() throws {
        let town = agency("Township of Example")
        #expect(throws: RequestBatchError.noName) {
            try workflow.createBatch(BatchDraft(name: "  ", requestText: "x"), agencies: [town], in: nil, context: context)
        }
        #expect(throws: RequestBatchError.noAgencies) {
            try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: [], in: nil, context: context)
        }
        #expect(try context.fetch(FetchDescriptor<RequestBatch>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<RecordsRequest>()).isEmpty)
    }

    @Test("Adding agencies skips the ones already in the batch and uses the batch's wording")
    func addAgencies() throws {
        let town = agency("Township of Example")
        let county = agency("Example County")
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "Overtime records.", isCommercialUse: true), agencies: [town], in: nil, context: context)
        let added = workflow.addAgencies([town, county, county], to: batch, in: nil, context: context)
        #expect(added.count == 1)
        #expect(added.first?.agency === county)
        #expect(added.first?.requestText == "Overtime records.")
        #expect(added.first?.title == "Overtime")
        #expect(added.first?.isCommercialUse == true)
        #expect(batch.requestList.count == 2)
        #expect(workflow.addAgencies([town, county], to: batch, in: nil, context: context).isEmpty)
    }

    @Test("Mark Batch Submitted gives every request its own due date under its own law, the same one Mark Submitted gives")
    func filesWithOwnDeadlines() throws {
        let town = agency("Township of Example", law: NewJerseyOPRA.lawID)
        let bureau = agency("Federal Bureau of Examples", law: FederalFOIA.lawID)
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "Overtime records."), agencies: [town, bureau], in: nil, context: context)
        let filedOn = Self.day(2026, 3, 2)
        let toTown = try #require(batch.requestList.first { $0.agency === town })
        let toBureau = try #require(batch.requestList.first { $0.agency === bureau })
        toBureau.submissionMethod = .portal

        #expect(workflow.markBatchSubmitted(batch, on: filedOn, context: context) == 2)

        let engine = environment.deadlineEngine
        let opraDue = try #require(engine.statutoryDueDate(forSubmissionOn: filedOn, lawID: NewJerseyOPRA.lawID))
        let foiaDue = try #require(engine.statutoryDueDate(forSubmissionOn: filedOn, lawID: FederalFOIA.lawID))
        #expect(opraDue != foiaDue)
        #expect(toTown.statutoryDueAt == opraDue)
        #expect(toBureau.statutoryDueAt == foiaDue)
        #expect(toBureau.submissionMethod == .portal, "each request keeps its own delivery method")

        // The same request filed on its own lands in the same place.
        let alone = workflow.createRequest(title: "Overtime", in: nil, agency: town, context: context)
        workflow.markSubmitted(alone, on: filedOn, method: alone.submissionMethod, context: context)
        #expect(alone.statutoryDueAt == toTown.statutoryDueAt)
        #expect(alone.submittedAt == toTown.submittedAt)
        #expect(alone.statusKey == toTown.statusKey)
        #expect(toTown.eventList.contains { $0.kind == .submitted })
    }

    @Test("Filing a batch leaves requests already filed, and archived ones, alone")
    func filesOnlyUnfiled() throws {
        let agencies = ["Alpha", "Bravo", "Charlie"].map { agency($0) }
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: agencies, in: nil, context: context)
        let requests = batch.requestsByAgency
        let early = Self.day(2026, 1, 5)
        workflow.markSubmitted(requests[0], on: early, method: .mail, context: context)
        workflow.archive([requests[1]], context: context)

        #expect(workflow.unfiledRequests(in: batch).map { $0.agency?.name } == ["Charlie"])
        #expect(workflow.markBatchSubmitted(batch, on: Self.day(2026, 3, 2), context: context) == 1)
        #expect(requests[0].submittedAt == early)
        #expect(requests[0].submissionMethod == .mail)
        #expect(requests[1].submittedAt == nil)
        #expect(requests[2].submittedAt != nil)
        #expect(workflow.markBatchSubmitted(batch, on: Self.day(2026, 3, 3), context: context) == 0)
    }

    @Test("Requests join, move between and leave batches without changing otherwise")
    func membership() throws {
        let first = workflow.createRequest(title: "Dispatch logs", in: nil, agency: nil, context: context)
        first.requestText = "Dispatch logs for March."
        let second = workflow.createRequest(title: "Dispatch logs, county", in: nil, agency: nil, context: context)

        let batch = try workflow.groupIntoNewBatch([first, second], name: " Dispatch ", context: context)
        #expect(batch.name == "Dispatch")
        #expect(batch.requestText == "Dispatch logs for March.")
        #expect(batch.requestList.count == 2)
        #expect(first.title == "Dispatch logs")
        #expect(first.eventList.contains { $0.title == "Added to Batch" })
        #expect(throws: RequestBatchError.noName) {
            try workflow.groupIntoNewBatch([first], name: "", context: context)
        }

        let other = try workflow.groupIntoNewBatch([], name: "Other", context: context)
        let eventsBefore = first.eventList.count
        workflow.addRequests([first], to: other, context: context)
        #expect(first.batch === other)
        #expect(batch.requestList.count == 1)
        workflow.addRequests([first], to: other, context: context)
        #expect(first.eventList.count == eventsBefore + 1, "joining the batch it is in changes nothing")

        workflow.removeFromBatch([first, second], context: context)
        #expect(first.batch == nil)
        #expect(second.batch == nil)
        #expect(first.eventList.contains { $0.title == "Removed from Batch" })
        #expect(try context.fetch(FetchDescriptor<RecordsRequest>()).count == 2)
    }

    @Test("Renaming a batch leaves its requests' titles; removing it keeps every request")
    func renameAndRemove() throws {
        let agencies = ["Alpha", "Bravo"].map { agency($0) }
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: agencies, in: nil, context: context)
        let requests = batch.requestList

        try workflow.updateBatch(batch, name: " Overtime 2026 ", note: " second wave ", context: context)
        #expect(batch.name == "Overtime 2026")
        #expect(batch.note == "second wave")
        #expect(requests.allSatisfy { $0.title == "Overtime" })
        #expect(throws: RequestBatchError.noName) {
            try workflow.updateBatch(batch, name: " ", note: "", context: context)
        }
        #expect(batch.name == "Overtime 2026")

        workflow.deleteBatch(batch, context: context)
        #expect(try context.fetch(FetchDescriptor<RequestBatch>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<RecordsRequest>()).count == 2)
        #expect(requests.allSatisfy { $0.batch == nil })
        #expect(requests.allSatisfy { request in request.eventList.contains { $0.title == "Removed from Batch" } })
    }

    @Test("Deleting a request takes it out of its batch and leaves the batch and the others")
    func deletingARequest() async throws {
        let agencies = ["Alpha", "Bravo"].map { agency($0) }
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: agencies, in: nil, context: context)
        let doomed = try #require(batch.requestsByAgency.first)
        await workflow.delete(doomed, context: context)
        #expect(try context.fetch(FetchDescriptor<RequestBatch>()).count == 1)
        #expect(batch.requestList.map { $0.agency?.name } == ["Bravo"])
    }

    @Test("The batch's timeline entries keep each request's timeline intact")
    func timelineStaysSealed() throws {
        let town = agency("Township of Example")
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: [town], in: nil, context: context)
        let request = try #require(batch.requestList.first)
        workflow.markBatchSubmitted(batch, on: Self.day(2026, 3, 2), context: context)
        workflow.removeFromBatch([request], context: context)
        #expect(request.eventList.allSatisfy { !$0.seal.isEmpty })
        #expect(TimelineSealer.report(for: request).isIntact)
    }
}

// MARK: - Undo

@Suite("Batches: undo")
@MainActor
struct RequestBatchUndoTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private let undoManager = UndoManager()

    init() {
        environment.modelContainer.mainContext.undoManager = undoManager
    }

    /// Turns the run loop, which closes the current undo group as the end
    /// of a click does in the app.
    private func finishEvent() async {
        turnRunLoop()
        try? await Task.sleep(for: .milliseconds(20))
        turnRunLoop()
    }

    private nonisolated func turnRunLoop() {
        RunLoop.main.run(until: .now + 0.05)
    }

    @Test("Making a batch is one Undo: the batch and every draft go together")
    func undoCreate() async throws {
        let agencies = ["Alpha", "Bravo", "Charlie"].map { name -> Agency in
            let agency = Agency(name: name)
            context.insert(agency)
            return agency
        }
        try context.save()
        await finishEvent()
        undoManager.removeAllActions()

        try environment.workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: agencies, in: nil, context: context)
        await finishEvent()
        #expect(try context.fetch(FetchDescriptor<RecordsRequest>()).count == 3)
        #expect(undoManager.undoActionName == "New Batch")

        undoManager.undo()
        context.processPendingChanges()
        #expect(try context.fetch(FetchDescriptor<RecordsRequest>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<RequestBatch>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<Agency>()).count == 3)
    }

    @Test("Mark Batch Submitted is one Undo: every request is a draft again")
    func undoSubmit() async throws {
        let agencies = ["Alpha", "Bravo"].map { name -> Agency in
            let agency = Agency(name: name)
            context.insert(agency)
            return agency
        }
        let batch = try environment.workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: agencies, in: nil, context: context)
        await finishEvent()
        undoManager.removeAllActions()

        environment.workflow.markBatchSubmitted(batch, on: .now, context: context)
        await finishEvent()
        #expect(batch.requestList.allSatisfy { $0.submittedAt != nil })
        #expect(undoManager.undoActionName == "Mark Batch Submitted")

        undoManager.undo()
        context.processPendingChanges()
        #expect(batch.requestList.count == 2)
        #expect(batch.requestList.allSatisfy { $0.submittedAt == nil && $0.statutoryDueAt == nil })
    }
}

// MARK: - Grid, CSV and letters

@Suite("Batches: grid, CSV and letters")
@MainActor
struct RequestBatchGridTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var workflow: RequestWorkflowService { environment.workflow }

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    /// Four agencies: a draft, one waiting, one long overdue and one
    /// closed with pages and a fee.
    private func makeBatch() throws -> (batch: RequestBatch, now: Date) {
        let agencies = ["Alpha", "Bravo", "Charlie", "Delta"].map { name -> Agency in
            let agency = Agency(name: name)
            agency.defaultLawID = NewJerseyOPRA.lawID
            context.insert(agency)
            return agency
        }
        workflow.createRequest(title: "Earlier", in: nil, agency: nil, referenceNumber: "R-009", context: context)
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "Overtime records."), agencies: agencies, in: nil, context: context)
        let requests = batch.requestsByAgency
        let now = Self.day(2026, 3, 9)
        // Bravo: filed the working day before; Charlie: filed in January.
        workflow.markSubmitted(requests[1], on: Self.day(2026, 3, 6), method: .email, context: context)
        workflow.markSubmitted(requests[2], on: Self.day(2026, 1, 5), method: .email, context: context)
        workflow.markSubmitted(requests[3], on: Self.day(2026, 1, 5), method: .email, confirmationNumber: "D-77", context: context)
        try workflow.recordRelease(
            receivedOn: Self.day(2026, 1, 12), pagesReleasedInFull: 40, pagesReleasedInPart: 5, pagesWithheld: 3,
            to: requests[3], context: context
        )
        workflow.addFee(amount: 20, kind: .charged, note: "Copies", to: requests[3], context: context)
        workflow.addFee(amount: 12.5, kind: .paid, note: "Check", to: requests[3], context: context)
        workflow.recordResponse(requests[3], outcome: .complete, summary: "All records provided.", on: Self.day(2026, 1, 12), context: context)
        return (batch, now)
    }

    @Test("The grid has one line per agency, and its figures are the deadline agenda's, the ledger's and the fee settlement's")
    func rows() throws {
        let (batch, now) = try makeBatch()
        let rows = environment.batches.rows(for: batch, asOf: now)
        #expect(rows.map(\.agencyName) == ["Alpha", "Bravo", "Charlie", "Delta"])
        #expect(rows.map(\.referenceNumber) == ["R-010", "R-011", "R-012", "R-013"])
        #expect(rows.map(\.stage) == [.notFiled, .waiting, .overdue, .resolved])
        #expect(rows.allSatisfy { $0.lawName == "OPRA" })

        let requests = batch.requestsByAgency
        #expect(rows[0].filedOn == nil)
        #expect(rows[0].dueOn == nil)
        #expect(rows[0].businessDaysOverdue == nil)
        #expect(rows[1].dueOn == requests[1].effectiveDueDate)
        #expect(rows[1].businessDaysOverdue == nil)

        // Overdue days are the agenda's, not a second calculation.
        let assessment = environment.agenda.assessment(for: requests[2], asOf: now)
        guard case .overdue(let days) = assessment.phase else {
            Issue.record("the January request should be overdue in March")
            return
        }
        #expect(rows[2].businessDaysOverdue == days)
        #expect(days > 0)

        #expect(rows[3].businessDaysOverdue == nil, "a closed request is never late")
        #expect(rows[3].confirmationNumber == "D-77")
        #expect(rows[3].pages == requests[3].releaseTotals)
        #expect(rows[3].pages.pageCount == 48)
        #expect(rows[3].fees == requests[3].feeSettlement)
        #expect(rows[3].fees.billed == 20)
        #expect(rows[3].fees.paid == 12.5)
        #expect(rows[3].fees.outstanding == 7.5)
        #expect(rows[3].answeredOn != nil)

        let progress = environment.batches.progress(for: batch, asOf: now)
        #expect(progress.summary == "4 requests · 3 filed · 1 answered · 1 overdue")
        #expect(progress.pages.pageCount == 48)
        #expect(progress.fees.outstanding == 7.5)
    }

    @Test("An archived request stays in the grid but is never late there")
    func archivedIsNotLate() throws {
        let (batch, now) = try makeBatch()
        let late = batch.requestsByAgency[2]
        workflow.archive([late], context: context)
        let row = environment.batches.row(for: late, asOf: now)
        #expect(row.stage == .waiting)
        #expect(row.businessDaysOverdue == nil)
        #expect(environment.batches.rows(for: batch, asOf: now).count == 4)
    }

    @Test("The progress CSV has a header and one line per agency, and reads back")
    func csv() throws {
        let (batch, now) = try makeBatch()
        let data = environment.batches.csvData(for: batch, asOf: now)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(data.starts(with: [0xEF, 0xBB, 0xBF]), "starts with a byte-order mark, as every CSV export does")
        let body = text.hasPrefix(ExportService.byteOrderMark) ? String(text.dropFirst()) : text
        let lines = CSV.parse(body).filter { !$0.allSatisfy(\.isEmpty) }
        #expect(lines.count == 5)
        #expect(lines[0] == RequestBatchService.csvHeaders)
        #expect(lines.allSatisfy { $0.count == RequestBatchService.csvHeaders.count })
        func cell(_ line: Int, _ header: String) -> String {
            RequestBatchService.csvHeaders.firstIndex(of: header).map { lines[line][$0] } ?? "missing"
        }
        #expect(cell(1, "Agency") == "Alpha")
        #expect(cell(1, "Progress") == "Not Filed")
        #expect(cell(3, "Progress") == "Overdue")
        #expect(Int(cell(3, "Business Days Overdue")) ?? 0 > 0)
        #expect(cell(4, "Progress") == "Resolved")
        #expect(cell(4, "Pages in Full") == "40")
        #expect(cell(4, "Pages Withheld") == "3")
        #expect(cell(4, "Fees Charged") == "20")
        #expect(cell(4, "Fees Outstanding") == "7.5")
        #expect(cell(4, "Confirmation #") == "D-77")
        #expect(cell(4, "UID") == batch.requestsByAgency[3].uid.uuidString)
    }

    @Test("Every agency gets its own letter, citing its own law")
    func letters() throws {
        let town = Agency(name: "Township of Example")
        town.defaultLawID = NewJerseyOPRA.lawID
        let bureau = Agency(name: "Federal Bureau of Examples")
        bureau.defaultLawID = FederalFOIA.lawID
        let twin = Agency(name: "Township of Example")
        twin.defaultLawID = NewJerseyOPRA.lawID
        [town, bureau, twin].forEach(context.insert)
        let batch = try workflow.createBatch(BatchDraft(name: "Overtime", requestText: "Overtime records for 2025."), agencies: [town, bureau, twin], in: nil, context: context)
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())

        let letters = environment.batches.letters(for: batch, templates: templates)
        #expect(letters.count == 3)
        let toBureau = try #require(letters.first { $0.agencyName == "Federal Bureau of Examples" })
        let toTown = try #require(letters.first { $0.agencyName == "Township of Example" })
        #expect(toBureau.document.body.contains("Freedom of Information Act"))
        #expect(!toTown.document.body.contains("Freedom of Information Act"))
        #expect(toTown.document.body.contains("Open Public Records Act"))
        #expect(letters.allSatisfy { $0.document.body.contains("Overtime records for 2025.") })
        // Two agencies with one name and no reference numbers still get
        // two files.
        #expect(Set(letters.map { $0.fileName.lowercased() }).count == 3)

        let folder = FileManager.default.temporaryDirectory
            .appending(path: "BatchLetters-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let written = try environment.batches.writeLetters(letters, to: folder)
        #expect(written.count == 3)
        for url in written {
            #expect(url.pathExtension == "pdf")
            #expect(try Data(contentsOf: url).starts(with: Data("%PDF".utf8)))
        }
        #expect(environment.batches.letters(for: batch, templates: []).isEmpty, "no template, no letter")
    }
}

// MARK: - Export and import

@Suite("Batches: export and import")
@MainActor
struct RequestBatchExportTests {
    @Test("A CSV export re-imports the batch, and reverting the import takes the batch back")
    func roundTrip() async throws {
        let source = makeImportEnvironment()
        let sourceContext = source.modelContainer.mainContext
        let agencies = ["Alpha", "Bravo"].map { name -> Agency in
            let agency = Agency(name: name)
            sourceContext.insert(agency)
            return agency
        }
        let batch = try source.workflow.createBatch(BatchDraft(name: "Overtime", requestText: "Overtime records."), agencies: agencies, in: nil, context: sourceContext)
        let alone = source.workflow.createRequest(title: "On its own", in: nil, agency: nil, context: sourceContext)
        let csv = ExportService.csvData(batch.requestsByAgency + [alone], statusCatalog: source.statusCatalog)

        let destination = makeImportEnvironment()
        let destinationContext = destination.modelContainer.mainContext
        let preview = try ImportService.preview(csvData: csv)
        let mapping = ImportService.guessMapping(headers: preview.headers)
        for field in [ImportField.batchName, .batchID] {
            #expect(mapping.columns[field] != nil, "\(field.rawValue) did not auto-map")
        }
        let outcome = ImportService.importThroughEngine(preview: preview, mapping: mapping, environment: destination, context: destinationContext)
        #expect(outcome.created == 3)

        let batches = try destinationContext.fetch(FetchDescriptor<RequestBatch>())
        #expect(batches.count == 1, "two rows of one batch make one batch")
        let landed = try #require(batches.first)
        #expect(landed.uid == batch.uid)
        #expect(landed.name == "Overtime")
        #expect(landed.requestList.count == 2)
        #expect(Set(landed.requestList.map(\.uid)) == Set(batch.requestList.map(\.uid)))
        let imported = try destinationContext.fetch(FetchDescriptor<RecordsRequest>())
        #expect(imported.first { $0.uid == alone.uid }?.batch == nil)

        let importBatch = try #require(try destinationContext.fetch(FetchDescriptor<ImportBatch>()).first)
        await destination.importEngine.revert(importBatch, context: destinationContext)
        #expect(try destinationContext.fetch(FetchDescriptor<RecordsRequest>()).isEmpty)
        #expect(try destinationContext.fetch(FetchDescriptor<RequestBatch>()).isEmpty)
    }

    @Test("Importing into a library that has the batch joins it instead of making a second one, and reverting keeps it")
    func joinsExistingBatch() async throws {
        let source = makeImportEnvironment()
        let sourceContext = source.modelContainer.mainContext
        let agency = Agency(name: "Alpha")
        sourceContext.insert(agency)
        let batch = try source.workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: [agency], in: nil, context: sourceContext)
        let csv = ExportService.csvData(batch.requestList, statusCatalog: source.statusCatalog)

        let destination = makeImportEnvironment()
        let destinationContext = destination.modelContainer.mainContext
        let existing = RequestBatch(name: "Overtime", requestText: "x")
        existing.uid = batch.uid
        destinationContext.insert(existing)
        try destinationContext.save()

        let preview = try ImportService.preview(csvData: csv)
        let mapping = ImportService.guessMapping(headers: preview.headers)
        _ = ImportService.importThroughEngine(preview: preview, mapping: mapping, environment: destination, context: destinationContext)
        #expect(try destinationContext.fetch(FetchDescriptor<RequestBatch>()).count == 1)
        #expect(existing.requestList.count == 1)

        let importBatch = try #require(try destinationContext.fetch(FetchDescriptor<ImportBatch>()).first)
        await destination.importEngine.revert(importBatch, context: destinationContext)
        #expect(try destinationContext.fetch(FetchDescriptor<RequestBatch>()).count == 1, "a batch the import didn't make is never removed")
        #expect(existing.requestList.isEmpty)
    }

    @Test("The JSON export names each request's batch")
    func json() throws {
        let source = makeImportEnvironment()
        let context = source.modelContainer.mainContext
        let agency = Agency(name: "Alpha")
        context.insert(agency)
        let batch = try source.workflow.createBatch(BatchDraft(name: "Overtime", requestText: "x"), agencies: [agency], in: nil, context: context)
        let data = try ExportService.jsonData(batch.requestList, statusCatalog: source.statusCatalog)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains("Overtime"))
        #expect(text.contains(batch.uid.uuidString))
    }
}

// MARK: - Assistants

@Suite("Assistants: batches")
@MainActor
struct AssistantBatchToolTests {
    @Test("add_to_batch makes a batch when asked, list_batches and get_batch read it, and get_request names it")
    func addAndRead() async throws {
        let fixture = AssistantFixture()
        let missing = await fixture.call("add_to_batch", ["request": fixture.overdueID, "batch": "Minutes"])
        #expect(missing.isError)

        let first = await fixture.call("add_to_batch", ["request": fixture.overdueID, "batch": "Minutes", "create": true])
        #expect(!first.isError)
        let second = await fixture.call("add_to_batch", ["request": fixture.freshID, "batch": "minutes"])
        #expect(!second.isError)
        let batch = try #require(fixture.overdue.batch)
        #expect(fixture.fresh.batch === batch)
        #expect(try fixture.context.fetch(FetchDescriptor<RequestBatch>()).count == 1)

        let again = await fixture.call("add_to_batch", ["request": fixture.freshID, "batch": "Minutes"])
        #expect(again.isError)

        let list = await fixture.call("list_batches")
        #expect(list["batches"]?[0]?["request_count"]?.numberValue == 2)
        #expect(list["batches"]?[0]?["overdue"]?.numberValue == 1)
        #expect(list["batches"]?[0]?["filed"]?.numberValue == 2)

        let detail = await fixture.call("get_batch", ["batch": .string(batch.uid.uuidString)])
        #expect(!detail.isError)
        #expect(detail["requests"]?[0]?["progress"]?.stringValue == "overdue")
        #expect((detail["requests"]?[0]?["business_days_overdue"]?.numberValue ?? 0) > 0)
        #expect(detail["requests"]?[1]?["progress"]?.stringValue == "waiting")

        let request = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(request["batch"]?["id"]?.stringValue == batch.uid.uuidString)

        let unknown = await fixture.call("get_batch", ["batch": "No such batch"])
        #expect(unknown.isError)
    }

    @Test("Undo takes a request back out of a batch, and puts it back after remove_from_batch")
    func undo() async throws {
        let fixture = AssistantFixture()
        let add = await fixture.call("add_to_batch", ["request": fixture.overdueID, "batch": "Minutes", "create": true])
        let batch = try #require(fixture.overdue.batch)
        let move = await fixture.call("add_to_batch", ["request": fixture.freshID, "batch": "Minutes"])
        #expect(!move.isError)

        try await fixture.hub.undo(try fixture.activityID(move))
        #expect(fixture.fresh.batch == nil)
        #expect(fixture.overdue.batch === batch)

        let remove = await fixture.call("remove_from_batch", ["request": fixture.overdueID])
        #expect(!remove.isError)
        #expect(fixture.overdue.batch == nil)
        try await fixture.hub.undo(try fixture.activityID(remove))
        #expect(fixture.overdue.batch === batch)

        let notInOne = await fixture.call("remove_from_batch", ["request": fixture.freshID])
        #expect(notInOne.isError)
        _ = add
    }

    @Test("Joining a batch changes the request's version, so a stale edit is refused")
    func version() async throws {
        let fixture = AssistantFixture()
        let before = fixture.version(fixture.overdue)
        _ = await fixture.call("add_to_batch", ["request": fixture.overdueID, "batch": "Minutes", "create": true])
        #expect(fixture.version(fixture.overdue) != before)
    }
}

// MARK: - Navigation

@Suite("Batches: sidebar")
@MainActor
struct RequestBatchNavigationTests {
    private let environment = makeImportEnvironment()
    private var context: ModelContext { environment.modelContainer.mainContext }

    @Test("A window left on a batch reopens there, and on nothing once the batch is gone")
    func restoration() throws {
        let batch = try environment.workflow.groupIntoNewBatch([], name: "Overtime", context: context)
        let key = NavigationRestoration.key(for: .batch(batch))
        #expect(key == "batch:\(batch.uid.uuidString)")
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: context) == .batch(batch))

        environment.workflow.deleteBatch(batch, context: context)
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: context) == nil)
        #expect(NavigationRestoration.sidebarItem(forKey: "batch:not-a-uuid", context: context) == nil)
    }

    @Test("A batch's list shows its own unarchived requests and nothing else")
    func listScope() throws {
        let workflow = environment.workflow
        let inBatch = workflow.createRequest(title: "In", in: nil, agency: nil, context: context)
        let archived = workflow.createRequest(title: "Archived", in: nil, agency: nil, context: context)
        let outside = workflow.createRequest(title: "Out", in: nil, agency: nil, context: context)
        let batch = try workflow.groupIntoNewBatch([inBatch, archived], name: "Overtime", context: context)
        workflow.archive([archived], context: context)

        let item = SidebarItem.batch(batch)
        #expect(item.listIncludes(inBatch))
        #expect(!item.listIncludes(archived))
        #expect(!item.listIncludes(outside))
        #expect(item.title == "Overtime")
        #expect(SidebarItem.allRequests.listIncludes(inBatch))
    }

    @Test("Opening a batch selects it with no request picked, and a removed batch falls back to All Requests")
    func appState() throws {
        let appState = AppState()
        let request = environment.workflow.createRequest(title: "In", in: nil, agency: nil, context: context)
        let batch = try environment.workflow.groupIntoNewBatch([request], name: "Overtime", context: context)
        appState.selectedRequest = request
        appState.open(batch)
        #expect(appState.selectedBatch === batch)
        #expect(appState.selectedRequests.isEmpty)

        environment.workflow.deleteBatch(batch, context: context)
        appState.dropDeletedSelections()
        #expect(appState.sidebarSelection == .allRequests)
    }
}
