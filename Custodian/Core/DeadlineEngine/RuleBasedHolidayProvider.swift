//
//  RuleBasedHolidayProvider.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A holiday calendar described as data. Each state's legal holidays are a
//  list of `HolidayRule`s (a date rule, a weekend-observance policy and the
//  years the holiday applies), so adding a jurisdiction's calendar means
//  writing a table, not a new copy of the year-boundary arithmetic.
//
//  Only list days that close the offices that answer records requests;
//  commemorative days on which offices stay open don't stop the clock.
//

import Foundation

/// How a holiday that falls on a weekend is observed.
nonisolated enum WeekendObservance: Sendable, Hashable {
    /// Saturday → preceding Friday, Sunday → following Monday (the federal
    /// rule, 5 U.S.C. § 6103(b), and most states).
    case nearestWeekday
    /// Sunday → following Monday; a Saturday holiday is not observed on a
    /// weekday.
    case sundayToMonday
    /// Saturday and Sunday both → following Monday.
    case followingMonday
    /// Never moved: a weekend holiday simply falls on the weekend.
    case none
}

/// Which years a holiday applies in.
nonisolated struct HolidayYears: Sendable, Hashable {
    /// First year the holiday applies (inclusive); nil = always has.
    var from: Int?
    /// Last year the holiday applies (inclusive); nil = still does.
    var through: Int?
    /// Applies only every `interval` years counting from `anchor`, e.g.
    /// even-year election days (2, 2000) or Inauguration Day (4, 2025).
    var cycle: Cycle?

    nonisolated struct Cycle: Sendable, Hashable {
        var interval: Int
        var anchor: Int
    }

    static let always = HolidayYears()

    static func from(_ year: Int) -> HolidayYears { HolidayYears(from: year) }
    static func through(_ year: Int) -> HolidayYears { HolidayYears(through: year) }
    static func between(_ first: Int, _ last: Int) -> HolidayYears { HolidayYears(from: first, through: last) }
    static let evenYears = HolidayYears(cycle: Cycle(interval: 2, anchor: 2000))
    static func every(_ interval: Int, from anchor: Int) -> HolidayYears {
        HolidayYears(from: anchor, cycle: Cycle(interval: interval, anchor: anchor))
    }

    func contains(_ year: Int) -> Bool {
        if let from, year < from { return false }
        if let through, year > through { return false }
        if let cycle {
            guard cycle.interval > 0 else { return false }
            let offset = year - cycle.anchor
            return offset % cycle.interval == 0
        }
        return true
    }
}

/// How a holiday's (unshifted) date is found in a given year. Weekdays are
/// Foundation's: 1 = Sunday … 7 = Saturday.
nonisolated indirect enum HolidayDateRule: Sendable, Hashable {
    /// A fixed calendar date, e.g. July 4.
    case fixed(month: Int, day: Int)
    /// The nth weekday of a month, e.g. the third Monday in January.
    case nthWeekday(Int, weekday: Int, month: Int)
    /// The last weekday of a month, e.g. the last Monday in May.
    case lastWeekday(weekday: Int, month: Int)
    /// Days from Western Easter Sunday: Good Friday is -2, Mardi Gras -47.
    case easterOffset(days: Int)
    /// The general election: the Tuesday after the first Monday in November.
    case generalElectionDay
    /// Days from another rule's date, e.g. the day after Thanksgiving is
    /// `.offset(from: .nthWeekday(4, weekday: 5, month: 11), days: 1)`.
    /// The base date is unshifted; observance applies to the result.
    case offset(from: HolidayDateRule, days: Int)
    /// Dates set year by year (a governor's proclamation, a state HR
    /// calendar), as (year, month, day). Years not listed have no date.
    case explicit([HolidayExplicitDate])

    /// Thanksgiving: the fourth Thursday in November.
    static let thanksgiving = HolidayDateRule.nthWeekday(4, weekday: 5, month: 11)
    /// Good Friday.
    static let goodFriday = HolidayDateRule.easterOffset(days: -2)
    /// The day after Thanksgiving.
    static let dayAfterThanksgiving = HolidayDateRule.offset(from: .thanksgiving, days: 1)
}

nonisolated struct HolidayExplicitDate: Sendable, Hashable {
    var year: Int
    var month: Int
    var day: Int
}

/// One holiday in a rule-based calendar.
nonisolated struct HolidayRule: Sendable, Hashable {
    var name: String
    var date: HolidayDateRule
    var observance: WeekendObservance
    var years: HolidayYears
    /// Only observed when the unshifted date falls on one of these weekdays
    /// (1 = Sunday … 7 = Saturday); nil = any day. For holidays such as a
    /// Christmas Eve granted only when it falls on a weekday.
    var onlyOnWeekdays: Set<Int>?

    init(
        _ name: String,
        _ date: HolidayDateRule,
        observance: WeekendObservance = .nearestWeekday,
        years: HolidayYears = .always,
        onlyOnWeekdays: Set<Int>? = nil
    ) {
        self.name = name
        self.date = date
        self.observance = observance
        self.years = years
        self.onlyOnWeekdays = onlyOnWeekdays
    }
}

/// A holiday calendar built from rules. `regionName` must be unique across
/// providers: the business-day cache is keyed by it.
nonisolated struct RuleBasedHolidayProvider: HolidayProvider {
    let regionName: String
    let rules: [HolidayRule]

    init(regionName: String, rules: [HolidayRule]) {
        self.regionName = regionName
        self.rules = rules
    }

    func holidays(observedIn year: Int, calendar: Calendar) -> [Holiday] {
        // Observation can move a holiday across the year boundary (New
        // Year's Day on a Saturday is observed December 31), so work out
        // the neighbouring years too and keep the ones observed in `year`.
        var all: [Holiday] = []
        for candidateYear in (year - 1)...(year + 1) {
            for rule in rules where rule.years.contains(candidateYear) {
                guard let raw = date(for: rule.date, year: candidateYear, calendar: calendar) else { continue }
                if let weekdays = rule.onlyOnWeekdays,
                   !weekdays.contains(calendar.component(.weekday, from: raw)) {
                    continue
                }
                let observed = shift(raw, by: rule.observance, calendar: calendar)
                all.append(Holiday(name: rule.name, date: observed))
            }
        }
        return all
            .filter { calendar.component(.year, from: $0.date) == year }
            .sorted { $0.date < $1.date }
    }

    // MARK: Rule evaluation

    func date(for rule: HolidayDateRule, year: Int, calendar: Calendar) -> Date? {
        switch rule {
        case .fixed(let month, let day):
            return makeDate(year: year, month: month, day: day, calendar: calendar)
        case .nthWeekday(let n, let weekday, let month):
            return nthWeekday(n, weekday: weekday, month: month, year: year, calendar: calendar)
        case .lastWeekday(let weekday, let month):
            return lastWeekday(weekday: weekday, month: month, year: year, calendar: calendar)
        case .easterOffset(let days):
            guard let easter = easterSunday(year: year, calendar: calendar) else { return nil }
            return calendar.date(byAdding: .day, value: days, to: easter).map(calendar.startOfDay(for:))
        case .generalElectionDay:
            guard let firstMonday = nthWeekday(1, weekday: 2, month: 11, year: year, calendar: calendar) else { return nil }
            return calendar.date(byAdding: .day, value: 1, to: firstMonday).map(calendar.startOfDay(for:))
        case .offset(let base, let days):
            guard let baseDate = date(for: base, year: year, calendar: calendar) else { return nil }
            return calendar.date(byAdding: .day, value: days, to: baseDate).map(calendar.startOfDay(for:))
        case .explicit(let dates):
            guard let match = dates.first(where: { $0.year == year }) else { return nil }
            return makeDate(year: match.year, month: match.month, day: match.day, calendar: calendar)
        }
    }

    private func shift(_ date: Date, by observance: WeekendObservance, calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: date)
        let days: Int
        switch (observance, weekday) {
        case (.nearestWeekday, 7): days = -1
        case (.nearestWeekday, 1), (.sundayToMonday, 1), (.followingMonday, 1): days = 1
        case (.followingMonday, 7): days = 2
        default: days = 0
        }
        guard days != 0, let shifted = calendar.date(byAdding: .day, value: days, to: date) else {
            return calendar.startOfDay(for: date)
        }
        return calendar.startOfDay(for: shifted)
    }
}
