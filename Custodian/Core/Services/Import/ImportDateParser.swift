//
//  ImportDateParser.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads the dates people type into spreadsheets. Unambiguous formats
//  only: a day-first string like 12/3/2026 would be misread by US-first
//  parsing, so day-first numeric dates are deliberately unsupported.
//  Nonisolated, so import planning can run off the main actor.
//

import Foundation

nonisolated enum ImportDateParser {
    private static let dateFormats = [
        "yyyy-MM-dd", "yyyy/MM/dd", "yyyy.MM.dd", "M/d/yyyy", "M/d/yy", "MM/dd/yyyy", "M-d-yyyy", "MM-dd-yyyy",
        "MMM d, yyyy", "MMMM d, yyyy", "MMM d yyyy", "MMMM d yyyy", "d MMM yyyy", "d MMMM yyyy", "MMM. d, yyyy",
        "EEEE, MMMM d, yyyy", "EEE, MMM d, yyyy", "yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss", "M/d/yyyy h:mm a",
        "M/d/yyyy H:mm",
    ]

    /// One formatter per format, built once: a large sheet parses
    /// thousands of dates. `nonisolated(unsafe)` because DateFormatter
    /// isn't Sendable, but these are configured once here and only ever
    /// used to parse, which DateFormatter does thread-safely (macOS 10.9+).
    nonisolated(unsafe) private static let formatters: [DateFormatter] = dateFormats.map { format in
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter
    }

    /// Spreadsheets and other apps often write a plain date as UTC
    /// midnight ("2026-07-04T00:00:00Z"). Taken as an instant, that is the
    /// evening of July 3 in New Jersey, which would file the request a day
    /// early and shift its deadline. A UTC-midnight timestamp is read as
    /// the calendar date it names, at local midnight; any other time is a
    /// real moment and is kept as is.
    private static func calendarDateIfUTCMidnight(_ date: Date) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute, .second, .nanosecond], from: date)
        guard parts.hour == 0, parts.minute == 0, parts.second == 0, (parts.nanosecond ?? 0) == 0 else { return date }
        return Calendar.current.date(from: DateComponents(year: parts.year, month: parts.month, day: parts.day)) ?? date
    }

    static func parse(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let iso = try? Date(trimmed, strategy: .iso8601) {
            return calendarDateIfUTCMidnight(iso)
        }
        for formatter in formatters {
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }
}
