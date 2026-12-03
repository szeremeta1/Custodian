//
//  ReplyDateFinder.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Finds the calendar dates written in a letter: "March 24, 2027",
//  "Sept. 3rd, 2027", "4 March 2027", "3/15/2027", "2027-06-30". Only
//  full dates with a year count, so "next Friday" or a statute number is
//  never read as one. Numeric dates are read month first, as agencies in
//  the United States write them.
//

import Foundation

nonisolated enum ReplyDateFinder {
    struct Found: Sendable, Equatable {
        /// The start of that day in the calendar given.
        var date: Date
        /// Where the date is written in the text.
        var range: Range<String.Index>
    }

    private static let months =
        "jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?"

    private static let monthNumbers: [String: Int] = [
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
    ]

    /// Every full date in `text`, in the order written.
    static func dates(in text: String, calendar: Calendar) -> [Found] {
        var found: [Found] = []

        func add(_ match: TextPattern.Match, year: Int?, month: Int?, day: Int?) {
            guard let year, let month, let day,
                  let date = validDate(year: year, month: month, day: day, calendar: calendar) else { return }
            // A date already read by an earlier pattern isn't read twice.
            guard !found.contains(where: { $0.range.overlaps(match.range) }) else { return }
            found.append(Found(date: date, range: match.range))
        }
        func number(_ index: Int, of match: TextPattern.Match) -> Int? {
            TextPattern.group(index, of: match).flatMap { Int($0) }
        }
        func month(_ index: Int, of match: TextPattern.Match) -> Int? {
            TextPattern.group(index, of: match).flatMap { monthNumbers[String($0.prefix(3)).lowercased()] }
        }

        // March 24, 2027 · Sept. 3rd, 2027
        for match in TextPattern.matches(#"\b(\#(months))\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})\b"#, in: text) {
            add(match, year: number(3, of: match), month: month(1, of: match), day: number(2, of: match))
        }
        // 4 March 2027
        for match in TextPattern.matches(#"\b(\d{1,2})(?:st|nd|rd|th)?\s+(\#(months))\.?,?\s+(\d{4})\b"#, in: text) {
            add(match, year: number(3, of: match), month: month(2, of: match), day: number(1, of: match))
        }
        // 2027-06-30
        for match in TextPattern.matches(#"(?<![\d/-])(\d{4})-(\d{1,2})-(\d{1,2})(?![\d/-])"#, in: text) {
            add(match, year: number(1, of: match), month: number(2, of: match), day: number(3, of: match))
        }
        // 3/15/2027 · 03-15-27
        for match in TextPattern.matches(#"(?<![\d/-])(\d{1,2})[/-](\d{1,2})[/-](\d{4}|\d{2})(?![\d/-])"#, in: text) {
            let year = number(3, of: match).map { $0 < 100 ? 2000 + $0 : $0 }
            add(match, year: year, month: number(1, of: match), day: number(2, of: match))
        }

        return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    /// The start of the day, or nil for a day that doesn't exist
    /// (February 31) or a year no letter would carry.
    private static func validDate(year: Int, month: Int, day: Int, calendar: Calendar) -> Date? {
        guard (1900...2200).contains(year), (1...12).contains(month), (1...31).contains(day),
              let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else { return nil }
        let written = calendar.dateComponents([.year, .month, .day], from: date)
        return written.year == year && written.month == month && written.day == day ? date : nil
    }
}
