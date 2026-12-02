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
}

/// The kinds of reminder the user has switched on.
nonisolated struct NotificationPreferences: Equatable, Sendable {
    var dueSoon = true
    var dueToday = true
    var overdue = true
}

extension NotificationPreferences {
    @MainActor
    init(settings: AppSettings) {
        self.init(
            dueSoon: settings.notifyDueSoon,
            dueToday: settings.notifyDueToday,
            overdue: settings.notifyOverdue
        )
    }
}

nonisolated enum NotificationPlan {
    /// Every identifier Custodian schedules starts with this, so a rebuild
    /// clears its own notifications and nothing else.
    static let identifierPrefix = "custodian.request."

    /// The hour reminders are delivered, on the relevant day.
    static let deliveryHour = 9

    /// The notifications `reminders` call for that are still ahead of
    /// `now`, in the order the reminders came.
    static func notifications(
        for reminders: [DeadlineReminder],
        preferences: NotificationPreferences,
        after now: Date,
        calendar: Calendar
    ) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []

        func add(_ identifier: String, title: String, body: String, on day: Date) {
            let fireDate = calendar.date(bySettingHour: deliveryHour, minute: 0, second: 0, of: day) ?? day
            guard fireDate > now else { return }
            planned.append(PlannedNotification(identifier: identifier, title: title, body: body, fireDate: fireDate))
        }

        for reminder in reminders {
            // Distinct identifier namespaces keep response and appeal
            // reminders for the same request from colliding.
            let idBase = "\(identifierPrefix)\(reminder.uid.uuidString)."
                + (reminder.kind == .response ? "" : "\(reminder.kind.rawValue).")
            let subject = "\(reminder.title) — \(reminder.agencyName)"

            if preferences.dueSoon, let leadDate = reminder.dueSoonOn {
                let days = reminder.leadDays
                add(
                    idBase + "dueSoon",
                    title: reminder.kind == .response
                        ? "Response due in \(days) business day\(days == 1 ? "" : "s")"
                        : "Appeal filing deadline in \(days) day\(days == 1 ? "" : "s")",
                    body: subject,
                    on: leadDate
                )
            }

            if preferences.dueToday {
                add(
                    idBase + "dueToday",
                    title: reminder.kind == .response ? "Response due today" : "Appeal must be filed today",
                    body: subject,
                    on: reminder.dueDate
                )
            }

            if preferences.overdue {
                add(
                    idBase + "overdue",
                    title: reminder.kind == .response ? "Request overdue" : "Appeal filing window has closed",
                    body: reminder.kind == .response
                        ? "\(subject) has not responded by the deadline."
                        : "\(reminder.title) — the deadline to file with \(reminder.agencyName) has passed.",
                    on: reminder.overdueOn
                )
            }
        }
        return planned
    }
}
