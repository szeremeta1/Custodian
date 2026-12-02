//
//  FollowUpSnoozeTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Follow-ups due are one list, read by the badge, the filter, reports,
//  the Dock badge and the menu bar. Snoozing takes a request off that
//  list until the snoozed day and changes nothing else about it.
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

private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 10) throws -> Date {
    try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
}

@Suite("Follow-ups due and snooze")
@MainActor
struct FollowUpSnoozeTests {
    /// Sunday, November 29, 2026.
    private func today() throws -> Date { try day(2026, 11, 29) }

    private func submittedRequest(_ title: String, on date: Date, in environment: AppEnvironment) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        request.lawID = NewJerseyOPRA.lawID
        environment.workflow.markSubmitted(request, on: date, method: .email, context: context)
        return request
    }

    // MARK: The list

    @Test("The agenda's follow-ups are the requests the badge, the filter and reports call due")
    func followUpsDueIsOneList() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try today()

        let weeksLate = submittedRequest("Weeks late", on: try day(2026, 10, 1), in: environment)
        let monthsLate = submittedRequest("Months late", on: try day(2026, 7, 3), in: environment)
        let notYetDue = submittedRequest("Due next week", on: try day(2026, 11, 25), in: environment)
        let archived = submittedRequest("Late but archived", on: try day(2026, 9, 1), in: environment)
        environment.workflow.archive([archived], context: context)
        let finished = submittedRequest("Answered", on: try day(2026, 1, 5), in: environment)
        environment.workflow.recordResponse(finished, outcome: .complete, summary: "", on: try day(2026, 1, 9), context: context)
        let draft = environment.workflow.createRequest(title: "Draft", in: nil, agency: nil, context: context)
        let all = [weeksLate, monthsLate, notYetDue, archived, finished, draft]

        let agenda = environment.agenda.agenda(for: all, asOf: now)
        let byFilter = all.filter { environment.agenda.isFollowUpDue($0, asOf: now) }
        let inReports = environment.reporting.facts(for: all, asOf: now).count(where: \.isFollowUpDue)

        // Longest waiting first.
        #expect(agenda.followUpsDue.map(\.request.title) == ["Months late", "Weeks late"])
        #expect(Set(byFilter.map(\.uid)) == Set(agenda.followUpsDue.map(\.id)))
        #expect(inReports == agenda.followUpsDue.count)
    }

    @Test("A follow-up's lateness is the number its badge shows")
    func latenessMatchesBadge() throws {
        let environment = makeTestEnvironment()
        let now = try today()
        let request = submittedRequest("Weeks late", on: try day(2026, 10, 1), in: environment)

        let entry = try #require(environment.agenda.agenda(for: [request], asOf: now).followUpsDue.first)
        let engine = environment.deadlineEngine
        #expect(entry.date == engine.followUpDate(for: request, statusCatalog: environment.statusCatalog))
        #expect(entry.businessDaysLate == -engine.businessDaysUntilFollowUp(entry.date, lawID: request.lawID, asOf: now))
        #expect(entry.businessDaysLate > 0)
    }

    // MARK: Snooze dates

    private var newJersey: BusinessDayCalculator {
        BusinessDayCalculator(calendar: .current, holidayProvider: NewJerseyHolidayProvider())
    }

    @Test("A week's snooze from a Wednesday comes back the next Wednesday")
    func snoozeOneWeek() throws {
        let snoozed = FollowUpPolicy.snoozedDate(.oneWeek, from: try day(2026, 12, 2, hour: 16), calculator: newJersey)
        #expect(snoozed == Calendar.current.startOfDay(for: try day(2026, 12, 9)))
    }

    @Test("A snooze that would land on a weekend comes back on Monday")
    func snoozeSkipsWeekend() throws {
        // Wednesday plus three days is Saturday.
        let snoozed = FollowUpPolicy.snoozedDate(.threeDays, from: try day(2026, 12, 2), calculator: newJersey)
        #expect(snoozed == Calendar.current.startOfDay(for: try day(2026, 12, 7)))
    }

    @Test("A snooze that would land on a holiday comes back on the next business day")
    func snoozeSkipsHoliday() throws {
        // Thursday, December 24, 2026 plus a day is Christmas (a Friday).
        let snoozed = FollowUpPolicy.snoozedDate(.oneDay, from: try day(2026, 12, 24), calculator: newJersey)
        #expect(snoozed == Calendar.current.startOfDay(for: try day(2026, 12, 28)))
    }

    @Test("Every snooze lands on a later business day", arguments: FollowUpSnooze.allCases)
    func snoozeIsAlwaysLater(snooze: FollowUpSnooze) throws {
        let calendar = Calendar.current
        for offset in 0..<14 {
            let now = try #require(calendar.date(byAdding: .day, value: offset, to: try day(2026, 12, 20)))
            let snoozed = FollowUpPolicy.snoozedDate(snooze, from: now, calculator: newJersey)
            #expect(snoozed > calendar.startOfDay(for: now))
            #expect(newJersey.isBusinessDay(snoozed))
        }
    }

    // MARK: Snoozing a request

    @Test("Snoozing takes a request off the follow-up list until the snoozed day")
    func snoozeHidesUntilDue() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try today()
        let request = submittedRequest("Weeks late", on: try day(2026, 10, 1), in: environment)
        #expect(environment.agenda.isFollowUpDue(request, asOf: now))

        environment.workflow.snoozeFollowUp(request, for: .oneWeek, asOf: now, context: context)

        // Sunday plus a week is a Sunday, so it comes back Monday, December 7.
        let back = Calendar.current.startOfDay(for: try day(2026, 12, 7))
        #expect(request.followUpOverrideAt == back)
        #expect(!environment.agenda.isFollowUpDue(request, asOf: now))
        #expect(!environment.agenda.isFollowUpDue(request, asOf: try day(2026, 12, 6)))
        #expect(environment.agenda.isFollowUpDue(request, asOf: try day(2026, 12, 7, hour: 0)))
        #expect(environment.agenda.agenda(for: [request], asOf: try day(2026, 12, 7)).followUpsDue.count == 1)
    }

    @Test("Snoozing a follow-up doesn't make an overdue request any less overdue")
    func snoozeLeavesOverdueAlone() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try today()
        let request = submittedRequest("Weeks late", on: try day(2026, 10, 1), in: environment)
        let dueBefore = request.effectiveDueDate

        environment.workflow.snoozeFollowUp(request, for: .twoWeeks, asOf: now, context: context)

        let agenda = environment.agenda.agenda(for: [request], asOf: now)
        #expect(agenda.overdue.count == 1)
        #expect(agenda.followUpsDue.isEmpty)
        #expect(request.effectiveDueDate == dueBefore)
    }

    @Test("A snooze is logged on the timeline")
    func snoozeIsLogged() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest("Weeks late", on: try day(2026, 10, 1), in: environment)

        environment.workflow.snoozeFollowUp(request, for: .oneDay, asOf: try today(), context: context)

        let event = try #require(request.eventList.first { $0.title == "Follow-Up Snoozed" })
        let back = try #require(request.followUpOverrideAt)
        #expect(event.detail == "Follow up on \(Formatters.date.string(from: back)).")
    }

    @Test("There is nothing to snooze before a follow-up is due, or once a request is closed or archived")
    func snoozeOnlyWhenDue() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try today()

        let notYetDue = submittedRequest("Due next week", on: try day(2026, 11, 25), in: environment)
        environment.workflow.snoozeFollowUp(notYetDue, for: .oneWeek, asOf: now, context: context)
        #expect(notYetDue.followUpOverrideAt == nil)

        let finished = submittedRequest("Answered", on: try day(2026, 1, 5), in: environment)
        environment.workflow.recordResponse(finished, outcome: .complete, summary: "", on: try day(2026, 1, 9), context: context)
        environment.workflow.snoozeFollowUp(finished, for: .oneWeek, asOf: now, context: context)
        #expect(finished.followUpOverrideAt == nil)

        let archived = submittedRequest("Late but archived", on: try day(2026, 9, 1), in: environment)
        environment.workflow.archive([archived], context: context)
        environment.workflow.snoozeFollowUp(archived, for: .oneWeek, asOf: now, context: context)
        #expect(archived.followUpOverrideAt == nil)
    }

    @Test("A date set by hand can be snoozed again once it arrives")
    func snoozeAfterManualDate() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest("Due next week", on: try day(2026, 11, 25), in: environment)
        environment.workflow.setFollowUpOverride(request, to: try day(2026, 12, 1), context: context)

        // Tuesday, December 1: the hand-set date has arrived.
        environment.workflow.snoozeFollowUp(request, for: .threeDays, asOf: try day(2026, 12, 1), context: context)
        #expect(request.followUpOverrideAt == Calendar.current.startOfDay(for: try day(2026, 12, 4)))
    }

    // MARK: Reminders

    @Test("Each open request's follow-up date is handed to the reminder schedule")
    func followUpDatesBecomeReminders() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let open = submittedRequest("Due next week", on: try day(2026, 11, 25), in: environment)
        let finished = submittedRequest("Answered", on: try day(2026, 1, 5), in: environment)
        environment.workflow.recordResponse(finished, outcome: .complete, summary: "", on: try day(2026, 1, 9), context: context)

        let followUps = environment.workflow.deadlineReminders(context: context).filter { $0.kind == .followUp }

        #expect(followUps.map(\.uid) == [open.uid])
        #expect(followUps.first?.dueDate == environment.deadlineEngine.followUpDate(for: open, statusCatalog: environment.statusCatalog))
    }

    @Test("A snoozed follow-up reminds again on the morning it comes back")
    func snoozedFollowUpRemindsAgain() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try today()
        let request = submittedRequest("Weeks late", on: try day(2026, 10, 1), in: environment)

        environment.workflow.snoozeFollowUp(request, for: .oneWeek, asOf: now, context: context)

        let planned = NotificationPlan.notifications(
            for: environment.workflow.deadlineReminders(context: context),
            preferences: NotificationPreferences(),
            after: now,
            calendar: .current
        )
        // Long overdue, so nothing else is still ahead: only the follow-up.
        #expect(planned.map(\.title) == ["Time to follow up"])
        #expect(planned.first?.fireDate == (try day(2026, 12, 7, hour: 9)))
        #expect(planned.first?.category == NotificationPlan.followUpCategory)
    }
}
