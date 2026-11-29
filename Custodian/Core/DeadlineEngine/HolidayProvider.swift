//
//  HolidayProvider.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Jurisdiction-specific holiday calendars used by the deadline engine.
//  Each public-records law supplies the provider matching its jurisdiction.
//

import Foundation

nonisolated struct Holiday: Sendable, Hashable, Identifiable {
    var name: String
    /// The observed date (already shifted for weekend observation rules).
    var date: Date

    var id: String { "\(name)-\(date.timeIntervalSinceReferenceDate)" }
}

nonisolated protocol HolidayProvider: Sendable {
    var regionName: String { get }

    /// All holidays *observed* within the given calendar year, normalized to
    /// the start of day in the given calendar. Implementations must account
    /// for observations that cross year boundaries (e.g. New Year's Day
    /// falling on a Saturday is observed on December 31 of the prior year).
    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday]
}

// MARK: - Shared date-construction helpers

nonisolated extension HolidayProvider {
    /// A concrete date in the provider's calendar, at start of day.
    func makeDate(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        return calendar.date(from: components).map(calendar.startOfDay(for:))
    }

    /// The nth occurrence of a weekday in a month (weekday: 1 = Sunday … 7 = Saturday).
    func nthWeekday(_ n: Int, weekday: Int, month: Int, year: Int, calendar: Calendar) -> Date? {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.weekday = weekday
        components.weekdayOrdinal = n
        return calendar.date(from: components).map(calendar.startOfDay(for:))
    }

    /// The last occurrence of a weekday in a month.
    func lastWeekday(weekday: Int, month: Int, year: Int, calendar: Calendar) -> Date? {
        // weekdayOrdinal -1 means "last" in Foundation's calendar math.
        var components = DateComponents()
        components.year = year
        components.month = month
        components.weekday = weekday
        components.weekdayOrdinal = -1
        return calendar.date(from: components).map(calendar.startOfDay(for:))
    }

    /// Shifts a fixed-date holiday for weekend observation:
    /// Saturday → preceding Friday, Sunday → following Monday.
    func observedDate(for date: Date, calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: date)
        if weekday == 7, let friday = calendar.date(byAdding: .day, value: -1, to: date) {
            return calendar.startOfDay(for: friday)
        }
        if weekday == 1, let monday = calendar.date(byAdding: .day, value: 1, to: date) {
            return calendar.startOfDay(for: monday)
        }
        return calendar.startOfDay(for: date)
    }

    /// Western (Gregorian) Easter Sunday — anonymous Gregorian algorithm.
    func easterSunday(year: Int, calendar: Calendar) -> Date? {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return makeDate(year: year, month: month, day: day, calendar: calendar)
    }
}
