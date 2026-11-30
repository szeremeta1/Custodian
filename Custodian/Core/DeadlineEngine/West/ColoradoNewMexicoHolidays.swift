//
//  ColoradoNewMexicoHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Colorado legal holidays (C.R.S. § 24-11-101) and the New Mexico state
//  personnel holiday schedule (NMSA 1978, §§ 12-5-2, 12-5-3; State
//  Personnel Board schedule), as researched in Docs/Jurisdictions/CO.md
//  and NM.md (verified 2026-11-30).
//
//  Both statutes move only a Sunday holiday to Monday; both states' HR
//  schedules also move a Saturday holiday to Friday, and offices close on
//  that Friday, so the federal-style rule is used.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let colorado = RuleBasedHolidayProvider(regionName: "Colorado", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Washington-Lincoln Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // S.B. 22-139, effective May 2, 2022.
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        // H.B. 20-1031 replaced Columbus Day, effective September 14, 2020.
        HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10), years: .through(2019)),
        HolidayRule("Frances Xavier Cabrini Day", .nthWeekday(1, weekday: 2, month: 10), years: .from(2020)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    /// The days New Mexico state offices close. The State Personnel Board
    /// moves Presidents' Day to the Friday after Thanksgiving, so offices
    /// are open on the third Monday in February. Juneteenth is on the
    /// board's schedule (not in § 12-5-2); 2026 is the first year verified.
    static let newMexico = RuleBasedHolidayProvider(regionName: "New Mexico", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2026)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        // Columbus Day became Indigenous Peoples' Day on July 1, 2019; the
        // date rule is unchanged.
        HolidayRule("Indigenous Peoples' Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Presidents' Day (Observed)", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])
}
