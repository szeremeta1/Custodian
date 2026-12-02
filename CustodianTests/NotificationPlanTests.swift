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

    // MARK: Follow-ups

    /// A follow-up on Monday, December 14, 2026.
    private func followUpReminder(on day: Date? = nil) throws -> DeadlineReminder {
        let day = try day ?? date(2026, 12, 14)
        return DeadlineReminder(
            uid: uid,
            title: "Body camera footage",
            agencyName: "Township of Edison",
            dueDate: day,
            kind: .followUp,
            overdueOn: day,
            leadDays: 0
        )
    }

    @Test("A follow-up date gets one reminder that morning, with Snooze actions")
    func followUpReminds() throws {
        let planned = plan([try followUpReminder()], now: try date(2026, 12, 1))

        #expect(planned.count == 1)
        let reminder = try #require(planned.first)
        #expect(reminder.identifier == "custodian.request.\(uid.uuidString).follow-up.due")
        #expect(reminder.title == "Time to follow up")
        #expect(reminder.body == "Body camera footage — Township of Edison")
        #expect(reminder.fireDate == (try date(2026, 12, 14, hour: 9)))
        #expect(reminder.category == NotificationPlan.followUpCategory)
        #expect(reminder.requestUID == uid)
    }

    @Test("A follow-up whose morning has passed is not scheduled again")
    func pastFollowUpIsSkipped() throws {
        #expect(plan([try followUpReminder()], now: try date(2026, 12, 14, hour: 9)).isEmpty)
    }

    @Test("Follow-up reminders can be switched off on their own")
    func followUpPreference() throws {
        let now = try date(2026, 12, 1)
        let planned = plan(
            [try responseReminder(), try followUpReminder()],
            preferences: NotificationPreferences(followUp: false),
            now: now
        )
        #expect(planned.map(\.title) == ["Response due in 2 business days", "Response due today", "Request overdue"])
        #expect(planned.allSatisfy { $0.category == nil })
    }

    @Test("When the follow-up falls on the morning of the overdue alert, one notification says both")
    func followUpMergesWithOverdue() throws {
        // The response's overdue alert fires Saturday, December 12.
        let sameMorning = try followUpReminder(on: try date(2026, 12, 12))
        let planned = plan([try responseReminder(), sameMorning], now: try date(2026, 12, 1))

        #expect(planned.map(\.title) == ["Response due in 2 business days", "Response due today", "Request overdue"])
        let overdue = try #require(planned.last)
        #expect(overdue.body == "Body camera footage — Township of Edison has not responded by the deadline. Time to follow up.")
        #expect(overdue.category == NotificationPlan.followUpCategory)
    }

    @Test("A follow-up on a different morning from the overdue alert reminds separately")
    func followUpOnAnotherMorning() throws {
        let planned = plan([try responseReminder(), try followUpReminder()], now: try date(2026, 12, 1))

        #expect(planned.map(\.title) == [
            "Response due in 2 business days", "Response due today", "Request overdue", "Time to follow up",
        ])
        #expect(planned[2].category == nil)
        #expect(planned[2].body == "Body camera footage — Township of Edison has not responded by the deadline.")
    }

    @Test("With overdue alerts off, the follow-up still reminds on that morning")
    func followUpWithoutOverdueAlert() throws {
        let sameMorning = try followUpReminder(on: try date(2026, 12, 12))
        let planned = plan(
            [try responseReminder(), sameMorning],
            preferences: NotificationPreferences(overdue: false),
            now: try date(2026, 12, 1)
        )
        #expect(planned.map(\.title) == ["Response due in 2 business days", "Response due today", "Time to follow up"])
    }

    @Test("Every notification names its request, so a click can open it")
    func everyNotificationNamesItsRequest() throws {
        let planned = plan([try responseReminder(), try followUpReminder()], now: try date(2026, 12, 1))
        #expect(planned.allSatisfy { $0.requestUID == uid })
    }

    @Test("Snooze actions map back to their snooze, and nothing else does")
    func snoozeActions() {
        for snooze in FollowUpSnooze.allCases {
            #expect(NotificationPlan.snooze(forActionIdentifier: NotificationPlan.actionIdentifier(for: snooze)) == snooze)
        }
        #expect(NotificationPlan.snooze(forActionIdentifier: "com.apple.UNNotificationDefaultActionIdentifier") == nil)
        #expect(NotificationPlan.snooze(forActionIdentifier: "") == nil)
        #expect(Set(NotificationPlan.notificationSnoozes).isSubset(of: FollowUpSnooze.allCases))
    }
}
