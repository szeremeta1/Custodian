//
//  UnitedKingdomHolidayProvider.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The days that are not "working days" under the Freedom of Information
//  Act 2000, s. 10(6): Christmas Day, Good Friday and any day that is a
//  bank holiday under the Banking and Financial Dealings Act 1971 in any
//  part of the United Kingdom. A Scottish or Northern Irish bank holiday
//  stops the clock for an authority in England too (St Andrew's Day, the
//  Battle of the Boyne, 2 January).
//
//  For the years the government has published (2025 through 2028) the
//  days come from its own list, PublishedHolidayTables.unitedKingdom,
//  which carries the substitute days and one-off holidays (Scotland's
//  15 June 2026). Other years are worked out from the usual rules, so a
//  one-off holiday proclaimed for them is missing until the table grows.
//

import Foundation

nonisolated struct UnitedKingdomHolidayProvider: HolidayProvider {
    var regionName: String { "United Kingdom (any part)" }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] {
        if PublishedHolidayTables.years.contains(year) {
            return PublishedHolidayTables.holidays(PublishedHolidayTables.unitedKingdom, observedIn: year, calendar: calendar)
                .sorted { $0.date < $1.date }
        }
        return Self.ruleBased.holidays(observedIn: year, calendar: calendar)
    }

    /// The standing bank holidays of all three parts of the country. A
    /// holiday on a weekend moves to the next weekday that isn't already
    /// one (so Christmas Day on a Saturday and Boxing Day on a Sunday
    /// become Monday and Tuesday): `.followingMonday` covers every case
    /// but that pair, which is listed as its own rules below.
    static let ruleBased = RuleBasedHolidayProvider(
        regionName: "United Kingdom (any part), by rule",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .followingMonday),
            // Scotland's 2 January. It moves when it, or New Year's Day
            // before it, falls on a weekend: 1 January on a Sunday makes
            // it Tuesday the 3rd, on a Friday Monday the 4th, on a
            // Saturday Tuesday the 4th.
            HolidayRule("2nd January (Scotland)", .fixed(month: 1, day: 2), observance: .none, onlyOnWeekdays: [3, 4, 5, 6]),
            HolidayRule("2nd January (Scotland)", .fixed(month: 1, day: 3), observance: .none, onlyOnWeekdays: [3]),
            HolidayRule("2nd January (Scotland)", .fixed(month: 1, day: 4), observance: .none, onlyOnWeekdays: [2, 3]),
            HolidayRule("St Patrick's Day (Northern Ireland)", .fixed(month: 3, day: 17), observance: .followingMonday),
            HolidayRule("Good Friday", .goodFriday, observance: .none),
            HolidayRule("Easter Monday (England and Wales, Northern Ireland)", .easterOffset(days: 1), observance: .none),
            HolidayRule("Early May bank holiday", .nthWeekday(1, weekday: 2, month: 5), observance: .none),
            HolidayRule("Spring bank holiday", .lastWeekday(weekday: 2, month: 5), observance: .none),
            HolidayRule("Battle of the Boyne (Northern Ireland)", .fixed(month: 7, day: 12), observance: .followingMonday),
            HolidayRule("Summer bank holiday (Scotland)", .nthWeekday(1, weekday: 2, month: 8), observance: .none),
            HolidayRule("Summer bank holiday (England and Wales, Northern Ireland)", .lastWeekday(weekday: 2, month: 8), observance: .none),
            HolidayRule("St Andrew's Day (Scotland)", .fixed(month: 11, day: 30), observance: .followingMonday),
            // Christmas Day and Boxing Day, with their substitutes.
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .none, onlyOnWeekdays: [2, 3, 4, 5, 6]),
            HolidayRule("Boxing Day", .fixed(month: 12, day: 26), observance: .none, onlyOnWeekdays: [2, 3, 4, 5, 6]),
            HolidayRule("Christmas Day (substitute)", .fixed(month: 12, day: 27), observance: .none, onlyOnWeekdays: [2, 3]),
            HolidayRule("Boxing Day (substitute)", .fixed(month: 12, day: 28), observance: .none, onlyOnWeekdays: [2, 3]),
        ]
    )
}
