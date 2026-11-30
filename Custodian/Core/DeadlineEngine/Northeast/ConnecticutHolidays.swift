//
//  ConnecticutHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Connecticut legal holidays, Conn. Gen. Stat. § 1-4, plus Good Friday
//  and Thanksgiving as designated by the Governor, matching the
//  Department of Administrative Services observance calendars for
//  2025–2027. Lincoln Day closes state offices. A Saturday holiday is
//  observed the Friday before and a Sunday holiday the Monday after
//  (§ 1-4). Election Day and the day after Thanksgiving are not holidays.
//  Verified 2026-11-30; sources in Docs/Jurisdictions/CT.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let connecticut = RuleBasedHolidayProvider(
        regionName: "Connecticut (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            // "The first Monday occurring on or after January fifteenth" —
            // always the third Monday.
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Lincoln Day", .fixed(month: 2, day: 12)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Good Friday", .goodFriday),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // P.A. 22-128; first observed June 19, 2023.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2023)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
