//
//  VermontHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days Vermont state offices close, from 1 V.S.A. § 371 and the
//  Department of Human Resources holiday schedule for non-management and
//  exempt staff. Juneteenth and Indigenous Peoples' Day are legal holidays
//  but most state offices stay open, so they are left out; DHR says most
//  offices close the day after Thanksgiving. Saturday holidays are
//  observed the Friday before and Sunday holidays the Monday after
//  (§ 371(b)). Under the Public Records Act a business day is a day the
//  agency is open (§ 317(a)(1)), so a town office can differ.
//  Verified 2026-11-30; sources in Docs/Jurisdictions/VT.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let vermont = RuleBasedHolidayProvider(
        regionName: "Vermont (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
            // The first Tuesday in March.
            HolidayRule("Town Meeting Day", .nthWeekday(1, weekday: 3, month: 3)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Bennington Battle Day", .fixed(month: 8, day: 16)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day After Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
