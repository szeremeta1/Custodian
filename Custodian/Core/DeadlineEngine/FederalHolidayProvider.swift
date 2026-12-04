//
//  FederalHolidayProvider.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The 11 federal legal public holidays (5 U.S.C. § 6103), the days that
//  pause FOIA's 20-working-day clock. Observation follows OPM's in-lieu-of
//  rules: Saturday → preceding Friday, Sunday → following Monday.
//
//  Also closed: the days an executive order shut executive departments
//  and agencies (December 24 and 26, 2025), kept as a table in
//  PublishedHolidayTables because no rule predicts them.
//
//  Deliberately absent: Inauguration Day (Jan 20 every fourth year) — it
//  is a holiday only for federal employees in the Washington, DC area,
//  the app has no per-locality holiday concept, and omitting it at most
//  makes a computed deadline one day conservative once every four years.
//  Note the contrast with New Jersey: the federal Juneteenth is June 19
//  itself, not NJ's third-Friday-in-June observance, and there is no
//  federal Good Friday or Election Day.
//

import Foundation

nonisolated struct FederalHolidayProvider: HolidayProvider {
    var regionName: String { "United States (federal)" }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] {
        // Observation shifts can cross the year boundary (New Year's Day
        // on a Saturday is observed December 31 of the prior year), so
        // compute the surrounding years and filter.
        var all: [Holiday] = []
        for candidateYear in (year - 1)...(year + 1) {
            all.append(contentsOf: rawHolidays(year: candidateYear, calendar: calendar))
        }
        // Days the whole executive branch was closed by executive order:
        // not legal public holidays, but no FOIA office was working.
        all.append(contentsOf: PublishedHolidayTables.holidays(
            PublishedHolidayTables.federalExecutiveOrderClosures, observedIn: year, calendar: calendar
        ))
        return all
            .filter { calendar.component(.year, from: $0.date) == year }
            .sorted { $0.date < $1.date }
    }

    private func rawHolidays(year: Int, calendar: Calendar) -> [Holiday] {
        var result: [Holiday] = []

        func addFixed(_ name: String, month: Int, day: Int) {
            guard let date = makeDate(year: year, month: month, day: day, calendar: calendar) else { return }
            result.append(Holiday(name: name, date: observedDate(for: date, calendar: calendar)))
        }

        func addFloating(_ name: String, date: Date?) {
            guard let date else { return }
            result.append(Holiday(name: name, date: date))
        }

        addFixed("New Year's Day", month: 1, day: 1)
        addFloating("Birthday of Martin Luther King, Jr.",
                    date: nthWeekday(3, weekday: 2, month: 1, year: year, calendar: calendar))
        addFloating("Washington's Birthday",
                    date: nthWeekday(3, weekday: 2, month: 2, year: year, calendar: calendar))
        addFloating("Memorial Day",
                    date: lastWeekday(weekday: 2, month: 5, year: year, calendar: calendar))

        // Federal since 2021 (Juneteenth National Independence Day Act) —
        // observed on June 19 itself, unlike New Jersey's third Friday.
        if year >= 2021 {
            addFixed("Juneteenth National Independence Day", month: 6, day: 19)
        }

        addFixed("Independence Day", month: 7, day: 4)
        addFloating("Labor Day",
                    date: nthWeekday(1, weekday: 2, month: 9, year: year, calendar: calendar))
        addFloating("Columbus Day",
                    date: nthWeekday(2, weekday: 2, month: 10, year: year, calendar: calendar))
        addFixed("Veterans Day", month: 11, day: 11)
        addFloating("Thanksgiving Day",
                    date: nthWeekday(4, weekday: 5, month: 11, year: year, calendar: calendar))
        addFixed("Christmas Day", month: 12, day: 25)

        return result
    }
}
