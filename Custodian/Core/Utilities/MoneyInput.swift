//
//  MoneyInput.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads a dollar amount the user typed. Strict on purpose: an amount
//  that can't be read whole is rejected rather than read in part, so
//  "1,234.50" is never stored as $1.
//

import Foundation

nonisolated enum MoneyInput {
    /// The amount in `text`, or nil unless the whole text is a
    /// non-negative amount with at most two decimal places. Accepts a
    /// leading currency symbol, the locale's grouping separator in
    /// correct groups of three, and the locale's decimal separator.
    static func amount(from text: String, locale: Locale = .current) -> Decimal? {
        let decimalSeparator = locale.decimalSeparator ?? "."
        let groupingSeparator = locale.groupingSeparator ?? ","

        var cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for symbol in Set(["$", "US$", locale.currencySymbol ?? "$"]) where cleaned.hasPrefix(symbol) {
            cleaned = String(cleaned.dropFirst(symbol.count))
                .trimmingCharacters(in: .whitespaces)
        }

        let parts = cleaned.components(separatedBy: decimalSeparator)
        guard parts.count <= 2 else { return nil }
        let integerPart = parts[0]
        let fractionPart = parts.count == 2 ? parts[1] : ""

        guard fractionPart.count <= 2,
              fractionPart.allSatisfy(\.isASCIIDigit),
              !(integerPart.isEmpty && fractionPart.isEmpty) else { return nil }

        let digits: String
        if integerPart.contains(groupingSeparator) {
            // "1,234,567": a first group of one to three digits, then
            // groups of exactly three.
            let groups = integerPart.components(separatedBy: groupingSeparator)
            guard let first = groups.first,
                  (1...3).contains(first.count),
                  groups.allSatisfy({ $0.allSatisfy(\.isASCIIDigit) }),
                  groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
            digits = groups.joined()
        } else {
            guard integerPart.allSatisfy(\.isASCIIDigit) else { return nil }
            digits = integerPart.isEmpty ? "0" : integerPart
        }

        let normalized = fractionPart.isEmpty ? digits : "\(digits).\(fractionPart)"
        return Decimal(string: normalized, locale: Locale(identifier: "en_US_POSIX"))
    }
}

nonisolated private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
