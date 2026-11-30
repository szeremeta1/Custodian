//
//  IndianaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Indiana legal holidays, IC 1-1-9-1: Saturday → Friday, Sunday → Monday,
//  with Good Friday and "the day of any general, municipal, or primary
//  election" (the primary on the Tuesday after the first Monday in May,
//  the general or municipal election on the Tuesday after the first
//  Monday in November, every year). No Juneteenth.
//
//  The State Personnel Department moves Lincoln's Birthday to the day
//  after Thanksgiving and Washington's Birthday to the workday before
//  Christmas; state offices are open on February 12 and the third Monday
//  in February. Those moved dates are taken from the published SPD
//  schedules (2026, 2027); other years use the statutory dates until a
//  schedule is added. Sources: Docs/Jurisdictions/IN.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var indiana: RuleBasedHolidayProvider {
        let spdYears = HolidayYears.between(2026, 2027)
        return RuleBasedHolidayProvider(regionName: "Indiana (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Lincoln's Birthday", .fixed(month: 2, day: 12), years: .through(2025)),
            HolidayRule("Lincoln's Birthday", .fixed(month: 2, day: 12), years: .from(2028)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2), years: .through(2025)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2), years: .from(2028)),
            HolidayRule("Good Friday", .goodFriday),
            HolidayRule("Primary Election Day", .offset(from: .nthWeekday(1, weekday: 2, month: 5), days: 1)),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
            HolidayRule("Election Day", .generalElectionDay),
            HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Lincoln's Birthday (observed)", .dayAfterThanksgiving, years: spdYears),
            HolidayRule("Washington's Birthday (observed)", .explicit([
                HolidayExplicitDate(year: 2026, month: 12, day: 24),
                HolidayExplicitDate(year: 2027, month: 12, day: 23),
            ])),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
