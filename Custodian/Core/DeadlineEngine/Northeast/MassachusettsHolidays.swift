//
//  MassachusettsHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Massachusetts legal holidays, G.L. c. 4, § 7, cl. 18. A holiday on a
//  Sunday is observed the following Monday; one on a Saturday is not
//  moved and state offices stay open the Friday before (Secretary of the
//  Commonwealth holiday page; Trial Court list). Evacuation Day and Bunker
//  Hill Day are Suffolk County only, and the statute keeps state and
//  municipal offices there open, so neither stops a records clock.
//  Verified 2026-11-30; sources in Docs/Jurisdictions/MA.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let massachusetts = RuleBasedHolidayProvider(
        regionName: "Massachusetts (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .sundayToMonday),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Patriots' Day", .nthWeekday(3, weekday: 2, month: 4)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // Signed July 24, 2020; in 2021 state offices stayed open and
            // employees got a floating day. Closures from 2022 on are an
            // inference (unverified); courts close on it.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), observance: .sundayToMonday, years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11), observance: .sundayToMonday),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .sundayToMonday),
        ]
    )
}
