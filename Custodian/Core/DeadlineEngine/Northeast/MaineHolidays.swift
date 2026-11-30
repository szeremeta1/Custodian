//
//  MaineHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days Maine state offices close: the legal holidays of 4 M.R.S. § 1051
//  plus Thanksgiving Friday, per the Bureau of Human Resources (Policy and
//  Practices Manual § 12.5 and its published schedules). A Saturday
//  holiday is observed the Friday before, a Sunday holiday the Monday
//  after. Verified 2026-11-30; sources in Docs/Jurisdictions/ME.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let maine = RuleBasedHolidayProvider(
        regionName: "Maine (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Patriot's Day", .nthWeekday(3, weekday: 2, month: 4)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // Added by a 2021 public law; the first year it closed offices
            // is unverified, so earlier years aren't claimed.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Indigenous Peoples Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Thanksgiving Friday", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
