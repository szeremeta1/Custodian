//
//  NewHampshireHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days New Hampshire state offices close: the ten state-employee
//  holidays of N.H. Admin. R. Per 1301.02. Columbus Day and the biennial
//  Election Day are legal holidays under RSA 288:1 but state offices stay
//  open; Juneteenth isn't a New Hampshire legal holiday. A Saturday
//  holiday is observed the Friday before and a Sunday holiday the Monday
//  after (State employees' collective bargaining agreement, Art. IX).
//  Towns and counties set their own calendars. Verified 2026-11-30;
//  sources in Docs/Jurisdictions/NH.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let newHampshire = RuleBasedHolidayProvider(
        regionName: "New Hampshire (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Civil Rights Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day After Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
