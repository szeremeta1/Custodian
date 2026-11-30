//
//  OhioHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Ohio state holidays, R.C. 124.19(A) (Juneteenth since the version
//  effective September 30, 2021). Weekend observance for state offices
//  follows R.C. 124.18(B)(4): Saturday → the preceding Friday, Sunday →
//  the following Monday. Ohio's public records law has no fixed response
//  deadline, but these days matter for the three-business-day cure period
//  before a lawsuit and the Court of Claims' business-day steps.
//  Sources and dates: Docs/Jurisdictions/OH.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var ohio: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Ohio (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Washington-Lincoln Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
