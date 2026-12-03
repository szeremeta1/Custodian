//
//  ExemptionFinder.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Which of a law's exemptions a letter cites. Agencies name an exemption
//  three ways, and a catalog entry is found by whichever its law uses:
//  the subsection ("(b)(6)", "Exemption 6"), a citation only that entry
//  carries ("N.J.S.A. 47:1A-10"), or its name ("advisory, consultative,
//  or deliberative"). Pure text matching over a provider's own catalog,
//  so a new law needs no code here.
//

import Foundation

nonisolated enum ExemptionFinder {
    /// The catalog entries `text` cites, in catalog order, each once.
    static func cited(in text: String, catalog: [ExemptionDescriptor]) -> [ExemptionDescriptor] {
        guard !catalog.isEmpty, !text.isEmpty else { return [] }
        let sample = String(text.prefix(60_000)).lowercased()
        // "(b) (6)" and "(b)(6)" are the same citation.
        let compact = sample.filter { !$0.isWhitespace }
        let numbers = exemptionNumbers(in: sample)
        let citations = citationForm(sample)
        let words = " " + wordForm(sample) + " "
        let citationUse = Dictionary(grouping: catalog) { citationForm(primaryCitation($0.citation)) }
            .mapValues(\.count)

        return catalog.filter { descriptor in
            if let subsection = subsection(of: descriptor) {
                // An entry known by its subsection is matched only by it:
                // its name ("law-enforcement records") is too ordinary a
                // phrase to count as a citation.
                return compact.contains(subsection.token) || numbers.contains(subsection.number)
            }
            let citation = citationForm(primaryCitation(descriptor.citation))
            if citationUse[citation] == 1, cites(citation, in: citations) { return true }
            return namePhrases(descriptor.name).contains { words.contains(" " + $0) }
        }
    }

    // MARK: Subsections

    /// The subsection an entry's name opens with: "(b)(5) Deliberative
    /// process" gives the token "(b)(5)" and the number 5.
    private static func subsection(of descriptor: ExemptionDescriptor) -> (token: String, number: Int)? {
        guard let match = TextPattern.matches(#"^\(([a-z])\)\((\d{1,2})\)"#, in: descriptor.name).first,
              let digits = TextPattern.group(2, of: match),
              let number = Int(digits) else { return nil }
        return (descriptor.name[match.range].lowercased(), number)
    }

    /// The numbers that follow "Exemption" or "Exemptions" in the text:
    /// "Exemptions 6 and 7(C)" gives 6 and 7.
    private static func exemptionNumbers(in text: String) -> Set<Int> {
        var numbers: Set<Int> = []
        for match in TextPattern.matches(#"\bexemptions?\b"#, in: text) {
            let window = text[match.range.upperBound...].prefix(60)
            for raw in window.split(whereSeparator: \.isWhitespace) {
                let endsSentence = raw.hasSuffix(".") || raw.hasSuffix(";")
                let token = raw.trimmingCharacters(in: CharacterSet(charactersIn: ",;.:"))
                if token == "and" || token == "or" || token == "&" { continue }
                guard let numbered = TextPattern.matches(#"^\(?(?:b\)?\(?)?(\d{1,2})\)?(?:\(?[a-f]\)?)?$"#, in: token).first,
                      let digits = TextPattern.group(1, of: numbered),
                      let number = Int(digits) else { break }
                numbers.insert(number)
                if endsSentence { break }
            }
        }
        return numbers
    }

    // MARK: Citations

    /// A citation up to its first comma: "N.J.S.A. 47:1A-1.1, as amended
    /// by P.L. 2024, c. 16" is cited as "N.J.S.A. 47:1A-1.1".
    private static func primaryCitation(_ citation: String) -> String {
        String(citation.split(separator: ",").first ?? "")
    }

    /// Text as citations are compared: lower case, no section sign, single
    /// spaces.
    private static func citationForm(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "§", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }

    /// Whether `text` cites `citation` itself, not a longer one that
    /// starts the same way ("47:1A-1" inside "47:1A-1.1") and not the act
    /// as a whole ("47:1A-1 et seq.").
    private static func cites(_ citation: String, in text: String) -> Bool {
        guard citation.count >= 6 else { return false }
        var remaining = text.startIndex..<text.endIndex
        while let found = text.range(of: citation, range: remaining) {
            if endsCitation(text[found.upperBound...]) { return true }
            remaining = found.upperBound..<text.endIndex
        }
        return false
    }

    private static func endsCitation(_ rest: Substring) -> Bool {
        guard let next = rest.first else { return true }
        if rest.drop(while: { $0 == "," || $0 == " " }).hasPrefix("et seq") { return false }
        if next == " " || next == "," || next == ";" || next == ")" { return true }
        if next == "." {
            return rest.dropFirst().first.map { $0 == " " } ?? true
        }
        return false
    }

    // MARK: Names

    private static let fillerWords: Set<String> = ["a", "an", "and", "as", "for", "in", "of", "or", "the", "to"]

    /// Text as names are compared: lower-case words, no punctuation, no
    /// filler words, so "advisory, consultative, or deliberative" and
    /// "advisory, consultative and deliberative" read the same.
    private static func wordForm(_ text: String) -> String {
        text.lowercased()
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .filter { !fillerWords.contains(String($0)) }
            .joined(separator: " ")
    }

    /// The phrases that stand for a name: each side of a slash, when it
    /// is at least two words ("Attorney-client privilege / work product").
    private static func namePhrases(_ name: String) -> [String] {
        name.split(separator: "/")
            .map { wordForm(String($0)) }
            .filter { $0.split(separator: " ").count >= 2 }
    }
}

nonisolated extension PublicRecordsLaw {
    /// The exemptions from this law's catalog that `text` cites.
    func exemptionsCited(in text: String) -> [ExemptionDescriptor] {
        ExemptionFinder.cited(in: text, catalog: exemptionCatalog)
    }
}
