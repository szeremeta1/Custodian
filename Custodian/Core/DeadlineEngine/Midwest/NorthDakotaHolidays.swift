//
//  NorthDakotaHolidays.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  North Dakota legal holidays that close state offices, N.D.C.C. 1-03-01,
//  including Good Friday. Only New Year's Day, Independence Day, Veterans'
//  Day and Christmas move off a weekend (Saturday → Friday, Sunday →
//  Monday; 1-03-02 and 1-03-02.1). Juneteenth, Columbus Day and the day
//  after Thanksgiving are not closures. Offices also close at noon on
//  Christmas Eve (1-03-01.1); a half day isn't a holiday, so it's not
//  listed. Sources and dates: Docs/Jurisdictions/ND.md.
//

import Foundation

nonisolated extension RuleBasedHolidayProvider {
    static var northDakota: RuleBasedHolidayProvider {
        RuleBasedHolidayProvider(regionName: "North Dakota (state)", rules: [
            HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
            HolidayRule("Martin Luther King Day", .nthWeekday(3, weekday: 2, month: 1)),
            HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
            HolidayRule("Good Friday", .goodFriday),
            HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
            HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
            HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
            HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
            HolidayRule("Thanksgiving Day", .thanksgiving),
            HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        ])
    }
}
