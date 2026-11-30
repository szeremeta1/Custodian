//
//  MissouriHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Missouri state holidays, RSMo 9.010, including Lincoln's Birthday
//  (February 12) and Truman Day (May 8). The statute moves only Sunday
//  holidays (to Monday); the state-employee rule, 1 CSR 20-5.010(2)(B),
//  also moves Saturday holidays to the preceding Friday, and that's the
//  rule state offices close by. Juneteenth appears in the version of
//  9.010 effective August 28, 2022, so it's counted from 2023.
//  Sources and dates: Docs/Jurisdictions/MO.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var missouri: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Missouri (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Lincoln's Birthday", .fixed(month: 2, day: 12)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Truman Day", .fixed(month: 5, day: 8)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2023)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
