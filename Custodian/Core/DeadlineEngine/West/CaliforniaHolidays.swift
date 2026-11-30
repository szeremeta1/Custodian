//
//  CaliforniaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  California judicial holidays (Code Civ. Proc. § 135; Gov. Code §§ 6700,
//  6701), as researched in Docs/Jurisdictions/CA.md (verified 2026-11-30).
//
//  The CPRA's 10-day clock counts calendar days, so holidays matter only
//  for the last-day rule (Code Civ. Proc. §§ 12, 12a), which rolls past
//  judicial holidays. That set includes every day state offices close plus
//  Lincoln Day, Juneteenth and Native American Day, when offices are open.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    /// Sunday holidays move to Monday (Gov. Code § 6701(a)); a Saturday
    /// holiday stays on Saturday, except Veterans Day, which moves to
    /// Friday (§ 6701(b)).
    static let californiaJudicial = RuleBasedHolidayProvider(regionName: "California (judicial)", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .sundayToMonday),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Lincoln Day", .fixed(month: 2, day: 12), observance: .sundayToMonday),
        HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
        // Renamed Farmworkers Day by A.B. 2156, effective March 26, 2026.
        HolidayRule("César Chávez Day", .fixed(month: 3, day: 31), observance: .sundayToMonday, years: .through(2025)),
        HolidayRule("Farmworkers Day", .fixed(month: 3, day: 31), observance: .sundayToMonday, years: .from(2026)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // A.B. 1655, effective January 1, 2023. Not in § 6701(a)'s Sunday
        // rule, so a weekend Juneteenth isn't moved.
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), observance: .none, years: .from(2023)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        // A.B. 855 made Native American Day a judicial holiday from 2022.
        HolidayRule("Native American Day", .nthWeekday(4, weekday: 6, month: 9), years: .from(2022)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .sundayToMonday),
    ])
}
