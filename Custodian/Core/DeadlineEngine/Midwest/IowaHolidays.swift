//
//  IowaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The nine paid holidays that close Iowa state offices, Iowa Code
//  1C.2(1), including the Friday after Thanksgiving; Saturday → Friday and
//  Sunday → Monday (1C.2(3)). Lincoln's and Washington's Birthdays are
//  legal holidays under 1C.1 but offices stay open, as they do on Columbus
//  Day, Juneteenth and Election Day. Sources: Docs/Jurisdictions/IA.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var iowa: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Iowa (state offices)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Friday after Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
