//
//  ArizonaNevadaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Arizona legal holidays (A.R.S. § 1-301) and Nevada legal holidays
//  (NRS 236.015), as researched in Docs/Jurisdictions/AZ.md and NV.md
//  (verified 2026-11-30). In both states a fixed-date holiday on a
//  Saturday is observed Friday and on a Sunday the following Monday.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    /// Arizona does not observe Juneteenth, Election Day or the day after
    /// Thanksgiving as state holidays.
    static let arizona = RuleBasedHolidayProvider(regionName: "Arizona", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr./Civil Rights Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Lincoln/Washington Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    /// Nevada keeps Nevada Day and Family Day but not Columbus Day.
    static let nevada = RuleBasedHolidayProvider(regionName: "Nevada", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // A.B. 140 (2023), effective June 8, 2023.
        HolidayRule("Juneteenth Day", .fixed(month: 6, day: 19), years: .from(2023)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Nevada Day", .lastWeekday(weekday: 6, month: 10)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Family Day", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])
}
