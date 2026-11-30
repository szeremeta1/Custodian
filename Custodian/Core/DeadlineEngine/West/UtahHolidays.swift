//
//  UtahHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Utah legal holidays, Utah Code § 63G-1-301, as researched in
//  Docs/Jurisdictions/UT.md (verified 2026-11-30).
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let utah = RuleBasedHolidayProvider(regionName: "Utah", rules: [
        // § 63G-1-301(2): a fixed-date holiday on a Sunday is observed the
        // following Monday, on a Saturday the preceding Friday.
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        // A legal holiday from 2026 (effective May 6, 2026), so first
        // observed March 26, 2027. State employees get only a half day
        // (§ 63G-1-301(6)); counted as a non-business day because it is a
        // legal holiday under § 68-3-7. See UT.md § 2.
        HolidayRule("Good Friday", .goodFriday, years: .from(2027)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        // Through 2026 Juneteenth was observed on a Monday (June 19 on
        // Tuesday–Friday → that week's Monday; on a weekend → the next
        // Monday). Only 2025 and 2026 are verified; earlier years are left
        // out rather than guessed. From 2027 it is June 19 (2026 H.B. 309).
        HolidayRule("Juneteenth", .explicit([
            HolidayExplicitDate(year: 2025, month: 6, day: 16),
            HolidayExplicitDate(year: 2026, month: 6, day: 15),
        ]), observance: .none),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2027)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Pioneer Day", .fixed(month: 7, day: 24)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])
}
