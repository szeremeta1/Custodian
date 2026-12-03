//
//  DeadlineAgendaTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The dashboard tiles, Up Next, Needs Attention and the request list all
//  read one DeadlineAgendaService snapshot. These tests pin a fixed "now"
//  so results never drift with the clock.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private func makeTestEnvironment() -> AppEnvironment {
    let suite = "CustodianTests-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: suite) ?? .standard
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
    try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 10)))
}

@Suite("Deadline agenda")
@MainActor
struct DeadlineAgendaTests {
    /// Sunday, November 29, 2026 — the day the bug was reported.
    private func reportDay() throws -> Date { try day(2026, 11, 29) }

    private func submittedRequest(
        _ title: String,
        on date: Date,
        lawID: String = NewJerseyOPRA.lawID,
        in environment: AppEnvironment
    ) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.lawID = lawID
        environment.workflow.markSubmitted(request, on: date, method: .email, context: context)
        return request
    }

    @Test("Overdue tile, Up Next, Needs Attention and the Overdue filter agree")
    func overdueCountsAgree() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try reportDay()

        let requests = [
            submittedRequest("OPRA, months late", on: try day(2026, 7, 3), in: environment),
            submittedRequest("OPRA, weeks late", on: try day(2026, 10, 1), in: environment),
            submittedRequest("FOIA, years late", on: try day(2024, 6, 3), lawID: FederalFOIA.lawID, in: environment),
            submittedRequest("OPRA, due next week", on: try day(2026, 11, 25), in: environment),
            submittedRequest("FOIA, not yet due", on: try day(2026, 11, 20), lawID: FederalFOIA.lawID, in: environment),
        ]
        let finished = submittedRequest("Completed long ago", on: try day(2026, 1, 5), in: environment)
        environment.workflow.recordResponse(finished, outcome: .complete, summary: "", on: try day(2026, 1, 9), context: context)
        let draft = environment.workflow.createRequest(title: "Draft", in: nil, agency: nil, context: context)
        let all = requests + [finished, draft]

        let agenda = environment.agenda.agenda(for: all, asOf: now)
        let metrics = DashboardMetrics(requests: all, statusCatalog: environment.statusCatalog, agenda: agenda, now: now)
        let upNextOverdue = agenda.upNext.filter(\.isOverdue)
        let listFilterOverdue = all.filter { environment.agenda.assessment(for: $0, asOf: now).isOverdue }

        #expect(metrics.overdue.count == 3)
        #expect(upNextOverdue.count == metrics.overdue.count)
        #expect(listFilterOverdue.count == metrics.overdue.count)
        #expect(Set(upNextOverdue.map(\.request.uid)) == Set(metrics.overdue.map(\.uid)))
        #expect(metrics.overdue.first?.title == "FOIA, years late")
    }

    @Test("Due This Week holds only running, not-yet-overdue deadlines in the next seven days")
    func dueThisWeek() throws {
        let environment = makeTestEnvironment()
        let now = try reportDay()
        let soon = submittedRequest("OPRA, due Dec 4", on: try day(2026, 11, 23), in: environment)
        let later = submittedRequest("FOIA, due late December", on: try day(2026, 11, 25), lawID: FederalFOIA.lawID, in: environment)
        let late = submittedRequest("OPRA, overdue", on: try day(2026, 10, 1), in: environment)

        let agenda = environment.agenda.agenda(for: [soon, later, late], asOf: now)
        #expect(agenda.dueThisWeekRequests.map(\.title) == ["OPRA, due Dec 4"])
        #expect(agenda.overdueRequests.map(\.title) == ["OPRA, overdue"])
        #expect(agenda.upNext.count == 3)
    }

    @Test("Oldest overdue uses the badge's business days, not calendar days")
    func oldestOverdueMatchesBadge() throws {
        let environment = makeTestEnvironment()
        let now = try reportDay()
        // A FOIA request filed Monday, June 3, 2024 is due 20 federal
        // working days later — Tuesday, July 2, 2024 (Juneteenth skipped).
        let fbi = submittedRequest("FOIA/Privacy Act request", on: try day(2024, 6, 3), lawID: FederalFOIA.lawID, in: environment)
        let due = try #require(fbi.effectiveDueDate)
        #expect(Calendar.current.startOfDay(for: due) == Calendar.current.startOfDay(for: try day(2024, 7, 2)))

        let agenda = environment.agenda.agenda(for: [fbi], asOf: now)
        let metrics = DashboardMetrics(requests: [fbi], statusCatalog: environment.statusCatalog, agenda: agenda, now: now)
        let assessment = environment.agenda.assessment(for: fbi, asOf: now)
        guard case .overdue(let badgeDays) = assessment.phase else {
            Issue.record("Expected the request to be overdue, got \(assessment.phase)")
            return
        }
        let calendarDays = try #require(Calendar.current.dateComponents(
            [.day], from: Calendar.current.startOfDay(for: due), to: Calendar.current.startOfDay(for: now)
        ).day)

        #expect(calendarDays == 880)
        #expect(metrics.oldestOverdueDays == badgeDays)
        #expect(metrics.oldestOverdueDays != calendarDays)
        #expect(assessment.countdownText == "\(badgeDays) days over")
    }

    @Test("Late-evening and early-morning times land on the same calendar day")
    func startOfDayNotTwentyFourHours() throws {
        let environment = makeTestEnvironment()
        let calendar = Calendar.current
        // Filed 11:50 PM Friday, July 10, 2026 — still July 10.
        let lateFriday = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 10, hour: 23, minute: 50)))
        let request = submittedRequest("Late filing", on: lateFriday, in: environment)
        let due = try #require(request.effectiveDueDate)
        // Seven NJ business days after Friday July 10 is Tuesday July 21.
        #expect(calendar.startOfDay(for: due) == calendar.startOfDay(for: try day(2026, 7, 21)))

        // 12:05 AM on the due date is "due today", 12:05 AM the next day is overdue.
        let earlyDueDay = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 21, hour: 0, minute: 5)))
        let earlyNextDay = try #require(calendar.date(from: DateComponents(year: 2026, month: 7, day: 22, hour: 0, minute: 5)))
        #expect(environment.agenda.assessment(for: request, asOf: earlyDueDay).phase == .dueToday)
        #expect(environment.agenda.assessment(for: request, asOf: earlyNextDay).phase == .overdue(businessDaysOverdue: 1))
    }

    @Test("A shortened Up Next reports what it left out, including overdue")
    func upNextPage() throws {
        let environment = makeTestEnvironment()
        let now = try reportDay()
        let requests = [
            submittedRequest("Late 1", on: try day(2026, 6, 1), in: environment),
            submittedRequest("Late 2", on: try day(2026, 7, 1), in: environment),
            submittedRequest("Late 3", on: try day(2026, 8, 3), in: environment),
            submittedRequest("Soon", on: try day(2026, 11, 25), in: environment),
        ]
        let agenda = environment.agenda.agenda(for: requests, asOf: now)

        let short = agenda.upNextPage(limit: 2)
        #expect(short.shown.map(\.request.title) == ["Late 1", "Late 2"])
        #expect(short.hiddenCount == 2)
        #expect(short.hiddenOverdueCount == 1)

        let full = agenda.upNextPage(limit: 20)
        #expect(full.shown.count == 4)
        #expect(full.hiddenCount == 0)
        #expect(full.hiddenOverdueCount == 0)
    }

    @Test("Follow-up lateness is counted in business days, like deadline badges")
    func followUpBusinessDays() throws {
        let environment = makeTestEnvironment()
        let now = try reportDay()  // Sunday, Nov 29, 2026
        let engine = environment.deadlineEngine
        // Due Friday Nov 20: Mon 23, Tue 24, Wed 25, (Thanksgiving and the day after) → 3 NJ business days late.
        #expect(engine.businessDaysUntilFollowUp(try day(2026, 11, 20), lawID: NewJerseyOPRA.lawID, asOf: now) == -3)
        // Monday Nov 30 is the next business day.
        #expect(engine.businessDaysUntilFollowUp(try day(2026, 11, 30), lawID: NewJerseyOPRA.lawID, asOf: now) == 1)
        // Enquiries with no US law use weekdays only.
        #expect(engine.businessDaysUntilFollowUp(try day(2026, 11, 20), lawID: "foreign-archive", asOf: now) == -5)
    }

    @Test("The Due This Week filter lists exactly the requests the tile counts")
    func dueThisWeekFilterMatchesTile() throws {
        let environment = makeTestEnvironment()
        let now = try reportDay()
        var requests: [RecordsRequest] = []
        // Due Mon Nov 30 (1 business day), Fri Dec 4 (5), Sun Dec 6 (the
        // last day of the week ahead) and Tue Dec 8 (beyond it).
        for (title, due) in [("Monday", try day(2026, 11, 30)), ("Friday", try day(2026, 12, 4)),
                             ("Sunday", try day(2026, 12, 6)), ("Next Tuesday", try day(2026, 12, 8))] {
            let request = submittedRequest(title, on: try day(2026, 11, 20), in: environment)
            request.overrideDueAt = due
            requests.append(request)
        }

        let agenda = environment.agenda.agenda(for: requests, asOf: now)
        let filtered = requests.filter { environment.agenda.isDueThisWeek($0, asOf: now) }
        #expect(Set(filtered.map(\.uid)) == Set(agenda.dueThisWeekRequests.map(\.uid)))
        #expect(filtered.map(\.title) == ["Monday", "Friday", "Sunday"])
    }
}
