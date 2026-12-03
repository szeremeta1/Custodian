//
//  BusinessDayCalculator.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Pure business-day arithmetic: weekends and jurisdiction holidays are
//  skipped. This is the single home of deadline math — nothing elsewhere
//  in the app counts days.
//

import Foundation
import Synchronization

nonisolated struct BusinessDayCalculator: Sendable {
    var calendar: Calendar
    var holidayProvider: any HolidayProvider

    init(calendar: Calendar = .current, holidayProvider: any HolidayProvider) {
        self.calendar = calendar
        self.holidayProvider = holidayProvider
    }

    // MARK: Classification

    func isWeekend(_ date: Date) -> Bool {
        // Statutory weekends are Saturday/Sunday regardless of the Mac's
        // region settings — `Calendar.isDateInWeekend` follows the locale,
        // which would move the weekend on e.g. Middle-Eastern regions.
        let weekday = calendar.component(.weekday, from: date)
        return weekday == 1 || weekday == 7
    }

    func isHoliday(_ date: Date) -> Bool {
        let day = calendar.startOfDay(for: date)
        let year = calendar.component(.year, from: day)
        return HolidayCache.dates(for: holidayProvider, year: year, calendar: calendar).contains(day)
    }

    func isBusinessDay(_ date: Date) -> Bool {
        !isWeekend(date) && !isHoliday(date)
    }

    // MARK: Arithmetic

    /// Day zero of a period counted in business days: the day the office
    /// received the request. A request that arrives on a weekend, a
    /// holiday or a day the office is closed is received on the next
    /// business day, so the count starts there (GRC practice under OPRA;
    /// 5 U.S.C. § 552(a)(6)(A)(i) counts from receipt by the agency; the
    /// UK Information Commissioner reads FOIA 2000 s. 10 the same way).
    func dayZero(forReceiptOn date: Date) -> Date {
        nextBusinessDay(onOrAfter: date)
    }

    /// The last day of a response period of `count` business days for a
    /// request received on `date`: day zero is the day of receipt (moved
    /// to the next business day when the office was closed), and the
    /// response is due by the end of the `count`th business day after it.
    func responseDeadline(businessDays count: Int, receivedOn date: Date) -> Date {
        addingBusinessDays(count, to: dayZero(forReceiptOn: date))
    }

    /// The date `count` business days after `date`. The starting date itself
    /// is never counted — matching OPRA practice, where the day a request is
    /// received is day zero.
    func addingBusinessDays(_ count: Int, to date: Date) -> Date {
        precondition(count >= 0, "Deadline arithmetic only moves forward")
        var current = calendar.startOfDay(for: date)
        var remaining = count
        while remaining > 0 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            // Re-normalize so a DST transition can never drift the time
            // component across many iterations.
            current = calendar.startOfDay(for: next)
            if isBusinessDay(current) {
                remaining -= 1
            }
        }
        return current
    }

    /// The business day that falls `count` business days before `date`:
    /// the inverse of `addingBusinessDays`, so `businessDays(from:to:)`
    /// between the result and `date` is exactly `count`.
    func subtractingBusinessDays(_ count: Int, from date: Date) -> Date {
        precondition(count >= 0, "Pass a positive count; the direction is in the name")
        var current = calendar.startOfDay(for: date)
        var remaining = count
        while remaining > 0 {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: current) else { break }
            current = calendar.startOfDay(for: previous)
            if isBusinessDay(current) {
                remaining -= 1
            }
        }
        return current
    }

    /// The first business day on or after `date`.
    func nextBusinessDay(onOrAfter date: Date) -> Date {
        var current = calendar.startOfDay(for: date)
        while !isBusinessDay(current) {
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = calendar.startOfDay(for: next)
        }
        return current
    }

    /// Business days strictly after `start`, up to and including `end`.
    /// Returns a negative count when `end` precedes `start`.
    func businessDays(from start: Date, to end: Date) -> Int {
        let startDay = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        if startDay == endDay { return 0 }

        let forward = startDay < endDay
        let lower = forward ? startDay : endDay
        let upper = forward ? endDay : startDay

        var count = 0
        var current = lower
        while current < upper {
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
            if isBusinessDay(current) {
                count += 1
            }
        }
        return forward ? count : -count
    }
}

/// Each region's observed holidays per year, worked out once. Counting a
/// long-overdue request walks hundreds of days, and every dashboard
/// update counts every open request, so rebuilding the year's holidays
/// for each day counted was the dashboard's main cost.
private nonisolated enum HolidayCache {
    struct Key: Hashable {
        let region: String
        let year: Int
        let calendar: Calendar.Identifier
        let timeZone: TimeZone
    }

    private static let storage = Mutex<[Key: Set<Date>]>([:])

    static func dates(for provider: any HolidayProvider, year: Int, calendar: Calendar) -> Set<Date> {
        let key = Key(region: provider.regionName, year: year, calendar: calendar.identifier, timeZone: calendar.timeZone)
        if let cached = storage.withLock({ $0[key] }) { return cached }
        let dates = Set(provider.holidays(observedIn: year, calendar: calendar).map(\.date))
        storage.withLock { $0[key] = dates }
        return dates
    }
}
