//
//  MinnesotaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Minnesota executive-branch holidays, Minn. Stat. 645.44 subd. 5. New
//  Year's Day, Juneteenth, Independence Day, Veterans Day and Christmas
//  move Saturday → Friday and Sunday → Monday. For the executive branch
//  the list adds the Friday after Thanksgiving and drops Indigenous
//  Peoples Day, so state agencies are open on the second Monday in
//  October. Sources and dates: Docs/Jurisdictions/MN.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var minnesota: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Minnesota (executive branch)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Washington's and Lincoln's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2023)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Friday after Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
