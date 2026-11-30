//
//  MichiganHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  State of Michigan paid holidays, Civil Service Commission Regulation
//  5.08 (effective June 12, 2026): a Saturday holiday is observed the
//  preceding Friday, a Sunday holiday the following Monday. Christmas Eve
//  and New Year's Eve have their own rule: on a Friday they're observed
//  the preceding Thursday, on a Sunday the preceding Friday (and on a
//  Saturday, under the general rule, the Friday).
//
//  MCL 435.101's statutory holidays also name Lincoln's Birthday and
//  Columbus Day, but state offices stay open on them, so they don't stop
//  the FOIA clock. Local public bodies set their own holidays.
//  Sources and dates: Docs/Jurisdictions/MI.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var michigan: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "Michigan (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Presidents Day", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("General Election Day", .generalElectionDay, years: .evenYears),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ] + eveRules("Christmas Eve", month: 12, day: 24)
          + eveRules("New Year's Eve", month: 12, day: 31))
    }

    /// Reg. 5.08 §3.B.2.a, as four weekday-conditional rules on the
    /// unshifted date: Monday–Thursday as is; Friday → Thursday; Saturday
    /// → Friday; Sunday → the preceding Friday. Each offset rule is keyed
    /// on the weekday its result lands on, which identifies the case.
    private static func eveRules(_ name: String, month: Int, day: Int) -> [HolidayRule] {
        let eve = HolidayDateRule.fixed(month: month, day: day)
        return [
            HolidayRule(name, eve, observance: .none, onlyOnWeekdays: [2, 3, 4, 5]),
            // Eve on a Friday: the day before is a Thursday.
            HolidayRule(name, .offset(from: eve, days: -1), observance: .none, onlyOnWeekdays: [5]),
            // Eve on a Saturday: the day before is a Friday.
            HolidayRule(name, .offset(from: eve, days: -1), observance: .none, onlyOnWeekdays: [6]),
            // Eve on a Sunday: two days before is a Friday.
            HolidayRule(name, .offset(from: eve, days: -2), observance: .none, onlyOnWeekdays: [6]),
        ]
    }
}
