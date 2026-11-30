//
//  PennsylvaniaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days Pennsylvania's state administrative offices close, from the Office
//  of Administration's annual holiday circulars (24-12 for 2025, 25-13 for
//  2026, 26-14 for 2027). Good Friday, Flag Day and Election Day are legal
//  holidays under 44 P.S. § 11 but offices stay open, so they are left
//  out; the day after Thanksgiving and Juneteenth close offices though the
//  1893 Act doesn't list them. A Saturday holiday is observed the Friday
//  before and a Sunday holiday the Monday after (Manual M530.7).
//  Counties, municipalities and school districts set their own calendars.
//  Verified 2026-11-30; sources in Docs/Jurisdictions/PA.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let pennsylvania = RuleBasedHolidayProvider(
        regionName: "Pennsylvania (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // On every circular from 2025 on; the first year it closed
            // offices is unverified, so earlier years aren't claimed.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2025)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Indigenous Peoples' Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day After Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
