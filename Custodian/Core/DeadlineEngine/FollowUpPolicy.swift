//
//  FollowUpPolicy.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  When to chase an agency. Statutory requests are chased the business day
//  after they fall due (or after a later date the agency itself gave);
//  enquiries with no statutory clock are chased twenty weekdays after the
//  last contact. A chase we sent after the due date is given a working
//  week to be answered. A manual follow-up date wins until a later chase
//  acts on it, and resolved
//  requests owe nothing. Snoozing a follow-up sets that manual date a
//  few days out. Pure date arithmetic — the deadline engine wraps it for
//  models.
//

import Foundation

/// A calendar with weekends but no holidays — for enquiries that no US
/// statute governs (foreign archives, broadcasters, other states' laws).
nonisolated struct WeekendsOnlyHolidayProvider: HolidayProvider {
    var regionName: String { "Weekdays only" }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] { [] }
}

/// How long to put a follow-up off.
nonisolated enum FollowUpSnooze: String, CaseIterable, Identifiable, Sendable {
    case oneDay = "one-day"
    case threeDays = "three-days"
    case oneWeek = "one-week"
    case twoWeeks = "two-weeks"

    var id: String { rawValue }

    var calendarDays: Int {
        switch self {
        case .oneDay: 1
        case .threeDays: 3
        case .oneWeek: 7
        case .twoWeeks: 14
        }
    }

    var displayName: String {
        switch self {
        case .oneDay: "1 Day"
        case .threeDays: "3 Days"
        case .oneWeek: "1 Week"
        case .twoWeeks: "2 Weeks"
        }
    }
}

nonisolated enum FollowUpPolicy {
    /// Weekdays to wait on an enquiry that has no statutory clock.
    static let enquiryWindowBusinessDays = 20

    /// Business days to wait for an answer to a chase we sent after the
    /// due date, before chasing again: one working week.
    static let chaseWindowBusinessDays = 5

    /// `lastChaseAt` is the latest follow-up we sent (an email, a logged
    /// contact or follow-up, an appeal or mediation). A chase after the
    /// due date gives the agency `chaseWindowBusinessDays` to answer it.
    /// A manual date on or before that chase has been acted on, so it
    /// gives way to the chase's own date.
    static func followUpDate(
        isOpen: Bool,
        submittedAt: Date?,
        effectiveDueDate: Date?,
        agencyStatedDueAt: Date?,
        lastReplyAt: Date?,
        override: Date?,
        lastChaseAt: Date? = nil,
        calculator: BusinessDayCalculator
    ) -> Date? {
        guard isOpen else { return nil }
        let calendar = calculator.calendar
        if let override {
            let day = calendar.startOfDay(for: override)
            guard let lastChaseAt, day <= calendar.startOfDay(for: lastChaseAt) else { return day }
        }

        let deadlines = [effectiveDueDate, agencyStatedDueAt].compactMap { $0 }
        if let latest = deadlines.max() {
            var date = calculator.addingBusinessDays(1, to: latest)
            // The agency answered after the clock ran out (a status update,
            // an estimate): give that answer the enquiry window before
            // chasing again.
            if let lastReplyAt, calendar.startOfDay(for: lastReplyAt) >= calendar.startOfDay(for: latest) {
                date = max(date, calculator.addingBusinessDays(enquiryWindowBusinessDays, to: lastReplyAt))
            }
            // We chased after the due date: wait a working week for the answer.
            if let lastChaseAt, calendar.startOfDay(for: lastChaseAt) > calendar.startOfDay(for: latest) {
                date = max(date, calculator.addingBusinessDays(chaseWindowBusinessDays, to: lastChaseAt))
            }
            return date
        }

        let contacts = [submittedAt, lastReplyAt, lastChaseAt].compactMap { $0 }
        guard let lastContact = contacts.max() else { return nil }
        return calculator.addingBusinessDays(enquiryWindowBusinessDays, to: lastContact)
    }

    /// The day a snoozed follow-up comes back: that many calendar days
    /// from today, moved on to the next business day when it would land
    /// on a weekend or holiday (nobody is there to chase).
    static func snoozedDate(_ snooze: FollowUpSnooze, from now: Date, calculator: BusinessDayCalculator) -> Date {
        let today = calculator.calendar.startOfDay(for: now)
        let target = calculator.calendar.date(byAdding: .day, value: snooze.calendarDays, to: today) ?? today
        return calculator.nextBusinessDay(onOrAfter: target)
    }
}

extension DeadlineEngine {
    /// Business days from today to a request's follow-up date, on the
    /// request's own holiday calendar — negative once the date has passed.
    /// The same unit the deadline badges count in.
    func businessDaysUntilFollowUp(_ date: Date, lawID: String, asOf now: Date = .now) -> Int {
        calculator(lawID: lawID).businessDays(from: now, to: date)
    }

    /// Whether a request's follow-up date has arrived (today or earlier,
    /// by calendar day). The one rule behind the request list's Follow-Up
    /// Due filter and every Follow up badge.
    func isFollowUpDue(for request: RecordsRequest, statusCatalog: StatusCatalog, asOf now: Date = .now) -> Bool {
        guard let date = followUpDate(for: request, statusCatalog: statusCatalog) else { return false }
        return calendar.startOfDay(for: date) <= calendar.startOfDay(for: now)
    }

    /// The day a follow-up snoozed today comes back, on the holiday
    /// calendar of the request's law.
    func snoozedFollowUpDate(_ snooze: FollowUpSnooze, lawID: String, asOf now: Date = .now) -> Date {
        FollowUpPolicy.snoozedDate(snooze, from: now, calculator: calculator(lawID: lawID))
    }

    /// The date to follow up on a request, or nil when nothing is owed.
    func followUpDate(for request: RecordsRequest, statusCatalog: StatusCatalog) -> Date? {
        let isDraft = request.statusKey == BuiltInStatus.draft.rawValue
            || request.statusKey == BuiltInStatus.readyToSubmit.rawValue
        return FollowUpPolicy.followUpDate(
            isOpen: statusCatalog.isOpen(request.statusKey) && !isDraft,
            submittedAt: request.submittedAt,
            effectiveDueDate: request.effectiveDueDate,
            agencyStatedDueAt: request.agencyStatedDueAt,
            lastReplyAt: request.lastReplyAt,
            override: request.followUpOverrideAt,
            lastChaseAt: request.lastChaseAt,
            calculator: calculator(lawID: request.lawID, closures: request.agencyClosures)
        )
    }
}
