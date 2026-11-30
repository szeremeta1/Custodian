//
//  IllinoisHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Illinois state holidays: 80 Ill. Adm. Code 303.190 (Lincoln's Birthday,
//  Columbus Day, the general election in even years when House members are
//  elected, Juneteenth since 2022) plus the day after Thanksgiving, which
//  isn't in the rule but closes offices on every official CMS schedule.
//  Statute moves only Sunday holidays (205 ILCS 630/17(d)); CMS schedules
//  also move Saturday holidays to the Friday before (July 3, 2026), and
//  that's what state offices do. Sources: Docs/Jurisdictions/IL.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var illinois: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Illinois (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Lincoln's Birthday", .fixed(month: 2, day: 12)),
            HolidayRule("Presidents Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("General Election Day", .generalElectionDay, years: .evenYears),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
