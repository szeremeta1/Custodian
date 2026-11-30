//
//  ArchiveTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Archiving hides a request without changing it: it leaves every list
//  but Archived, every dashboard figure, report and reminder, keeps its
//  status and history, and comes back unchanged when unarchived. Pinned
//  to a fixed "now" so results never drift with the clock.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
@Suite("Archive")
struct ArchiveTests {
    private let environment: AppEnvironment
    private var context: ModelContext { environment.modelContainer.mainContext }
    private var workflow: RequestWorkflowService { environment.workflow }

    init() {
        let store = UserDefaults(suiteName: "CustodianArchiveTests-\(UUID().uuidString)") ?? .standard
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: store
        )
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 10)))
    }

    /// Monday, November 30, 2026.
    private func today() throws -> Date { try day(2026, 11, 30) }

    private func submitted(_ title: String, on date: Date, agency: Agency? = nil) -> RecordsRequest {
        let request = workflow.createRequest(title: title, in: nil, agency: agency, context: context)
        workflow.markSubmitted(request, on: date, method: .email, context: context)
        return request
    }

    private func everyRequest() throws -> [RecordsRequest] {
        try context.fetch(FetchDescriptor<RecordsRequest>())
    }

    // MARK: Workflow

    @Test("Archiving stamps the date and logs it, and leaves status and deadlines alone")
    func archiveKeepsLifecycle() throws {
        let request = submitted("Dispatch logs", on: try day(2025, 4, 7))
        let status = request.statusKey
        let due = request.effectiveDueDate
        let events = request.eventList.count

        workflow.archive([request], on: try today(), context: context)

        #expect(request.isArchived)
        #expect(request.archivedAt == (try today()))
        #expect(request.statusKey == status)
        #expect(request.effectiveDueDate == due)
        #expect(request.eventList.count == events + 1)
        #expect(request.eventsByDate.contains { $0.title == "Archived" })
    }

    @Test("Unarchiving brings the request back as it was")
    func unarchiveRestores() throws {
        let request = submitted("Dispatch logs", on: try day(2025, 4, 7))
        let status = request.statusKey
        workflow.archive([request], on: try today(), context: context)

        workflow.unarchive([request], context: context)

        #expect(!request.isArchived)
        #expect(request.archivedAt == nil)
        #expect(request.statusKey == status)
        #expect(request.eventsByDate.contains { $0.title == "Unarchived" })
        #expect(try everyRequest().count == 1)
    }

    @Test("Archiving an archived request, or unarchiving a visible one, changes nothing")
    func archiveIsIdempotent() throws {
        let first = try day(2026, 11, 2)
        let request = submitted("Dispatch logs", on: try day(2025, 4, 7))
        workflow.archive([request], on: first, context: context)
        let events = request.eventList.count

        workflow.archive([request], on: try today(), context: context)
        #expect(request.archivedAt == first)
        #expect(request.eventList.count == events)

        let visible = submitted("Overtime", on: try day(2026, 11, 2))
        let visibleEvents = visible.eventList.count
        workflow.unarchive([visible], context: context)
        #expect(visible.eventList.count == visibleEvents)
    }

    // MARK: Lists

    @Test("Archived requests leave All Requests and their workspace and appear only in Archived")
    func listScopes() throws {
        let workspace = Workspace(name: "Harbor Dredging")
        context.insert(workspace)
        let kept = workflow.createRequest(title: "Kept", in: workspace, agency: nil, context: context)
        let archived = workflow.createRequest(title: "Archived", in: workspace, agency: nil, context: context)
        workflow.archive([archived], context: context)

        #expect(SidebarItem.allRequests.listIncludes(kept))
        #expect(!SidebarItem.allRequests.listIncludes(archived))
        #expect(SidebarItem.workspace(workspace).listIncludes(kept))
        #expect(!SidebarItem.workspace(workspace).listIncludes(archived))
        #expect(SidebarItem.archive.listIncludes(archived))
        #expect(!SidebarItem.archive.listIncludes(kept))
        #expect(try everyRequest().unarchived.map(\.title) == ["Kept"])
        #expect(try everyRequest().archived.map(\.title) == ["Archived"])
    }

    @Test("Archived round-trips through window restoration")
    func archiveRestoresNavigation() {
        let key = NavigationRestoration.key(for: .archive)
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: context) == .archive)
    }

    @Test("Opening an archived request shows it in Archived")
    func openArchivedRequest() throws {
        let workspace = Workspace(name: "Harbor Dredging")
        context.insert(workspace)
        let request = workflow.createRequest(title: "Archived", in: workspace, agency: nil, context: context)
        workflow.archive([request], context: context)
        let appState = AppState()

        appState.open(request)

        #expect(appState.sidebarSelection == .archive)
        #expect(appState.selectedRequest == request)
    }

    // MARK: Deadlines and statistics

    @Test("Archived requests drop out of Overdue, Due This Week and Up Next")
    func agendaSkipsArchived() throws {
        let now = try today()
        let late = submitted("601 days over", on: try day(2024, 6, 3))
        let dueSoon = submitted("Due this week", on: try day(2026, 11, 23))
        let kept = submitted("Weeks late", on: try day(2026, 10, 1))
        workflow.archive([late, dueSoon], on: now, context: context)

        let agenda = environment.agenda.agenda(for: try everyRequest(), asOf: now)

        #expect(agenda.overdueRequests.map(\.title) == [kept.title])
        #expect(agenda.dueThisWeek.isEmpty)
        #expect(agenda.upNext.map(\.request.title) == [kept.title])
        #expect(!environment.agenda.isDueThisWeek(dueSoon, asOf: now))
    }

    @Test("Dashboard figures count only requests that aren't archived")
    func dashboardSkipsArchived() throws {
        let now = try today()
        let township = Agency(name: "Maple Township")
        context.insert(township)
        let late = submitted("601 days over", on: try day(2024, 6, 3), agency: township)
        workflow.addFee(amount: 25, kind: .charged, note: "", to: late, context: context)
        let denied = submitted("Denied", on: try day(2026, 9, 1), agency: township)
        workflow.recordResponse(denied, outcome: .denied, summary: "", on: try day(2026, 9, 8), context: context)
        let kept = submitted("Weeks late", on: try day(2026, 10, 1))
        workflow.archive([late, denied], on: now, context: context)

        let requests = try everyRequest()
        let metrics = DashboardMetrics(
            requests: requests,
            statusCatalog: environment.statusCatalog,
            agenda: environment.agenda.agenda(for: requests, asOf: now),
            now: now
        )

        #expect(metrics.totalCount == 1)
        #expect(metrics.openCount == 1)
        #expect(metrics.overdue.map(\.title) == [kept.title])
        #expect(metrics.oldestOverdueDays == environment.agenda.agenda(for: [kept], asOf: now).oldestOverdueBusinessDays)
        #expect(metrics.deniedCount == 0)
        #expect(metrics.decidedCount == 0)
        #expect(metrics.submittedCount == 1)
        #expect(metrics.feesOutstanding == 0)
        #expect(metrics.feesBilled == 0)
        #expect(metrics.perMonth.map(\.count).reduce(0, +) == 1)
        #expect(metrics.statusBreakdown.map(\.count).reduce(0, +) == 1)
        #expect(metrics.agencyCount == 1)
        #expect(metrics.topAgencies.allSatisfy { $0.name != "Maple Township" })
    }

    @Test("Every report leaves archived requests out")
    func reportsSkipArchived() throws {
        let now = try today()
        let late = submitted("601 days over", on: try day(2026, 6, 3))
        workflow.addFee(amount: 25, kind: .paid, note: "", to: late, context: context)
        let kept = submitted("Weeks late", on: try day(2026, 10, 1))
        workflow.archive([late], on: now, context: context)
        let requests = try everyRequest()

        for kind in ReportKind.allCases {
            let report = ReportContent(kind: kind, requests: requests, summaryOrder: [], statusCatalog: environment.statusCatalog, now: now)
            let text = report.csvRows.flatMap { $0 }.joined(separator: "\n")
            #expect(!text.contains(late.title), "\(kind) still lists the archived request")
        }
        let summary = ReportContent(kind: .summary, requests: requests, summaryOrder: [], statusCatalog: environment.statusCatalog, now: now)
        #expect(summary.summaryRequests.map(\.title) == [kept.title])
        let fees = ReportContent(kind: .fees, requests: requests, summaryOrder: [], statusCatalog: environment.statusCatalog, now: now)
        #expect(fees.isEmpty)
    }

    @Test("Archived requests get no deadline or appeal reminders")
    func remindersSkipArchived() throws {
        let late = submitted("601 days over", on: try day(2024, 6, 3))
        let kept = submitted("Weeks late", on: try day(2026, 10, 1))
        workflow.archive([late], context: context)

        let reminders = workflow.deadlineReminders(context: context)

        #expect(reminders.map(\.uid) == [kept.uid])
    }

    // MARK: Search

    @Test("Search still finds an archived request and says it's archived")
    func searchFindsArchived() throws {
        let request = workflow.createRequest(title: "Dredging permits", in: nil, agency: nil, context: context)
        workflow.archive([request], context: context)

        let hits = SearchService.search(query: "dredging", kinds: [.request], filters: SearchFilters(), context: context)

        #expect(hits.count == 1)
        #expect(hits.first?.subtitle.contains("Archived") == true)
    }

    // MARK: Export and import

    @Test("CSV and JSON exports carry the archive date, and importing them keeps it")
    func exportImportRoundTrip() throws {
        let archivedOn = try day(2026, 11, 2)
        let request = workflow.createRequest(title: "Dredging permits", in: nil, agency: nil, context: context)
        workflow.archive([request], on: archivedOn, context: context)
        let visible = workflow.createRequest(title: "Overtime", in: nil, agency: nil, context: context)

        let csv = ExportService.csvData([request, visible], statusCatalog: environment.statusCatalog, excelFlavored: false)
        let json = try ExportService.jsonData([request, visible], statusCatalog: environment.statusCatalog)

        for preview in [try ImportService.preview(csvData: csv), try ImportService.preview(jsonData: json)] {
            let destination = ArchiveTests()
            let destinationContext = destination.context
            let mapping = ImportService.guessMapping(headers: preview.headers)
            #expect(mapping.columns[.archivedDate] != nil)
            _ = ImportService.apply(
                preview: preview,
                mapping: mapping,
                workspace: nil,
                statusCatalog: destination.environment.statusCatalog,
                deadlineEngine: destination.environment.deadlineEngine,
                context: destinationContext
            )
            let landed = try destinationContext.fetch(FetchDescriptor<RecordsRequest>())
            let archived = try #require(landed.first { $0.uid == request.uid })
            let kept = try #require(landed.first { $0.uid == visible.uid })
            #expect(archived.archivedAt.map(Calendar.current.startOfDay) == Calendar.current.startOfDay(for: archivedOn))
            #expect(kept.archivedAt == nil)
        }
    }

    @Test("An imported Archived column of Yes archives the row")
    func importArchivedFlag() throws {
        let csv = Data("Title,Archived\nOld request,Yes\nNew request,No\n".utf8)
        let preview = try ImportService.preview(csvData: csv)
        _ = ImportService.apply(
            preview: preview,
            mapping: ImportService.guessMapping(headers: preview.headers),
            workspace: nil,
            statusCatalog: environment.statusCatalog,
            deadlineEngine: environment.deadlineEngine,
            context: context
        )
        let landed = try everyRequest()
        #expect(landed.first { $0.title == "Old request" }?.isArchived == true)
        #expect(landed.first { $0.title == "New request" }?.isArchived == false)
    }
}
