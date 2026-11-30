//
//  ReferenceNumbering.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A request's reference number is the user's own short name for it
//  ("R-042", "2026-17", "PD-9"), separate from the number an agency
//  gives it. Numbers are unique, compared without regard to case. New
//  requests continue the library's own sequence: the most used prefix,
//  its highest number plus one, at the widest width that prefix has been
//  written with. A library that uses no numbers gets none.
//  Pure, so the editor, assistants and the workflow agree.
//

import Foundation

nonisolated enum ReferenceNumbering {
    /// A reference number split into its prefix ("R-") and its trailing
    /// number (42, written with `width` digits).
    struct Parts: Equatable, Sendable {
        var prefix: String
        var number: Int
        var width: Int
    }

    /// "R-042" → ("R-", 42, 3). Nil when the value doesn't end in digits.
    static func parts(of value: String) -> Parts? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.reversed().prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9, let number = Int(String(digits.reversed())) else { return nil }
        let prefix = String(trimmed.dropLast(digits.count))
        return Parts(prefix: prefix, number: number, width: digits.count)
    }

    /// The number a new request should get, or nil when none of `existing`
    /// follow a numbered pattern.
    static func next(after existing: [String]) -> String? {
        let numbered = existing.compactMap(parts(of:))
        guard !numbered.isEmpty else { return nil }
        let byPrefix = Dictionary(grouping: numbered) { $0.prefix.uppercased() }
        // Most used prefix; ties go to the one with the higher number, so
        // the newest sequence wins.
        guard let (_, group) = byPrefix.max(by: { lhs, rhs in
            if lhs.value.count != rhs.value.count { return lhs.value.count < rhs.value.count }
            return (lhs.value.map(\.number).max() ?? 0) < (rhs.value.map(\.number).max() ?? 0)
        }), let highest = group.max(by: { $0.number < $1.number }) else { return nil }
        let width = group.map(\.width).max() ?? highest.width
        let number = highest.number + 1
        let digits = String(number)
        let padded = String(repeating: "0", count: max(0, width - digits.count)) + digits
        let candidate = highest.prefix + padded
        let taken = Set(existing.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() })
        return taken.contains(candidate.uppercased()) ? nil : candidate
    }

    /// Whether `value` is already used by one of `others`, ignoring case
    /// and surrounding spaces. An empty value is never taken.
    static func isTaken(_ value: String, among others: [String]) -> Bool {
        let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return false }
        return others.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(key) == .orderedSame }
    }
}
