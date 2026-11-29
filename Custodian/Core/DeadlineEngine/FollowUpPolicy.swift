//
//  FollowUpPolicy.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  When to chase an agency. Statutory requests are chased the business day
//  after they fall due (or after a later date the agency itself gave);
//  enquiries with no statutory clock are chased twenty weekdays after the
//  last contact. A manual follow-up date always wins, and resolved
//  requests owe nothing. Pure date arithmetic — the deadline engine wraps
//  it for models.
//

import Foundation

/// A calendar with weekends but no holidays — for enquiries that no US
/// statute governs (foreign archives, broadcasters, other states' laws).
nonisolated struct WeekendsOnlyHolidayProvider: HolidayProvider {
    var regionName: String { "Weekdays only" }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] { [] }
}

nonisolated enum FollowUpPolicy {
    /// Weekdays to wait on an enquiry that has no statutory clock.
    static let enquiryWindowBusinessDays = 20

    static func followUpDate(
        isOpen: Bool,
        submittedAt: Date?,
        effectiveDueDate: Date?,
        agencyStatedDueAt: Date?,
        lastReplyAt: Date?,
        override: Date?,
        calculator: BusinessDayCalculator
    ) -> Date? {
        guard isOpen else { return nil }
        if let override { return calculator.calendar.startOfDay(for: override) }

        let deadlines = [effectiveDueDate, agencyStatedDueAt].compactMap { $0 }
        if let latest = deadlines.max() {
            let dayAfter = calculator.addingBusinessDays(1, to: latest)
            // The agency answered after the clock ran out (a status update,
            // an estimate): give that answer the enquiry window before
            // chasing again.
            if let lastReplyAt, calculator.calendar.startOfDay(for: lastReplyAt) >= calculator.calendar.startOfDay(for: latest) {
                return max(dayAfter, calculator.addingBusinessDays(enquiryWindowBusinessDays, to: lastReplyAt))
            }
            return dayAfter
        }

        let contacts = [submittedAt, lastReplyAt].compactMap { $0 }
        guard let lastContact = contacts.max() else { return nil }
        return calculator.addingBusinessDays(enquiryWindowBusinessDays, to: lastContact)
    }
}

extension DeadlineEngine {
    /// Business days from today to a request's follow-up date, on the
    /// request's own holiday calendar — negative once the date has passed.
    /// The same unit the deadline badges count in.
    func businessDaysUntilFollowUp(_ date: Date, lawID: String, asOf now: Date = .now) -> Int {
        let provider: any HolidayProvider = lawRegistry.law(id: lawID)?.holidayProvider
            ?? WeekendsOnlyHolidayProvider()
        return BusinessDayCalculator(calendar: calendar, holidayProvider: provider)
            .businessDays(from: now, to: date)
    }

    /// Whether a request's follow-up date has arrived (today or earlier,
    /// by calendar day). The one rule behind the request list's Follow-Up
    /// Due filter and every Follow up badge.
    func isFollowUpDue(for request: RecordsRequest, statusCatalog: StatusCatalog, asOf now: Date = .now) -> Bool {
        guard let date = followUpDate(for: request, statusCatalog: statusCatalog) else { return false }
        return calendar.startOfDay(for: date) <= calendar.startOfDay(for: now)
    }

    /// The date to follow up on a request, or nil when nothing is owed.
    func followUpDate(for request: RecordsRequest, statusCatalog: StatusCatalog) -> Date? {
        let provider: any HolidayProvider = lawRegistry.law(id: request.lawID)?.holidayProvider
            ?? WeekendsOnlyHolidayProvider()
        let isDraft = request.statusKey == BuiltInStatus.draft.rawValue
            || request.statusKey == BuiltInStatus.readyToSubmit.rawValue
        return FollowUpPolicy.followUpDate(
            isOpen: statusCatalog.isOpen(request.statusKey) && !isDraft,
            submittedAt: request.submittedAt,
            effectiveDueDate: request.effectiveDueDate,
            agencyStatedDueAt: request.agencyStatedDueAt,
            lastReplyAt: request.lastReplyAt,
            override: request.followUpOverrideAt,
            calculator: BusinessDayCalculator(calendar: calendar, holidayProvider: provider)
        )
    }
}
