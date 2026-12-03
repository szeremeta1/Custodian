//
//  AgencyClosures.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Days one agency's offices are closed that its law's holiday calendar
//  doesn't know about: a township shut on the Friday after Thanksgiving,
//  a county holiday, a snow day the clerk mentions in a reply. They are
//  data on the agency (`Agency.closedDays`), one day per line:
//
//      2026-11-27 Day after Thanksgiving
//      2026-12-24
//
//  The deadline engine leaves them out of that agency's business days,
//  on top of the law's own calendar. Pure value types, like the rest of
//  the deadline engine.
//

import Foundation

/// One agency's own closed days, parsed from `Agency.closedDays`.
nonisolated struct AgencyClosures: Sendable, Hashable {
    struct Day: Sendable, Hashable, Comparable {
        var year: Int
        var month: Int
        var day: Int
        var name: String

        /// The day as the text form writes it, "2026-11-27".
        var isoDay: String { String(format: "%04d-%02d-%02d", year, month, day) }

        static func < (lhs: Day, rhs: Day) -> Bool {
            (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
        }
    }

    /// In date order, each day once.
    var days: [Day]

    static let none = AgencyClosures(days: [])

    var isEmpty: Bool { days.isEmpty }

    init(days: [Day]) {
        // A day listed twice is one day; it keeps the first name given.
        var byDay: [String: Day] = [:]
        for day in days {
            if let existing = byDay[day.isoDay], !existing.name.isEmpty { continue }
            byDay[day.isoDay] = day
        }
        self.days = byDay.values.sorted()
    }

    /// Reads the text form: one day per line (or separated by commas or
    /// semicolons), each `YYYY-MM-DD` with an optional name after it.
    /// Lines that don't start with a real date are ignored here;
    /// `unreadableLines` reports them.
    init(text: String) {
        self.init(days: Self.entries(in: text).compactMap(Self.day(from:)))
    }

    /// The lines of `text` that aren't a date Custodian can read, for an
    /// error message. Empty when the whole text is understood.
    static func unreadableLines(in text: String) -> [String] {
        entries(in: text).filter { day(from: $0) == nil }
    }

    /// The text form of these days: what `init(text:)` reads back.
    var text: String {
        days.map { $0.name.isEmpty ? $0.isoDay : "\($0.isoDay) \($0.name)" }.joined(separator: "\n")
    }

    /// The closed days as holidays in `calendar`, for one year.
    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] {
        days.filter { $0.year == year }.compactMap { day in
            calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)).map {
                Holiday(name: day.name.isEmpty ? "Office closed" : day.name, date: calendar.startOfDay(for: $0))
            }
        }
    }

    private static func entries(in text: String) -> [String] {
        text.split(whereSeparator: { $0.isNewline || $0 == "," || $0 == ";" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func day(from entry: String) -> Day? {
        let stamp = entry.prefix(10)
        let parts = stamp.split(separator: "-")
        guard stamp.count == 10, parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) else { return nil }
        // A real calendar date: February 30 is refused, not rolled over.
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let components = DateComponents(year: year, month: month, day: day)
        guard components.isValidDate(in: gregorian) else { return nil }
        let rest = entry.dropFirst(10)
        guard rest.isEmpty || rest.first?.isWhitespace == true || rest.first == ":" else { return nil }
        let name = rest.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ":-–")))
        return Day(year: year, month: month, day: day, name: name)
    }
}

/// A law's holiday calendar plus one agency's own closed days.
nonisolated struct AgencyHolidayProvider: HolidayProvider {
    let base: any HolidayProvider
    let closures: AgencyClosures

    /// Unique per calendar and set of closed days: the business-day cache
    /// is keyed by it.
    var regionName: String {
        base.regionName + " + closed " + closures.days.map(\.isoDay).joined(separator: ",")
    }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] {
        let own = closures.holidays(observedIn: year, calendar: calendar)
        guard !own.isEmpty else { return base.holidays(observedIn: year, calendar: calendar) }
        return (base.holidays(observedIn: year, calendar: calendar) + own).sorted { $0.date < $1.date }
    }
}

nonisolated extension HolidayProvider {
    /// This calendar with an agency's own closed days added. Returns the
    /// calendar itself when there are none.
    func adding(_ closures: AgencyClosures) -> any HolidayProvider {
        closures.isEmpty ? self : AgencyHolidayProvider(base: self, closures: closures)
    }
}
