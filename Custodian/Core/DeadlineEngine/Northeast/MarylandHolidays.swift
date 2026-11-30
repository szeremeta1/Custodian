//
//  MarylandHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days Maryland state offices close: the State employee holidays of
//  Md. Code Ann., State Pers. & Pens. § 9-201 (not the longer list of
//  "legal holidays" in Gen. Prov. § 1-111, which adds Lincoln's Birthday,
//  Maryland Day, Good Friday and Defenders' Day but closes no offices).
//  A Saturday holiday is observed the Friday before, a Sunday holiday the
//  Monday after (Maryland Manual; DBM holiday lists). Verified 2026-11-30;
//  sources in Docs/Jurisdictions/MD.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let maryland = RuleBasedHolidayProvider(
        regionName: "Maryland (state offices)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // 2022 Md. Laws ch. 64, effective June 1, 2022.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            // Statewide general elections fall in even years (gubernatorial
            // and presidential).
            HolidayRule("Election Day", .generalElectionDay, years: .evenYears),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            // 2008 Md. Laws ch. 486.
            HolidayRule("American Indian Heritage Day", .dayAfterThanksgiving, years: .from(2008)),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
