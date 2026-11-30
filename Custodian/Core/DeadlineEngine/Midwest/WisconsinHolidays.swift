//
//  WisconsinHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The nine days Wisconsin state offices close (Wis. Stat. 230.35(4)(a),
//  as listed by the Division of Personnel Management). A Sunday holiday
//  closes offices the following Monday; a Saturday holiday closes nothing
//  (employees get a floating holiday instead). Presidents Day, Juneteenth,
//  Columbus Day, Veterans Day and election days are legal holidays under
//  Wis. Stat. 995.20, but offices are open, so they aren't listed.
//  Sources and dates: Docs/Jurisdictions/WI.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var wisconsin: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Wisconsin (state offices)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .sundayToMonday),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Eve", .fixed(month: 12, day: 24), observance: .sundayToMonday),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .sundayToMonday),
            HolidayRule("New Year's Eve", .fixed(month: 12, day: 31), observance: .sundayToMonday),
        ])
    }
}
