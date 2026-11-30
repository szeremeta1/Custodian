//
//  AlaskaHawaiiHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Alaska legal holidays (AS 44.12.010–.025) and Hawaii state holidays
//  (HRS §§ 8-1, 8-2), as researched in Docs/Jurisdictions/AK.md and HI.md
//  (verified 2026-11-30). Both move a Saturday holiday to Friday and a
//  Sunday holiday to Monday.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let alaska = RuleBasedHolidayProvider(regionName: "Alaska", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Seward's Day", .lastWeekday(weekday: 2, month: 3)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // Ch. 10 SLA 2024, effective September 25, 2024: first observed 2025.
        HolidayRule("Juneteenth Day", .fixed(month: 6, day: 19), years: .from(2025)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Alaska Day", .fixed(month: 10, day: 18)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    /// Hawaii does not observe Juneteenth or Columbus Day as holidays.
    /// General Election Day is a holiday in even years only.
    static let hawaii = RuleBasedHolidayProvider(regionName: "Hawaii", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Dr. Martin Luther King, Jr., Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Prince Jonah Kūhiō Kalanianaʻole Day", .fixed(month: 3, day: 26)),
        HolidayRule("Good Friday", .goodFriday),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("King Kamehameha I Day", .fixed(month: 6, day: 11)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Statehood Day", .nthWeekday(3, weekday: 6, month: 8)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("General Election Day", .generalElectionDay, years: .evenYears),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])
}
