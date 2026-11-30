//
//  DelawareHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Delaware legal holidays, 1 Del. C. § 501, as published by the
//  Department of Human Resources. Includes Good Friday, the day after
//  Thanksgiving and, in even years, the general Election Day; Presidents'
//  Day and Columbus Day are not Delaware holidays. Saturday holidays are
//  observed the Friday before and Sunday holidays the Monday after
//  (§ 501(b)). Return Day (Sussex County, afternoon only) is left out: it
//  doesn't close a full business day statewide.
//  Verified 2026-11-30; sources in Docs/Jurisdictions/DE.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let delaware = RuleBasedHolidayProvider(
        regionName: "Delaware (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Good Friday", .goodFriday),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // 83 Del. Laws c. 257, approved October 27, 2021.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Election Day", .generalElectionDay, years: .evenYears),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day After Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
