//
//  SouthDakotaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  South Dakota legal holidays, SDCL 1-5-1. New Year's Day, Juneteenth,
//  Independence Day, Veterans' Day and Christmas move Saturday → Friday
//  and Sunday → Monday; the rest fall on fixed weekdays. South Dakota
//  observes Native Americans' Day, not Columbus Day, on the second Monday
//  in October. Juneteenth was added by SL 2022, ch 1 without an emergency
//  clause, so it's counted from 2023 (see Docs/Jurisdictions/SD.md).
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var southDakota: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "South Dakota (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Lincoln and Washington Birthdays", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2023)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Native Americans' Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
