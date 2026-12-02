//
//  NotificationPlan.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Which notifications a set of reminders calls for, as plain values:
//  what fires, on which morning, under which identifier and with what
//  wording. `NotificationService` only hands the result to macOS, so
//  every decision here can be tested without a notification center.
//

import Foundation

/// One notification to hand to macOS.
nonisolated struct PlannedNotification: Equatable, Sendable {
    var identifier: String
    var title: String
    var body: String
    var fireDate: Date
    /// The request it is about; clicking the notification opens it.
    var requestUID: UUID
    /// The notification category, for those that carry actions.
    var category: String?
}

/// The kinds of reminder the user has switched on.
nonisolated struct NotificationPreferences: Equatable, Sendable {
    var dueSoon = true
    var dueToday = true
    var overdue = true
    var followUp = true
}

extension NotificationPreferences {
    @MainActor
    init(settings: AppSettings) {
        self.init(
            dueSoon: settings.notifyDueSoon,
            dueToday: settings.notifyDueToday,
            overdue: settings.notifyOverdue,
            followUp: settings.notifyFollowUp
        )
    }
}

nonisolated enum NotificationPlan {
    /// Every identifier Custodian schedules starts with this, so a rebuild
    /// clears its own notifications and nothing else.
    static let identifierPrefix = "custodian.request."

    /// The hour reminders are delivered, on the relevant day.
    static let deliveryHour = 9

    /// The key a notification's request identifier travels under.
    static let requestUIDKey = "requestUID"

    /// The category of notifications that say "follow up": they carry
    /// the Snooze actions.
    static let followUpCategory = "custodian.follow-up"

    /// The snoozes offered on a notification itself (the rest are in the
    /// app, where there is room for a menu).
    static let notificationSnoozes: [FollowUpSnooze] = [.oneDay, .oneWeek]

    static func actionIdentifier(for snooze: FollowUpSnooze) -> String {
        "custodian.snooze.\(snooze.rawValue)"
    }

    /// The snooze a notification action stands for, or nil for any other
    /// action (a click on the notification itself, a dismissal).
    static func snooze(forActionIdentifier identifier: String) -> FollowUpSnooze? {
        FollowUpSnooze.allCases.first { actionIdentifier(for: $0) == identifier }
    }

    /// The notifications `reminders` call for that are still ahead of
    /// `now`, in the order the reminders came.
    static func notifications(
        for reminders: [DeadlineReminder],
        preferences: NotificationPreferences,
        after now: Date,
        calendar: Calendar
    ) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []

        // A statutory request's follow-up usually falls on the morning its
        // overdue alert fires. One notification then says both, rather
        // than two arriving together about the same request.
        func mornings(of kind: DeadlineReminder.Kind, _ day: (DeadlineReminder) -> Date) -> [UUID: Date] {
            Dictionary(
                reminders.filter { $0.kind == kind }.map { ($0.uid, calendar.startOfDay(for: day($0))) },
                uniquingKeysWith: { first, _ in first }
            )
        }
        let overdueMornings = preferences.overdue ? mornings(of: .response, \.overdueOn) : [:]
        let followUpMornings = preferences.followUp ? mornings(of: .followUp, \.dueDate) : [:]

        func add(_ reminder: DeadlineReminder, _ identifier: String, title: String, body: String, on day: Date, category: String? = nil) {
            let fireDate = calendar.date(bySettingHour: deliveryHour, minute: 0, second: 0, of: day) ?? day
            guard fireDate > now else { return }
            planned.append(PlannedNotification(
                identifier: identifier, title: title, body: body, fireDate: fireDate,
                requestUID: reminder.uid, category: category
            ))
        }

        for reminder in reminders {
            // Distinct identifier namespaces keep response, appeal and
            // follow-up reminders for the same request from colliding.
            let idBase = "\(identifierPrefix)\(reminder.uid.uuidString)."
                + (reminder.kind == .response ? "" : "\(reminder.kind.rawValue).")
            let subject = "\(reminder.title) — \(reminder.agencyName)"

            if reminder.kind == .followUp {
                let morning = calendar.startOfDay(for: reminder.dueDate)
                if preferences.followUp, overdueMornings[reminder.uid] != morning {
                    add(reminder, idBase + "due", title: "Time to follow up", body: subject, on: reminder.dueDate, category: followUpCategory)
                }
                continue
            }

            if preferences.dueSoon, let leadDate = reminder.dueSoonOn {
                let days = reminder.leadDays
                add(
                    reminder, idBase + "dueSoon",
                    title: reminder.kind == .response
                        ? "Response due in \(days) business day\(days == 1 ? "" : "s")"
                        : "Appeal filing deadline in \(days) day\(days == 1 ? "" : "s")",
                    body: subject,
                    on: leadDate
                )
            }

            if preferences.dueToday {
                add(
                    reminder, idBase + "dueToday",
                    title: reminder.kind == .response ? "Response due today" : "Appeal must be filed today",
                    body: subject,
                    on: reminder.dueDate
                )
            }

            if preferences.overdue {
                let isFollowUpMorning = reminder.kind == .response
                    && followUpMornings[reminder.uid] == calendar.startOfDay(for: reminder.overdueOn)
                add(
                    reminder, idBase + "overdue",
                    title: reminder.kind == .response ? "Request overdue" : "Appeal filing window has closed",
                    body: reminder.kind == .response
                        ? "\(subject) has not responded by the deadline." + (isFollowUpMorning ? " Time to follow up." : "")
                        : "\(reminder.title) — the deadline to file with \(reminder.agencyName) has passed.",
                    on: reminder.overdueOn,
                    category: isFollowUpMorning ? followUpCategory : nil
                )
            }
        }
        return planned
    }
}
