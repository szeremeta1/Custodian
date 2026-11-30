//
//  KansasHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The days KORA's clock skips. K.S.A. 45-217(b) defines a business day as
//  any day other than a weekend "or day designated as a holiday by the
//  congress of the United States, by the legislature or governor of this
//  state" — so the federal holidays count even where state offices stay
//  open (Presidents Day, Columbus Day), on top of the state's own closures.
//
//  State closures: K.A.R. 1-9-2(a) (Saturday → Friday, Sunday → Monday)
//  and days the governor designates each year under K.A.R. 1-9-2(b)(1).
//  Designated days are listed year by year from the Department of
//  Administration's official calendar; add each new year's list when it
//  is published. Sources and dates: Docs/Jurisdictions/KS.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var kansas: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Kansas (KORA business days)", rules: [
            // Congress-designated (5 U.S.C. § 6103) and K.S.A. 35-107.
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Presidents Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2021)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
            // Governor-designated closures (K.A.R. 1-9-2(b)(1)), from the
            // official executive-branch calendar for each year.
            HolidayRule("Day after Thanksgiving", .explicit([
                HolidayExplicitDate(year: 2026, month: 11, day: 27),
            ])),
            HolidayRule("Christmas Eve", .explicit([
                HolidayExplicitDate(year: 2026, month: 12, day: 24),
            ])),
        ])
    }
}
