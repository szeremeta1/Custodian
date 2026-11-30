//
//  ReportEngineTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The reports and statistics: every figure agrees with the Dashboard and
//  the deadline agenda, deadlines kept are measured against the due date
//  in force, grouping and filtering cover exactly the right requests,
//  chronologies and the fee ledger add up, and saved reports survive a
//  backup. All records are invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

/// Six requests with known histories, on Monday, November 16, 2026.
@MainActor
final class ReportFixture {
    let environment: AppEnvironment
    let context: ModelContext
    let workflow: RequestWorkflowService
    let now: Date
    let workspace: Workspace
    let borough: Agency
    let sheriff: Agency

    /// Filed Thu Oct 1, records provided Mon Oct 5: on time.
    let onTime: RecordsRequest
    /// Filed Sep 1, records provided Oct 15: answered late.
    let late: RecordsRequest
    /// Filed Oct 1, never answered: overdue.
    let overdue: RecordsRequest
    /// Filed Nov 2, denied Nov 5: on time, decided, with fees.
    let denied: RecordsRequest
    /// Never filed.
    let draft: RecordsRequest
    /// Filed long ago, overdue, archived.
    let archived: RecordsRequest

    static func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
    }

    init() {
        let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)") ?? .standard
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: store
        )
        context = environment.modelContainer.mainContext
        workflow = environment.workflow
        now = Self.day(2026, 11, 16)

        workspace = Workspace(name: "Sample Investigation")
        context.insert(workspace)
        borough = Agency(name: "Borough of Sampleton", municipality: "Sampleton", county: "Example")
        sheriff = Agency(name: "Example County Sheriff's Office", county: "Example")
        context.insert(borough)
        context.insert(sheriff)

        onTime = workflow.createRequest(title: "Council minutes", in: workspace, agency: borough, context: context)
        workflow.markSubmitted(onTime, on: Self.day(2026, 10, 1), method: .email, context: context)
        workflow.recordResponse(onTime, outcome: .complete, summary: "", on: Self.day(2026, 10, 5), context: context)

        late = workflow.createRequest(title: "Payroll records", in: workspace, agency: borough, context: context)
        workflow.markSubmitted(late, on: Self.day(2026, 9, 1), method: .portal, context: context)
        workflow.recordResponse(late, outcome: .complete, summary: "", on: Self.day(2026, 10, 15), context: context)

        overdue = workflow.createRequest(title: "Use of force reports", in: nil, agency: sheriff, context: context)
        workflow.markSubmitted(overdue, on: Self.day(2026, 10, 1), method: .email, context: context)

        denied = workflow.createRequest(title: "Body camera footage", in: nil, agency: sheriff, context: context)
        workflow.markSubmitted(denied, on: Self.day(2026, 11, 2), method: .email, context: context)
        workflow.recordResponse(denied, outcome: .denied, summary: "", on: Self.day(2026, 11, 5), context: context)

        draft = workflow.createRequest(title: "Snow removal contracts", in: nil, agency: nil, context: context)

        archived = workflow.createRequest(title: "Old archived request", in: nil, agency: sheriff, context: context)
        workflow.markSubmitted(archived, on: Self.day(2024, 6, 3), method: .email, context: context)
        workflow.archive([archived], on: now, context: context)
        try? context.save()
    }

    var requests: [RecordsRequest] {
        (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
    }

    var facts: [ReportFact] {
        environment.reporting.facts(for: requests, asOf: now)
    }

    func fact(_ request: RecordsRequest) -> ReportFact? {
        facts.first { $0.id == request.uid }
    }

    func run(_ definition: ReportDefinition) -> ReportResult {
        environment.reporting.run(definition, requests: requests, asOf: now)
    }
}

@Suite("Reports: figures and engine")
@MainActor
struct ReportEngineTests {
    // MARK: One source of truth

    @Test("Overdue figures are the agenda's: same requests, same business days")
    func overdueMatchesAgenda() throws {
        let fixture = ReportFixture()
        let agenda = fixture.environment.agenda.agenda(for: fixture.requests, asOf: fixture.now)
        let overdueFacts = fixture.facts.filter(\.isOverdue)
        #expect(Set(overdueFacts.map(\.id)).subtracting([fixture.archived.uid]) == Set(agenda.overdueRequests.map(\.uid)))
        for entry in agenda.overdue {
            #expect(fixture.fact(entry.request)?.overdueBusinessDays == entry.businessDaysOverdue)
        }
        // An archived request has no running deadline anywhere.
        #expect(fixture.fact(fixture.archived)?.isOverdue == false)

        let statistics = fixture.environment.reporting.statistics(for: fixture.requests, filter: ReportFilter(), asOf: fixture.now)
        #expect(statistics.overdueCount == agenda.overdue.count)
        #expect(statistics.oldestOverdueDays == agenda.oldestOverdueBusinessDays)
        #expect(statistics.dueThisWeekCount == agenda.dueThisWeek.count)
    }

    @Test("Response times, denial rate and fees equal the Dashboard's")
    func dashboardAgreement() throws {
        let fixture = ReportFixture()
        fixture.workflow.addFee(amount: 50, kind: .charged, note: "", to: fixture.denied, context: fixture.context)
        fixture.workflow.addFee(amount: 30, kind: .paid, note: "", to: fixture.denied, context: fixture.context)
        let requests = fixture.requests
        let agenda = fixture.environment.agenda.agenda(for: requests, asOf: fixture.now)
        let metrics = DashboardMetrics(requests: requests, statusCatalog: fixture.environment.statusCatalog, agenda: agenda, now: fixture.now)
        let facts = ReportEngine.filter(fixture.facts, with: ReportFilter(), asOf: fixture.now, calendar: .current)

        #expect(ReportEngine.measure(.medianDaysToComplete, over: facts).number == metrics.medianResponseDays)
        #expect(ReportEngine.measure(.averageDaysToComplete, over: facts).number == metrics.averageResponseDays)
        #expect(ReportEngine.measure(.denialRate, over: facts).number == metrics.denialRate)
        #expect(ReportEngine.measure(.appealRate, over: facts).number == metrics.appealRate)
        #expect(ReportEngine.measure(.feesPaid, over: facts) == .money(metrics.feesPaid))
        #expect(ReportEngine.measure(.feesOutstanding, over: facts) == .money(metrics.feesOutstanding))
        #expect(ReportEngine.measure(.feesBilled, over: facts) == .money(metrics.feesBilled))
        #expect(ReportEngine.measure(.open, over: facts) == .count(metrics.openCount))
        #expect(ReportEngine.measure(.requests, over: facts) == .count(metrics.totalCount))
    }

    // MARK: Deadlines kept

    @Test("Deadlines kept are measured against the due date in force")
    func compliance() throws {
        let fixture = ReportFixture()
        #expect(fixture.fact(fixture.onTime)?.compliance == .onTime)
        #expect(fixture.fact(fixture.denied)?.compliance == .onTime)
        if case .late(let days) = fixture.fact(fixture.late)?.compliance {
            #expect(days > 0)
        } else {
            Issue.record("A response after the due date is late")
        }
        if case .overdue(let days) = fixture.fact(fixture.overdue)?.compliance {
            #expect(days == fixture.fact(fixture.overdue)?.overdueBusinessDays)
        } else {
            Issue.record("An unanswered request past its due date is overdue")
        }
        #expect(fixture.fact(fixture.draft)?.compliance == .notMeasured)

        let facts = ReportEngine.filter(fixture.facts, with: ReportFilter(), asOf: fixture.now, calendar: .current)
        #expect(ReportEngine.measure(.onTimeRate, over: facts) == .percent(0.5))
        #expect(ReportEngine.measure(.missedDeadlines, over: facts) == .count(2))

        // An extension moves the deadline the answer is measured against.
        fixture.workflow.grantExtension(fixture.late, until: ReportFixture.day(2026, 10, 30), context: fixture.context)
        fixture.workflow.recordResponse(fixture.late, outcome: .complete, summary: "", on: ReportFixture.day(2026, 10, 15), context: fixture.context)
        #expect(fixture.fact(fixture.late)?.compliance == .onTime)
    }

    @Test("Days to first response count calendar days and the law's business days")
    func responseTimes() throws {
        let fixture = ReportFixture()
        let fact = try #require(fixture.fact(fixture.onTime))
        #expect(fact.daysToFirstResponse == 4)
        // Thu Oct 1 to Mon Oct 5: Friday and Monday.
        #expect(fact.businessDaysToFirstResponse == 2)
        #expect(fact.daysToComplete == 4)
        #expect(fixture.fact(fixture.overdue)?.daysToFirstResponse == nil)
        #expect(fixture.fact(fixture.overdue)?.daysOpen == 46)
    }

    // MARK: Grouping

    @Test("Grouped reports group by identity, sort by the figures and total every request")
    func groupedByAgency() throws {
        let fixture = ReportFixture()
        let definition = ReportDefinition(
            id: "test", name: "By Agency", layout: .grouped, groupBy: .agency,
            measures: [.requests, .overdue, .onTimeRate], chart: .bars
        )
        let result = fixture.run(definition)
        #expect(result.rows.map { $0.values[0].displayText } == ["Borough of Sampleton", "Example County Sheriff's Office", "Unassigned"])
        #expect(result.rows.map { $0.values[1] } == [.count(2), .count(2), .count(1)])
        #expect(result.totals?.values[1] == .count(5))
        #expect(result.rows[1].values[2] == .count(1))
        #expect(result.chart.map(\.value) == [2, 2, 1])
        #expect(result.footnotes.contains("Archived requests are left out."))

        var sorted = definition
        sorted.sortColumn = ReportMeasure.onTimeRate.rawValue
        sorted.sortAscending = true
        // Sheriff 1 of 2 on time, Borough 1 of 2, Unassigned has none:
        // blanks last either way.
        #expect(fixture.run(sorted).rows.last?.values[0].displayText == "Unassigned")
    }

    @Test("Months are counted by the filed date and zero-filled")
    func monthsFiled() throws {
        let fixture = ReportFixture()
        let result = fixture.run(ReportDefinition(id: "test", name: "Monthly", layout: .grouped, groupBy: .monthFiled, measures: [.requests]))
        let labels = result.rows.map { $0.values[0].displayText }
        #expect(labels == [ReportFormat.month(ReportFixture.day(2026, 9, 1)), ReportFormat.month(ReportFixture.day(2026, 10, 1)),
                           ReportFormat.month(ReportFixture.day(2026, 11, 1)), "Not Filed"])
        #expect(result.rows.map { $0.values[1] } == [.count(1), .count(2), .count(1), .count(1)])
    }

    @Test("Multi-valued groupings say a request can count twice")
    func tags() throws {
        let fixture = ReportFixture()
        let police = Tag(name: "Police")
        let video = Tag(name: "Video")
        fixture.context.insert(police)
        fixture.context.insert(video)
        fixture.denied.addTag(police)
        fixture.denied.addTag(video)
        let result = fixture.run(ReportDefinition(id: "test", name: "Tags", layout: .grouped, groupBy: .tag, measures: [.requests]))
        #expect(result.rows.count == 3)
        #expect(result.totals?.values[1] == .count(5))
        #expect(result.footnotes.contains { $0.contains("more than one tag") })
    }

    // MARK: Filtering

    @Test("Filters cover exactly the right requests")
    func filters() throws {
        let fixture = ReportFixture()
        func titles(_ change: (inout ReportFilter) -> Void) -> Set<String> {
            var filter = ReportFilter()
            change(&filter)
            return Set(ReportEngine.filter(fixture.facts, with: filter, asOf: fixture.now, calendar: .current).map(\.title))
        }
        #expect(titles { $0.workspaceIDs = [fixture.workspace.assistantID] } == ["Council minutes", "Payroll records"])
        #expect(titles { $0.workspaceIDs = [ReportFilter.noWorkspace] } == ["Use of force reports", "Body camera footage", "Snow removal contracts"])
        #expect(titles { $0.state = .drafts } == ["Snow removal contracts"])
        #expect(titles { $0.state = .open } == ["Use of force reports"])
        #expect(titles { $0.onlyOverdue = true } == ["Use of force reports"])
        #expect(titles { $0.onlyMissedDeadlines = true } == ["Payroll records", "Use of force reports"])
        #expect(titles { $0.dateRange = .last30Days } == ["Body camera footage"])
        #expect(titles { $0.text = "sheriff camera" } == ["Body camera footage"])
        #expect(titles { $0.outcomes = [.denied] } == ["Body camera footage"])
        #expect(titles { $0.includeArchived = true }.contains("Old archived request"))
        #expect(!titles { _ in }.contains("Old archived request"))
    }

    @Test("Date ranges run by calendar day, both ends included")
    func dateRanges() throws {
        let calendar = Calendar.current
        let now = ReportFixture.day(2026, 11, 16)
        let thirty = try #require(ReportDateRange.last30Days.interval(asOf: now, calendar: calendar))
        #expect(thirty.start == calendar.startOfDay(for: ReportFixture.day(2026, 10, 18)))
        #expect(thirty.endExclusive == calendar.startOfDay(for: ReportFixture.day(2026, 11, 17)))
        let lastYear = try #require(ReportDateRange.lastYear.interval(asOf: now, calendar: calendar))
        #expect(lastYear.start == calendar.startOfDay(for: ReportFixture.day(2025, 1, 1)))
        let custom = try #require(ReportDateRange.custom(start: ReportFixture.day(2026, 3, 9), end: ReportFixture.day(2026, 3, 1)).interval(asOf: now, calendar: calendar))
        #expect(custom.start == calendar.startOfDay(for: ReportFixture.day(2026, 3, 1)))
        #expect(custom.endExclusive == calendar.startOfDay(for: ReportFixture.day(2026, 3, 10)))
        #expect(ReportDateRange.allTime.interval(asOf: now, calendar: calendar) == nil)
    }

    // MARK: Lists and chronologies

    @Test("Request lists keep blanks last and ties in a fixed order")
    func requestListSorting() throws {
        let fixture = ReportFixture()
        var definition = ReportDefinition(id: "test", name: "List", layout: .requests, fields: [.title, .due, .feesPaid])
        definition.sortColumn = ReportField.due.rawValue
        definition.sortAscending = true
        let ascending = fixture.run(definition).rows.map { $0.values[0].displayText }
        #expect(ascending.last == "Snow removal contracts")
        definition.sortAscending = false
        #expect(fixture.run(definition).rows.map { $0.values[0].displayText }.last == "Snow removal contracts")

        let sameDay = ReportFixture.day(2026, 7, 3)
        for title in ["Charlie", "Alpha", "Bravo", "Alpha"] {
            let request = fixture.workflow.createRequest(title: title, in: nil, agency: nil, context: fixture.context)
            fixture.workflow.markSubmitted(request, on: sameDay, method: .email, context: fixture.context)
        }
        let byFiled = ReportDefinition(id: "test", name: "List", layout: .requests, fields: [.title, .submitted],
                                       filter: { var filter = ReportFilter(); filter.text = "a"; return filter }())
        let first = fixture.run(byFiled).rows.map(\.id)
        let second = fixture.environment.reporting.run(byFiled, requests: fixture.requests.reversed(), asOf: fixture.now).rows.map(\.id)
        #expect(first == second)
        #expect(fixture.run(byFiled).totals == nil)
    }

    @Test("The fee ledger signs refunds, sets estimates apart and totals like the Dashboard")
    func feeLedger() throws {
        let fixture = ReportFixture()
        let sameDay = ReportFixture.day(2026, 11, 6)
        for (amount, kind) in [(Decimal(50), FeeKind.charged), (50, .paid), (10, .refunded), (99, .estimated)] {
            fixture.workflow.addFee(amount: amount, kind: kind, note: "", on: sameDay, to: fixture.denied, context: fixture.context)
        }
        let ledger = try #require(ReportLibrary.report(id: "builtin.fee-ledger"))
        let result = fixture.run(ledger)
        #expect(result.rows.count == 4)
        let amountColumn = try #require(result.columns.firstIndex { $0.id == ReportEventField.amount.rawValue })
        #expect(result.rows.contains { $0.values[amountColumn] == .money(-10) })
        #expect(result.rows.contains { $0.values[amountColumn].displayText.hasPrefix("(") })
        let settlement = fixture.denied.feeSettlement
        #expect(result.footnotes.contains("Paid (net of refunds): \(ReportFormat.money(settlement.paid))"))
        #expect(result.footnotes.contains("Estimates, shown in parentheses, aren't counted."))
        #expect(settlement.paid == 40)
        // Same-day entries stay in the order they were recorded.
        let again = fixture.environment.reporting.run(ledger, requests: fixture.requests.reversed(), asOf: fixture.now)
        #expect(again.rows.map(\.id) == result.rows.map(\.id))
    }

    @Test("A chronology lists dated events oldest first, without bookkeeping entries")
    func chronology() throws {
        let fixture = ReportFixture()
        let chronology = try #require(ReportLibrary.report(id: "builtin.chronology"))
        var scoped = chronology
        scoped.filter.text = "Council"
        let result = fixture.run(scoped)
        let dateColumn = try #require(result.columns.firstIndex { $0.id == ReportEventField.date.rawValue })
        let dates = result.rows.compactMap { row -> Date? in
            if case .date(let date) = row.values[dateColumn] { return date }
            return nil
        }
        #expect(dates == dates.sorted())
        #expect(result.rows.count >= 2)
        let eventColumn = try #require(result.columns.firstIndex { $0.id == ReportEventField.event.rawValue })
        #expect(!result.rows.contains { $0.values[eventColumn].displayText == TimelineEventKind.created.displayName })
    }

    // MARK: Library

    @Test("Every library report has a unique id and runs cleanly")
    func library() throws {
        let fixture = ReportFixture()
        let ids = ReportLibrary.all.map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(ids.allSatisfy { $0.hasPrefix(ReportDefinition.builtInPrefix) })
        #expect(ReportLibrary.all.count >= 40)
        for definition in ReportLibrary.all {
            let result = fixture.run(definition)
            #expect(!result.columns.isEmpty, "\(definition.name) has no columns")
            if let sort = definition.sortColumn {
                #expect(result.columns.contains { $0.id == sort }, "\(definition.name) sorts by a column it doesn't show")
            }
            for row in result.rows {
                #expect(row.values.count == result.columns.count, "\(definition.name) has a ragged row")
                #expect(!row.requestIDs.contains(fixture.archived.uid), "\(definition.name) lists an archived request")
            }
            #expect(result.csvRows().first == result.columns.map(\.title))
        }
        #expect(Set(ReportLibrary.all.map(\.category)) == Set(ReportLibrary.categories))
    }

    // MARK: Saved reports

    @Test("Saved reports keep their settings, never overwrite the library, and ride in backups")
    func savedReports() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting
        let library = try #require(ReportLibrary.report(id: "builtin.agency-scorecard"))
        var mine = library
        mine.name = "Sheriff scorecard"
        mine.filter.agencyKeys = [fixture.sheriff.assistantID]
        mine.filter.dateRange = .custom(start: ReportFixture.day(2026, 1, 1), end: ReportFixture.day(2026, 6, 30))
        let saved = reporting.save(mine)
        #expect(saved.id != library.id)
        #expect(!saved.isBuiltIn)
        #expect(saved.category == .custom)
        #expect(reporting.savedReports == [saved])
        #expect(ReportLibrary.report(id: library.id)?.name == "Agency Scorecard")

        var renamed = saved
        renamed.name = "Sheriff, 2026"
        reporting.save(renamed)
        #expect(reporting.savedReports.map(\.name) == ["Sheriff, 2026"])
        #expect(reporting.definition(id: saved.id)?.filter == mine.filter)

        let snapshot = SettingsSnapshot.capture(from: fixture.environment.settings)
        let restored = AppSettings(store: UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)") ?? .standard)
        snapshot.apply(to: restored)
        #expect(ReportingService.decodeSaved(restored.savedReportsJSON) == reporting.savedReports)

        // A backup made before reports could be saved leaves them alone.
        let old = try JSONDecoder().decode(SettingsSnapshot.self, from: Data("{\"requesterName\":\"A\"}".utf8))
        old.apply(to: fixture.environment.settings)
        #expect(reporting.savedReports.count == 1)

        #expect(reporting.deleteSavedReport(id: saved.id))
        #expect(reporting.savedReports.isEmpty)
        #expect(fixture.environment.settings.savedReportsJSON.isEmpty)
    }

    @Test("A saved report from a newer version still opens")
    func tolerantDecoding() throws {
        let json = """
        [{"id":"x","name":"Future","layout":"grouped","groupBy":"galaxy","measures":["requests","warp-speed"],
          "fields":["title","hologram"],"chart":"radar","filter":{"state":"open","futureFlag":true}}]
        """
        let reports = ReportingService.decodeSaved(json)
        let report = try #require(reports.first)
        #expect(report.measures == [.requests])
        #expect(report.fields == [.title])
        #expect(report.groupBy == nil)
        #expect(report.chart == ReportChartStyle.none)
        #expect(report.filter.state == .open)
    }

    // MARK: Statistics

    @Test("Statistics count months by filed and resolved dates and the backlog at each month's end")
    func statistics() throws {
        let fixture = ReportFixture()
        let statistics = fixture.environment.reporting.statistics(for: fixture.requests, filter: ReportFilter(), asOf: fixture.now)
        #expect(statistics.requestCount == 5)
        #expect(statistics.filedCount == 4)
        let october = try #require(statistics.months.first { Calendar.current.isDate($0.month, equalTo: ReportFixture.day(2026, 10, 1), toGranularity: .month) })
        #expect(october.filed == 2)
        #expect(october.resolved == 2)
        // End of October: Use of force reports still waiting.
        #expect(october.openAtEnd == 1)
        let november = try #require(statistics.months.last)
        #expect(november.filed == 1)
        #expect(november.openAtEnd == 1)
        #expect(statistics.months.count == 12)
        #expect(statistics.onTimeRate == 0.5)
        #expect(statistics.agencies.first?.requests == 2)
        #expect(statistics.outcomes.map(\.count).reduce(0, +) == 5)
    }
}
