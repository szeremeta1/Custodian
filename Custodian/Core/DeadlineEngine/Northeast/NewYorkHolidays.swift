//
//  NewYorkHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  New York public holidays, General Construction Law § 24, which the
//  Committee on Open Government treats as non-business days for FOIL. A
//  Sunday holiday moves to Monday; a Saturday holiday does not move (the
//  Department of Civil Service calls it a "pass day" and designates no
//  Friday), so a Friday before a Saturday holiday is a business day.
//  Lincoln's Birthday and Election Day are listed because § 24 makes them
//  legal holidays, although many state offices stay open (they are
//  floating holidays for state employees). Flag Day always falls on a
//  Sunday and never moves, so it is left out. Verified 2026-11-30;
//  sources in Docs/Jurisdictions/NY.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let newYork = RuleBasedHolidayProvider(
        regionName: "New York (General Construction Law § 24)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .sundayToMonday),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Lincoln's Birthday", .fixed(month: 2, day: 12), observance: .sundayToMonday),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // L. 2020, ch. 249, effective October 14, 2020.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), observance: .sundayToMonday, years: .from(2021)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Election Day", .generalElectionDay),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11), observance: .sundayToMonday),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .sundayToMonday),
        ]
    )
}
