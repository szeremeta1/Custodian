//
//  DuplicateRequestGuard.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The duplicate-request rule: two requests are likely the same when they
//  share a receipt or confirmation number, or when they went to the same
//  agency about the same thing (at least two significant words in
//  common in their titles) within a couple
//  of weeks of each other.
//  Pure, so `find_duplicates` and the guard on `create_request` are one
//  rule, tested once.
//

import Foundation

nonisolated enum DuplicateRequestGuard {
    nonisolated struct Candidate: Sendable {
        var key: String
        var title: String
        /// The agency's identity when known, else its name.
        var agencyKey: String
        var confirmationNumber: String
        /// When it was filed, or created if it hasn't been.
        var date: Date

        init(key: String, title: String, agencyKey: String, confirmationNumber: String = "", date: Date) {
            self.key = key
            self.title = title
            self.agencyKey = agencyKey
            self.confirmationNumber = confirmationNumber
            self.date = date
        }
    }

    nonisolated struct Match: Sendable, Equatable {
        var key: String
        var reason: String
        /// Higher is more certain.
        var score: Int
    }

    static let defaultWindowDays = 14

    /// The requests among `existing` that `candidate` likely duplicates,
    /// most certain first. A request never matches itself.
    static func matches(
        for candidate: Candidate,
        among existing: [Candidate],
        windowDays: Int = defaultWindowDays,
        calendar: Calendar = .current
    ) -> [Match] {
        let confirmation = squash(candidate.confirmationNumber)
        let words = significantWords(candidate)
        let agency = candidate.agencyKey.lowercased()

        return existing.compactMap { other -> Match? in
            guard other.key != candidate.key else { return nil }
            let otherConfirmation = squash(other.confirmationNumber)
            if confirmation.count >= 4, confirmation == otherConfirmation {
                return Match(key: other.key, reason: "Same confirmation number (\(other.confirmationNumber)).", score: 1000)
            }
            guard !agency.isEmpty, agency == other.agencyKey.lowercased() else { return nil }
            let gap = abs(calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: candidate.date), to: calendar.startOfDay(for: other.date)
            ).day ?? Int.max)
            guard gap <= windowDays else { return nil }
            let shared = words.intersection(significantWords(other))
            guard shared.count >= 2 else { return nil }
            let sample = shared.sorted().prefix(4).joined(separator: ", ")
            return Match(
                key: other.key,
                reason: "Same agency, \(gap == 0 ? "the same day" : "\(gap) day\(gap == 1 ? "" : "s") apart"), sharing “\(sample)”.",
                score: 100 + shared.count * 10 - gap
            )
        }
        .sorted { $0.score > $1.score }
    }

    private static func significantWords(_ candidate: Candidate) -> Set<String> {
        significantWords(candidate.title)
    }

    // MARK: Significant words

    private static let stopwords: Set<String> = [
        "opra", "foia", "foi", "request", "requests", "records", "record", "public", "police",
        "department", "dept", "township", "borough", "county", "city", "office", "clerk", "the",
        "and", "for", "via", "from", "with", "all", "any", "gov", "com", "org", "net", "www",
        "http", "https", "new", "jersey", "state", "copies", "copy", "re",
    ]

    private static let monthWords: [String: String] = [
        "january": "jan", "february": "feb", "march": "mar", "april": "apr", "june": "jun",
        "july": "jul", "august": "aug", "september": "sep", "sept": "sep", "october": "oct",
        "november": "nov", "december": "dec",
    ]

    /// The words that say what a request is about: lowercased, month names
    /// shortened ("July" and "Jul" agree), without filler like "OPRA" or
    /// "records", bare years, or words under three letters unless they mix
    /// letters and digits ("B7").
    static func significantWords(_ text: String) -> Set<String> {
        let tokens = text.lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map { monthWords[String($0)] ?? String($0) }
        return Set(tokens.filter { word in
            guard !stopwords.contains(word) else { return false }
            if word.range(of: #"^(19|20)\d{2}$"#, options: .regularExpression) != nil { return false }
            let hasDigit = word.contains { $0.isNumber }
            let hasLetter = word.contains { $0.isLetter }
            return word.count >= 3 || (hasDigit && hasLetter)
        })
    }

    private static func squash(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
