//
//  RhodeIslandHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days Rhode Island state offices close, from R.I. Gen. Laws § 25-1-1
//  (as amended by P.L. 2023, ch. 81 and 82) and the official closure
//  lists (Controller 2025; Judiciary 2026 and 2027). New Year's Day,
//  Juneteenth, Independence Day, Veterans' Day and Christmas move to the
//  following Monday whether they fall on a Saturday or a Sunday.
//  Washington's Birthday and May 4 are statutory holidays but appear on
//  no state-employee closure list, so offices are open and they are left
//  out. Thanksgiving is set by proclamation (§ 25-1-2) on the fourth
//  Thursday. Verified 2026-11-30; sources in Docs/Jurisdictions/RI.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let rhodeIsland = RuleBasedHolidayProvider(
        regionName: "Rhode Island (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .followingMonday),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // Effective January 1, 2024.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), observance: .followingMonday, years: .from(2024)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .followingMonday),
            HolidayRule("Victory Day", .nthWeekday(2, weekday: 2, month: 8)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            // Years with a general election of state officers.
            HolidayRule("Election Day", .generalElectionDay, years: .evenYears),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11), observance: .followingMonday),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .followingMonday),
        ]
    )
}
