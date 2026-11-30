//
//  AgencyMatcher.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Recognises one agency under different spellings: "NJDOT" and "NJ Dept
//  of Transportation", "Twp. of Example" and "Township of Example". Used
//  to match imported agency names to agencies already in the library and
//  to merge near-duplicates within one sheet. Pure and deterministic.
//

import Foundation

nonisolated struct AgencyMatch: Sendable, Equatable {
    /// Index into the candidate list the matcher was built with.
    var index: Int
    /// 0…1. ≥ `AgencyMatcher.automatic` is used without asking;
    /// ≥ `AgencyMatcher.suggestion` is offered as a merge.
    var confidence: Double
    /// Plain-English reason shown beside the suggestion.
    var reason: String
}

nonisolated struct AgencyMatcher: Sendable {
    static let automatic = 0.85
    static let suggestion = 0.72

    private struct Candidate: Sendable {
        var name: String
        var key: String
        var compact: String
        var acronyms: Set<String>
        var bigrams: [String: Int]
    }

    private let candidates: [Candidate]

    init(names: [String]) {
        candidates = names.map { name in
            let tokens = Self.tokens(name)
            let key = Self.key(tokens)
            return Candidate(
                name: name,
                key: key,
                compact: Self.compact(name),
                acronyms: Self.acronyms(tokens),
                bigrams: Self.bigrams(key)
            )
        }
    }

    /// The best candidate for `name`, if any reaches `suggestion`.
    func bestMatch(for name: String) -> AgencyMatch? {
        let tokens = Self.tokens(name)
        let key = Self.key(tokens)
        guard !key.isEmpty else { return nil }
        let compact = Self.compact(name)
        let acronyms = Self.acronyms(tokens)
        let grams = Self.bigrams(key)

        var best: AgencyMatch?
        for (index, candidate) in candidates.enumerated() {
            let match: AgencyMatch
            if candidate.key == key {
                match = AgencyMatch(index: index, confidence: 1, reason: "Same name")
            } else if (compact.count >= 3 && candidate.acronyms.contains(compact))
                        || (candidate.compact.count >= 3 && acronyms.contains(candidate.compact)) {
                match = AgencyMatch(index: index, confidence: 0.9, reason: "Abbreviation of the same name")
            } else {
                let score = Self.dice(grams, candidate.bigrams)
                guard score >= Self.suggestion else { continue }
                match = AgencyMatch(
                    index: index,
                    confidence: score,
                    reason: score >= Self.automatic ? "Nearly the same name" : "Similar name"
                )
            }
            if match.confidence > (best?.confidence ?? 0) { best = match }
        }
        return best
    }

    /// Groups names that are the same agency (at `automatic` confidence or
    /// better). Each group lists indexes into `names`, first one first.
    static func clusters(_ names: [String], threshold: Double = automatic) -> [[Int]] {
        var groups: [[Int]] = []
        var representatives: [String] = []
        for (index, name) in names.enumerated() {
            let matcher = AgencyMatcher(names: representatives)
            if let match = matcher.bestMatch(for: name), match.confidence >= threshold {
                groups[match.index].append(index)
            } else {
                groups.append([index])
                representatives.append(name)
            }
        }
        return groups
    }

    // MARK: Normalization

    private static let expansions: [String: [String]] = [
        "dept": ["department"], "dep't": ["department"], "dpt": ["department"],
        "twp": ["township"], "boro": ["borough"], "bor": ["borough"],
        "nj": ["new", "jersey"], "ny": ["new", "york"], "pa": ["pennsylvania"], "us": ["united", "states"],
        "usa": ["united", "states"], "uk": ["united", "kingdom"],
        "pd": ["police", "department"], "bd": ["board"], "brd": ["board"], "comm": ["commission"],
        "cmte": ["committee"], "ofc": ["office"], "admin": ["administration"], "dist": ["district"],
        "sch": ["school"], "auth": ["authority"], "div": ["division"], "govt": ["government"],
        "gov": ["government"], "natl": ["national"], "intl": ["international"], "assn": ["association"],
        "ctr": ["center"], "centre": ["center"], "hosp": ["hospital"], "univ": ["university"],
        "&": ["and"], "mt": ["mount"], "ft": ["fort"],
    ]

    private static let stopwords: Set<String> = ["the", "of", "and", "for", "a", "an", "in", "on", "at", "to"]

    /// Lowercase words, abbreviations expanded, punctuation gone.
    static func tokens(_ name: String) -> [String] {
        let lowered = name.lowercased()
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "’", with: "'")
            // Dotted initials are one word: "N.J." is "nj".
            .replacing(/\b(?:[a-z]\.){2,}/) { $0.output.replacingOccurrences(of: ".", with: "") }
        let raw = lowered.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        var result: [String] = []
        for word in raw {
            let trimmed = word.trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            guard !trimmed.isEmpty else { continue }
            result.append(contentsOf: expansions[trimmed] ?? [trimmed])
        }
        return result
    }

    /// The comparison key: significant words, in order.
    private static func key(_ tokens: [String]) -> String {
        tokens.filter { !stopwords.contains($0) }.joined(separator: " ")
    }

    /// The name as one lowercase run of letters and digits ("njdot").
    private static func compact(_ name: String) -> String {
        String(name.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }

    /// Initials with and without small words, and with the state name
    /// kept as its postal code ("New Jersey Department of Transportation"
    /// → njdot, njdt).
    private static func acronyms(_ tokens: [String]) -> Set<String> {
        guard tokens.count >= 2 else { return [] }
        var result: Set<String> = []
        let all = tokens.compactMap(\.first).map(String.init).joined()
        let significant = tokens.filter { !stopwords.contains($0) }.compactMap(\.first).map(String.init).joined()
        result.insert(all)
        result.insert(significant)
        // "Department of Transportation" alone, after a state prefix.
        if tokens.count > 3, tokens.starts(with: ["new", "jersey"]) || tokens.starts(with: ["new", "york"]) || tokens.starts(with: ["united", "states"]) {
            let rest = Array(tokens.dropFirst(2))
            result.insert(rest.compactMap(\.first).map(String.init).joined())
            result.insert(rest.filter { !stopwords.contains($0) }.compactMap(\.first).map(String.init).joined())
        }
        return result.filter { $0.count >= 2 }
    }

    private static func bigrams(_ text: String) -> [String: Int] {
        let characters = Array(text)
        guard characters.count >= 2 else { return text.isEmpty ? [:] : [text: 1] }
        var result: [String: Int] = [:]
        for index in 0..<(characters.count - 1) {
            result[String(characters[index...index + 1]), default: 0] += 1
        }
        return result
    }

    /// Sørensen–Dice over character bigrams (multiset).
    private static func dice(_ a: [String: Int], _ b: [String: Int]) -> Double {
        let total = a.values.reduce(0, +) + b.values.reduce(0, +)
        guard total > 0 else { return 0 }
        var shared = 0
        for (gram, count) in a { shared += min(count, b[gram] ?? 0) }
        return Double(2 * shared) / Double(total)
    }
}
