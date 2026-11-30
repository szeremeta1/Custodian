//
//  NebraskaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Nebraska state holidays, Neb. Rev. Stat. 25-2221 and 84-1001: Arbor Day
//  (the last Friday in April), the day after Thanksgiving, and Juneteenth
//  since LB29 (approved April 18, 2022, with an emergency clause). Saturday
//  holidays move to Friday and Sunday holidays to Monday.
//
//  The public records law's business day also excludes any day the
//  custodian's own office is closed (84-712), so a local body's extra
//  closures can lengthen the clock. Sources: Docs/Jurisdictions/NE.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var nebraska: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Nebraska (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("President's Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Arbor Day", .lastWeekday(weekday: 6, month: 4)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Indigenous Peoples' Day and Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
