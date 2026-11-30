//
//  OregonWashingtonHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Oregon legal holidays (ORS 187.010) and Washington legal holidays
//  (RCW 1.16.050), as researched in Docs/Jurisdictions/OR.md and WA.md
//  (verified 2026-11-30). Both move a Saturday holiday to Friday and a
//  Sunday holiday to Monday. Neither closes for Columbus Day.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let oregon = RuleBasedHolidayProvider(regionName: "Oregon", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // 2021 c.201, effective September 25, 2021: first observed 2022.
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    static let washington = RuleBasedHolidayProvider(regionName: "Washington", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // 2021 c 295; first observed 2022 (exact effective date unverified).
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Native American Heritage Day", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])
}
