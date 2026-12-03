//
//  TextPattern.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Regular-expression matches over a Swift string, with ranges that index
//  the string itself. The readers that look for dates, day counts and
//  citations in running text share it.
//

import Foundation

nonisolated enum TextPattern {
    struct Match: Sendable {
        /// Where the whole match is in the text.
        var range: Range<String.Index>
        /// The capture groups in order; nil for a group that took no part.
        var groups: [Substring?]
    }

    /// Every match of `pattern` in `text`, in order, ignoring case. A
    /// pattern that doesn't compile matches nothing.
    static func matches(_ pattern: String, in text: String) -> [Match] {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let whole = NSRange(text.startIndex..., in: text)
        return expression.matches(in: text, range: whole).compactMap { result in
            guard let range = Range(result.range, in: text) else { return nil }
            var groups: [Substring?] = []
            for index in 1..<max(result.numberOfRanges, 1) {
                groups.append(Range(result.range(at: index), in: text).map { text[$0] })
            }
            return Match(range: range, groups: groups)
        }
    }

    /// Capture group `index` (counted from 1) of a match, when it matched.
    static func group(_ index: Int, of match: Match) -> Substring? {
        guard index >= 1, index <= match.groups.count else { return nil }
        return match.groups[index - 1]
    }
}
