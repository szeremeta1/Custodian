//
//  NewJerseyHolidayProvider.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  New Jersey State holidays (N.J.S.A. 36:1-1), observed under N.J.A.C.
//  4A:6-2.4(c): a Saturday holiday on the Friday before, a Sunday holiday
//  the Monday after. These are the days State offices close, which is
//  what OPRA's business-day arithmetic needs; counties and towns set their
//  own calendars. Lincoln's Birthday is left out: 36:1-1(d) keeps State
//  offices open on February 12. Sources: Docs/Jurisdictions/NJ.md.
//

import Foundation

nonisolated struct NewJerseyHolidayProvider: HolidayProvider {
    var regionName: String { "New Jersey" }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] {
        // Compute raw holidays for the surrounding years too, because
        // weekend-observation shifts can move a holiday across the year
        // boundary (e.g. New Year's Day on a Saturday → observed Dec 31).
        var all: [Holiday] = []
        for candidateYear in (year - 1)...(year + 1) {
            all.append(contentsOf: rawHolidays(year: candidateYear, calendar: calendar))
        }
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
        addFloating("Martin Luther King Jr. Day",
                    date: nthWeekday(3, weekday: 2, month: 1, year: year, calendar: calendar))
        addFloating("Presidents Day",
                    date: nthWeekday(3, weekday: 2, month: 2, year: year, calendar: calendar))

        if let easter = easterSunday(year: year, calendar: calendar),
           let goodFriday = calendar.date(byAdding: .day, value: -2, to: easter) {
            result.append(Holiday(name: "Good Friday", date: calendar.startOfDay(for: goodFriday)))
        }

        addFloating("Memorial Day",
                    date: lastWeekday(weekday: 2, month: 5, year: year, calendar: calendar))

        // New Jersey observes Juneteenth on the third Friday in June
        // (P.L. 2020, c. 76, effective September 10, 2020) — unlike the
        // federal June 19 observance.
        if year >= 2021 {
            addFloating("Juneteenth",
                        date: nthWeekday(3, weekday: 6, month: 6, year: year, calendar: calendar))
        }

        addFixed("Independence Day", month: 7, day: 4)
        addFloating("Labor Day",
                    date: nthWeekday(1, weekday: 2, month: 9, year: year, calendar: calendar))
        addFloating("Columbus Day",
                    date: nthWeekday(2, weekday: 2, month: 10, year: year, calendar: calendar))

        // General Election Day: the Tuesday after the first Monday in November.
        if let firstMonday = nthWeekday(1, weekday: 2, month: 11, year: year, calendar: calendar),
           let electionDay = calendar.date(byAdding: .day, value: 1, to: firstMonday) {
            result.append(Holiday(name: "Election Day", date: calendar.startOfDay(for: electionDay)))
        }

        addFixed("Veterans Day", month: 11, day: 11)
        addFloating("Thanksgiving Day",
                    date: nthWeekday(4, weekday: 5, month: 11, year: year, calendar: calendar))
        addFixed("Christmas Day", month: 12, day: 25)

        return result
    }
}
