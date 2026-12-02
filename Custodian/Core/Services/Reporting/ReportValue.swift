//
//  ReportValue.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One cell of a report: typed, so the screen formats it for the user's
//  locale, the spreadsheet gets plain machine-readable numbers, and
//  sorting compares numbers as numbers and dates as dates.
//

import Foundation

nonisolated enum ReportValue: Sendable, Hashable {
    case text(String)
    case count(Int)
    /// Days, possibly fractional (a median or an average); nil shows "—".
    case days(Double?)
    /// A fraction from 0 to 1; nil when there was nothing to measure.
    case percent(Double?)
    case money(Decimal)
    case date(Date?)
    case flag(Bool)

    /// What the screen and the PDF show.
    var displayText: String {
        switch self {
        case .text(let text):
            return text
        case .count(let count):
            return count.formatted()
        case .days(let days):
            guard let days else { return "—" }
            return days == days.rounded()
                ? Int(days).formatted()
                : days.formatted(.number.precision(.fractionLength(1)))
        case .percent(let fraction):
            guard let fraction else { return "—" }
            return fraction.formatted(.percent.precision(.fractionLength(0)))
        case .money(let amount):
            return ReportFormat.money(amount)
        case .date(let date):
            return date.map(ReportFormat.date) ?? "—"
        case .flag(let flag):
            return flag ? "Yes" : "No"
        }
    }

    /// What a spreadsheet gets: plain numbers, ISO dates, no symbols.
    func csvText(calendar: Calendar = .current) -> String {
        switch self {
        case .text(let text):
            // Names and titles come from agencies and imports: one that
            // starts with "=" or "@" must not run as a formula.
            return ExportService.spreadsheetSafe(text)
        case .count(let count):
            return String(count)
        case .days(let days):
            return days.map(ReportCSV.oneDecimal) ?? ""
        case .percent(let fraction):
            return fraction.map { ReportCSV.oneDecimal($0 * 100) } ?? ""
        case .money(let amount):
            return ReportCSV.money(amount)
        case .date(let date):
            return date.map { ReportCSV.date($0, calendar: calendar) } ?? ""
        case .flag(let flag):
            return flag ? "Yes" : "No"
        }
    }

    /// The number behind the value, for charts; nil for text and blanks.
    var number: Double? {
        switch self {
        case .count(let count): Double(count)
        case .days(let days): days
        case .percent(let fraction): fraction
        case .money(let amount): NSDecimalNumber(decimal: amount).doubleValue
        case .flag(let flag): flag ? 1 : 0
        case .date(let date): date?.timeIntervalSinceReferenceDate
        case .text: nil
        }
    }

    var isNumeric: Bool {
        switch self {
        case .text: false
        default: true
        }
    }

    /// Orders two values of a column. Blanks sort after everything else
    /// in either direction, so they never lead a sorted report.
    static func ascending(_ lhs: ReportValue, _ rhs: ReportValue) -> ComparisonResult {
        switch (lhs, rhs) {
        case (.text(let left), .text(let right)):
            return left.localizedStandardCompare(right)
        case (.money(let left), .money(let right)):
            return left == right ? .orderedSame : (left < right ? .orderedAscending : .orderedDescending)
        default:
            switch (lhs.number, rhs.number) {
            case (nil, nil): return .orderedSame
            case (nil, _): return .orderedDescending
            case (_, nil): return .orderedAscending
            case (let left?, let right?):
                return left == right ? .orderedSame : (left < right ? .orderedAscending : .orderedDescending)
            }
        }
    }

    var isBlank: Bool {
        switch self {
        case .days(nil), .percent(nil), .date(nil): true
        case .text(let text): text.isEmpty
        default: false
        }
    }
}

/// How a column's values look and line up.
nonisolated enum ReportValueKind: String, Codable, Sendable {
    case text
    case count
    case days
    case percent
    case money
    case date
    case flag

    var isNumeric: Bool { self != .text && self != .date }
}

/// Locale-aware text for report values, usable off the main actor (the
/// shared formatters are main-actor bound). Matches what the rest of the
/// app shows: US dollars, medium dates.
nonisolated enum ReportFormat {
    static func money(_ amount: Decimal) -> String {
        amount.formatted(.currency(code: "USD"))
    }

    static func date(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .omitted)
    }

    static func month(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).year())
    }
}
