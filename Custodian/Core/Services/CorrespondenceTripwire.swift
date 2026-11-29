//
//  CorrespondenceTripwire.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Scans incoming correspondence for the letters that quietly kill
//  requests: "still interested" checks, scope-narrowing demands, and
//  administrative-closure warnings. Agencies close backlogged requests
//  when these go unanswered — sometimes on as little as three business
//  days' notice — so filing one into Custodian should raise a flag, not
//  just add a row.
//
//  Pure text classification over decoded text; the workflow service owns
//  what happens on a hit (timeline event + notification).
//

import Foundation

nonisolated enum CorrespondenceTripwire {
    struct Detection: Sendable, Equatable {
        enum Kind: Sendable, Equatable {
            case stillInterested
            case scopeNarrowing
            case closureWarning
        }

        var kind: Kind
        /// The phrase that tripped the wire, for the timeline record.
        var matchedPhrase: String
        /// "…within N days" when the letter states a window.
        var responseDays: Int?

        var title: String {
            switch kind {
            case .stillInterested: "Possible “still interested” letter"
            case .scopeNarrowing: "Possible scope-narrowing demand"
            case .closureWarning: "Possible closure warning"
            }
        }

        var guidance: String {
            var text: String
            switch kind {
            case .stillInterested:
                text = "Agencies administratively close requests when these go unanswered. Reply promptly reaffirming your interest — in writing, keeping a copy."
            case .scopeNarrowing:
                text = "The agency is asking you to narrow or clarify the request. An unanswered scope letter can be treated as abandonment — respond even if only to stand on the original scope."
            case .closureWarning:
                text = "This letter threatens administrative closure. Respond in writing before the stated date to keep the request alive."
            }
            if let days = responseDays {
                text += " The letter appears to give \(days) days to respond."
                if days < 30 {
                    text += " OGIS recommends agencies allow at least 30 working days — a shorter window is worth objecting to on the record."
                }
            }
            return text
        }
    }

    /// Phrase lists are matched case-insensitively against decoded text.
    /// Order matters: a still-interested letter usually also contains
    /// closure language, and the more specific classification should win.
    private static let stillInterestedPhrases = [
        "still interested",
        "remain interested",
        "continued interest",
        "confirm your interest",
        "confirm that you are still",
        "still wish to pursue",
        "reaffirm your interest",
        "interest in the continued processing",
    ]

    private static let scopeNarrowingPhrases = [
        "narrow the scope",
        "narrow your request",
        "clarify your request",
        "clarify the scope",
        "reduce the scope",
        "reformulate your request",
        "modify your request",
    ]

    private static let closureWarningPhrases = [
        "administratively closed",
        "administratively close",
        "will be closed",
        "close your request",
        "closure of your request",
        "consider your request withdrawn",
        "deem your request withdrawn",
        "deemed withdrawn",
        "no further action will be taken",
    ]

    /// Classifies a piece of incoming correspondence. Returns nil for
    /// ordinary mail.
    static func scan(_ text: String) -> Detection? {
        let lowered = text.lowercased()

        let groups: [(Detection.Kind, [String])] = [
            (.stillInterested, stillInterestedPhrases),
            (.scopeNarrowing, scopeNarrowingPhrases),
            (.closureWarning, closureWarningPhrases),
        ]
        for (kind, phrases) in groups {
            if let match = phrases.first(where: { lowered.contains($0) }) {
                return Detection(kind: kind, matchedPhrase: match, responseDays: responseDays(in: lowered))
            }
        }
        return nil
    }

    /// Extracts "within N (business/working/calendar) days" when present.
    private static func responseDays(in lowered: String) -> Int? {
        if let match = lowered.firstMatch(of: /within (\d{1,3}) (?:business |working |calendar )?days/) {
            return Int(match.1)
        }
        let words: [String: Int] = [
            "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30,
            "forty-five": 45, "sixty": 60, "ninety": 90,
        ]
        if let match = lowered.firstMatch(of: /within ([a-z-]+) (?:business |working |calendar )?days/) {
            return words[String(match.1)]
        }
        return nil
    }
}
