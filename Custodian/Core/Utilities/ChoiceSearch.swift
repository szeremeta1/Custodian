//
//  ChoiceSearch.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Type-to-filter matching for pickers that choose from a long list
//  (agencies, requests, laws). Pure: one implementation, used by every
//  searchable picker, so "what matches" never differs between screens.
//

import Foundation

nonisolated enum ChoiceSearch {
    /// How well a choice matches; lower sorts first.
    enum Rank: Int, Comparable, Sendable {
        /// The title starts with what was typed.
        case titlePrefix
        /// Every typed word starts a word of the title, or the typed text
        /// is the title's initials ("fbi", "njdep").
        case wordPrefix
        /// Every typed word appears somewhere in the title.
        case titleContains
        /// Matched only through the subtitle or keywords.
        case extras

        static func < (lhs: Rank, rhs: Rank) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    /// Words left out of initials, so "DOJ" finds "Department of Justice".
    private static let initialStopWords: Set<String> = ["of", "the", "and", "for", "on", "in", "to"]

    /// Lowercased, with accents removed: "Peña" matches "pena".
    static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// The typed text as separate words.
    static func tokens(_ query: String) -> [String] {
        folded(query).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    /// The rank of one choice for a query, or nil when it doesn't match.
    /// Every typed word has to be found; the order typed doesn't matter.
    static func rank(query: String, title: String, extras: [String] = []) -> Rank? {
        let tokens = tokens(query)
        guard !tokens.isEmpty else { return .titlePrefix }

        let foldedTitle = folded(title)
        let titleWords = words(foldedTitle)

        if foldedTitle.hasPrefix(tokens.joined(separator: " ")) { return .titlePrefix }
        if tokens.allSatisfy({ token in titleWords.contains { $0.hasPrefix(token) } }) { return .wordPrefix }
        if tokens.count == 1, tokens[0].count > 1, matchesInitials(tokens[0], words: titleWords) { return .wordPrefix }
        if tokens.allSatisfy(foldedTitle.contains) { return .titleContains }

        let everything = ([title] + extras).map(folded).joined(separator: "\n")
        return tokens.allSatisfy(everything.contains) ? .extras : nil
    }

    /// The items that match, best first. Items of equal rank keep the
    /// order they came in, so an alphabetical list stays alphabetical.
    static func ranked<Item>(
        _ items: [Item],
        query: String,
        title: (Item) -> String,
        extras: (Item) -> [String] = { _ in [] }
    ) -> [Item] {
        guard !tokens(query).isEmpty else { return items }
        let scored: [(offset: Int, rank: Rank, item: Item)] = items.enumerated().compactMap { offset, item in
            guard let rank = rank(query: query, title: title(item), extras: extras(item)) else { return nil }
            return (offset, rank, item)
        }
        return scored
            .sorted { ($0.rank, $0.offset) < ($1.rank, $1.offset) }
            .map(\.item)
    }

    private static func words(_ foldedText: String) -> [String] {
        foldedText.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func matchesInitials(_ token: String, words: [String]) -> Bool {
        let all = String(words.compactMap(\.first))
        let significant = String(words.filter { !initialStopWords.contains($0) }.compactMap(\.first))
        if all.hasPrefix(token) || significant.hasPrefix(token) { return true }
        // Three letters or more may sit inside the initials, so "doj"
        // finds "U.S. Department of Justice".
        return token.count >= 3 && (all.contains(token) || significant.contains(token))
    }
}
