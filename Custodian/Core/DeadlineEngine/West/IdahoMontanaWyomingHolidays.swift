//
//  IdahoMontanaWyomingHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Idaho (Idaho Code § 73-108), Montana (MCA § 1-1-216) and Wyoming
//  (Wyo. Stat. § 8-4-101) legal holidays, as researched in
//  Docs/Jurisdictions/ID.md, MT.md and WY.md (verified 2026-11-30).
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    /// Saturday holidays move to Friday, Sunday holidays to Monday. Idaho
    /// does not observe Juneteenth.
    static let idaho = RuleBasedHolidayProvider(regionName: "Idaho", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr.–Idaho Human Rights Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    /// Saturday holidays move to Friday, Sunday holidays to Monday. The
    /// state general election is a holiday in even years; whether odd-year
    /// elections are is unsettled, so they're left out. MCA § 1-1-216
    /// literally makes Saturday a business day; Custodian counts Monday to
    /// Friday like every other jurisdiction (see MT.md § 2).
    static let montana = RuleBasedHolidayProvider(regionName: "Montana", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Indigenous Peoples' Day and Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Election Day", .generalElectionDay, years: .evenYears),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    /// § 8-4-101(b) moves only a Sunday holiday to Monday; no Saturday
    /// rule was found, so a Saturday holiday isn't moved. That keeps the
    /// preceding Friday a business day, the conservative reading.
    static let wyoming = RuleBasedHolidayProvider(regionName: "Wyoming", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .sundayToMonday),
        HolidayRule("Martin Luther King Jr., Wyoming Equality Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Washington's and Lincoln's Birthdays", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11), observance: .sundayToMonday),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .sundayToMonday),
    ])
}
