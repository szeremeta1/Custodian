//
//  DistrictOfColumbiaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Legal public holidays for District of Columbia government employees,
//  D.C. Code § 1-612.02(a). A Saturday holiday is observed the Friday
//  before and a Sunday holiday the Monday after (§ 1-612.02(b)), except
//  Inauguration Day, which is never moved back to a Friday (§ 28-2701).
//  Mayor-designated extra days are not predictable and are not listed.
//  Verified 2026-11-30; sources in Docs/Jurisdictions/DC.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static let districtOfColumbia = RuleBasedHolidayProvider(
        regionName: "District of Columbia (government)",
        rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Inauguration Day", .fixed(month: 1, day: 20),
                        observance: .sundayToMonday, years: .every(4, from: 1981)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            // D.C. Law 16-191, "beginning in 2007".
            HolidayRule("D.C. Emancipation Day", .fixed(month: 4, day: 16), years: .from(2007)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            // In § 1-612.02 by D.C. Law 24-147 (2022) at the latest; the
            // exact effective year is unverified.
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Indigenous Peoples' Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ]
    )
}
