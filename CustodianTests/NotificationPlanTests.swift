//
//  NotificationPlanTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What gets scheduled, and when, decided as plain values: nothing here
//  needs a notification center or permission from macOS.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Notification plan")
@MainActor
struct NotificationPlanTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let uid = UUID()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) throws -> Date {
        try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    /// A response due Friday, December 11, 2026, warned two business days
    /// ahead.
    private func responseReminder() throws -> DeadlineReminder {
        DeadlineReminder(
            uid: uid,
            title: "Body camera footage",
            agencyName: "Township of Edison",
            dueDate: try date(2026, 12, 11),
            kind: .response,
            dueSoonOn: try date(2026, 12, 9),
            overdueOn: try date(2026, 12, 12),
            leadDays: 2
        )
    }

    private func plan(
        _ reminders: [DeadlineReminder],
        preferences: NotificationPreferences = NotificationPreferences(),
        now: Date
    ) -> [PlannedNotification] {
        NotificationPlan.notifications(for: reminders, preferences: preferences, after: now, calendar: calendar)
    }

    @Test("A response deadline gets due soon, due today and overdue, each at 9 AM")
    func responseDeadline() throws {
        let planned = plan([try responseReminder()], now: try date(2026, 12, 1))
        let base = "custodian.request.\(uid.uuidString)."

        #expect(planned.map(\.identifier) == [base + "dueSoon", base + "dueToday", base + "overdue"])
        #expect(planned.map(\.fireDate) == [
            try date(2026, 12, 9, hour: 9), try date(2026, 12, 11, hour: 9), try date(2026, 12, 12, hour: 9),
        ])
        #expect(planned.map(\.title) == ["Response due in 2 business days", "Response due today", "Request overdue"])
        #expect(planned[0].body == "Body camera footage — Township of Edison")
        #expect(planned[2].body == "Body camera footage — Township of Edison has not responded by the deadline.")
    }

    @Test("Nothing is scheduled for a morning that has already passed")
    func pastMorningsAreSkipped() throws {
        // 9:00 on the due date itself: due soon and due today are behind.
        let planned = plan([try responseReminder()], now: try date(2026, 12, 11, hour: 9))
        #expect(planned.map(\.title) == ["Request overdue"])
    }

    @Test("Each kind can be switched off")
    func preferencesAreHonoured() throws {
        let now = try date(2026, 12, 1)
        let reminder = try responseReminder()
        #expect(plan([reminder], preferences: NotificationPreferences(dueSoon: false), now: now).count == 2)
        #expect(plan([reminder], preferences: NotificationPreferences(dueToday: false), now: now).count == 2)
        #expect(plan([reminder], preferences: NotificationPreferences(overdue: false), now: now).count == 2)
        #expect(plan(
            [reminder],
            preferences: NotificationPreferences(dueSoon: false, dueToday: false, overdue: false),
            now: now
        ).isEmpty)
    }

    @Test("An appeal's reminders never collide with the response's on the same request")
    func appealIdentifiersAreSeparate() throws {
        var appeal = try responseReminder()
        appeal.kind = .appealFiling
        appeal.agencyName = "Government Records Council"
        let planned = plan([try responseReminder(), appeal], now: try date(2026, 12, 1))

        #expect(Set(planned.map(\.identifier)).count == 6)
        let appealOnes = planned.filter { $0.identifier.contains(".appeal.") }
        #expect(appealOnes.map(\.title) == [
            "Appeal filing deadline in 2 days", "Appeal must be filed today", "Appeal filing window has closed",
        ])
        #expect(appealOnes[2].body == "Body camera footage — the deadline to file with Government Records Council has passed.")
    }

    @Test("No due-soon date, no due-soon warning")
    func noLeadDateNoWarning() throws {
        var reminder = try responseReminder()
        reminder.dueSoonOn = nil
        let planned = plan([reminder], now: try date(2026, 12, 1))
        #expect(planned.map(\.title) == ["Response due today", "Request overdue"])
    }
}
