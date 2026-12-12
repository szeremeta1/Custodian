//
//  MailDirection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Is a message the user's own? It is when the address it was sent from is
//  one of theirs: the requester email, or one of "Other addresses that
//  are mine" in Settings → Requester. Addresses are matched whole (a
//  sender "notjordan@example.org" is not "jordan@example.org"), and only
//  the address the message was sent from counts, never a name shown beside
//  it. Pure text: no SwiftData.
//

import Foundation

nonisolated enum MailDirection {
    /// `.outgoing` when `sender` (a From header: "Name <a@b.example>" or a
    /// bare address) is one of `own`, otherwise `.incoming`.
    static func of(sender: String, own: [String]) -> EmailDirection {
        let mine = Set(own.compactMap(normalized))
        guard !mine.isEmpty else { return .incoming }
        return addresses(in: sender).contains(where: mine.contains) ? .outgoing : .incoming
    }

    /// One address in lower case, or nil when `text` is not exactly one
    /// plain address ("a@b.example", surrounding spaces ignored).
    static func normalized(_ text: String) -> String? {
        let candidate = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard candidate.range(of: #"^[a-z0-9._%+\-']+@[a-z0-9.\-]+\.[a-z]{2,}$"#, options: .regularExpression) != nil else { return nil }
        return candidate
    }

    /// The addresses a From header names. A header with angle brackets
    /// names only what is inside them (what is outside is a display name,
    /// which anyone can fill with someone else's address); a bare header
    /// is its own address.
    static func addresses(in header: String) -> [String] {
        var inside: [String] = []
        var rest = Substring(header)
        while let open = rest.firstIndex(of: "<"), let close = rest[open...].firstIndex(of: ">") {
            if let address = normalized(String(rest[rest.index(after: open)..<close])) { inside.append(address) }
            rest = rest[rest.index(after: close)...]
        }
        if !inside.isEmpty { return inside }
        if header.contains("<") || header.contains(">") { return [] }
        // Bare addresses, possibly several and with "(comments)".
        let bare = header.replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression)
        return bare.split(whereSeparator: { ",;".contains($0) }).compactMap { normalized(String($0)) }
    }
}
