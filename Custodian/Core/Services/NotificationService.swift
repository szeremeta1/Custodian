//
//  NotificationService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Local notification scheduling for deadlines. Schedules are rebuilt from
//  scratch whenever requests or settings change — deterministic identifiers
//  make the rebuild cheap and idempotent.
//

import Foundation
import OSLog
import UserNotifications

/// Value snapshot of everything a deadline notification needs. Built on
/// the main actor *before* any suspension so live SwiftData models never
/// cross an await (they could be deleted while a reschedule is in flight).
nonisolated struct DeadlineReminder: Sendable {
    enum Kind: String, Sendable {
        /// The agency's statutory response deadline.
        case response
        /// The requester's own deadline to file an appeal.
        case appealFiling = "appeal"
    }

    var uid: UUID
    var title: String
    /// The counterparty: the agency for responses, the venue for appeals.
    var agencyName: String
    var dueDate: Date
    var kind: Kind = .response
    /// When to warn that the deadline is near (nil: no warning). Worked
    /// out by the deadline engine, so the alert agrees with the badge.
    var dueSoonOn: Date?
    /// The first day the deadline has passed.
    var overdueOn: Date
    /// The lead time the warning was computed for, for its wording.
    var leadDays: Int
}

@MainActor
@Observable
final class NotificationService {
    private let center = UNUserNotificationCenter.current()
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Notifications")
    private static let identifierPrefix = "custodian.request."

    private(set) var isAuthorized = false
    /// macOS hasn't asked the user yet, so asking shows its prompt. Once
    /// they've answered, only System Settings changes the answer.
    private(set) var canPromptForAuthorization = true

    func refreshAuthorizationStatus() async {
        let settings = await center.notificationSettings()
        isAuthorized = settings.authorizationStatus == .authorized
        canPromptForAuthorization = settings.authorizationStatus == .notDetermined
    }

    /// Prompts on first use; quietly no-ops if already decided.
    func requestAuthorizationIfNeeded() async {
        do {
            isAuthorized = try await center.requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            logger.error("Notification authorization failed: \(error)")
            isAuthorized = false
        }
        canPromptForAuthorization = false
    }

    /// One-off, immediate alert — used by the correspondence tripwire when
    /// a "still interested" or closure letter is filed.
    func notifyNow(identifier: String, title: String, body: String, settings: AppSettings) async {
        guard settings.notificationsEnabled else { return }
        await requestAuthorizationIfNeeded()
        guard isAuthorized else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: Self.identifierPrefix + identifier,
            content: content,
            trigger: nil
        )
        try? await center.add(request)
    }

    /// Rebuilds all deadline notifications from value snapshots (see
    /// `DeadlineReminder` — no live models past this point).
    func refreshSchedules(reminders: [DeadlineReminder], settings: AppSettings) async {
        // Clear our own pending notifications first (never touch other apps' —
        // identifiers are namespaced).
        let pending = await center.pendingNotificationRequests()
        // A newer rebuild superseded this one while we awaited — bail before
        // mutating, or this stale snapshot would clobber the newer schedule.
        guard !Task.isCancelled else { return }
        let ours = pending.map(\.identifier).filter { $0.hasPrefix(Self.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)

        guard settings.notificationsEnabled else { return }
        await requestAuthorizationIfNeeded()
        guard isAuthorized, !Task.isCancelled else { return }

        let calendar = Calendar.current
        let now = Date.now

        for reminder in reminders {
            let due = reminder.dueDate
            // Distinct identifier namespaces keep response and appeal
            // reminders for the same request from colliding.
            let idBase = "\(Self.identifierPrefix)\(reminder.uid.uuidString)."
                + (reminder.kind == .response ? "" : "\(reminder.kind.rawValue).")

            if settings.notifyDueSoon, let leadDate = reminder.dueSoonOn {
                let days = reminder.leadDays
                schedule(
                    identifier: idBase + "dueSoon",
                    title: reminder.kind == .response
                        ? "Response due in \(days) business day\(days == 1 ? "" : "s")"
                        : "Appeal filing deadline in \(days) day\(days == 1 ? "" : "s")",
                    body: "\(reminder.title) — \(reminder.agencyName)",
                    fireDate: at9AM(on: leadDate, calendar: calendar),
                    after: now
                )
            }

            if settings.notifyDueToday {
                schedule(
                    identifier: idBase + "dueToday",
                    title: reminder.kind == .response
                        ? "Response due today"
                        : "Appeal must be filed today",
                    body: "\(reminder.title) — \(reminder.agencyName)",
                    fireDate: at9AM(on: due, calendar: calendar),
                    after: now
                )
            }

            if settings.notifyOverdue {
                schedule(
                    identifier: idBase + "overdue",
                    title: reminder.kind == .response
                        ? "Request overdue"
                        : "Appeal filing window has closed",
                    body: reminder.kind == .response
                        ? "\(reminder.title) — \(reminder.agencyName) has not responded by the deadline."
                        : "\(reminder.title) — the deadline to file with \(reminder.agencyName) has passed.",
                    fireDate: at9AM(on: reminder.overdueOn, calendar: calendar),
                    after: now
                )
            }
        }
    }

    private func at9AM(on date: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: 9, minute: 0, second: 0, of: date) ?? date
    }

    private func schedule(identifier: String, title: String, body: String, fireDate: Date, after now: Date) {
        guard fireDate > now else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        center.add(request)
    }
}
