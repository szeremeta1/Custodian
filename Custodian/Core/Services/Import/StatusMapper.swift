//
//  StatusMapper.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns the free-text statuses people keep in spreadsheets ("closed",
//  "partial", "denied in part", "rec'd") into Custodian status keys. The
//  import shows its suggestions as a small table the user can change, so
//  these rules only have to be a good first guess.
//

import Foundation

nonisolated enum StatusMapper {
    /// A status as written, reduced for comparison: lowercase, single
    /// spaces, no surrounding punctuation.
    static func normalized(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(["'"]))
    }

    /// The status key a sheet's wording most likely means, or nil when
    /// nothing fits. `catalog` is the user's catalog (key, name): an exact
    /// name or key match wins, so custom statuses map to themselves.
    static func suggestedKey(for text: String, catalog: [(key: String, name: String)] = []) -> String? {
        let s = normalized(text)
        guard !s.isEmpty else { return nil }
        if let exact = catalog.first(where: { normalized($0.name) == s || $0.key == s }) {
            return exact.key
        }
        return builtInStatus(for: s)?.rawValue
    }

    /// Ordered rules: the first that fires wins, most specific first.
    static func builtInStatus(for text: String) -> BuiltInStatus? {
        let s = normalized(text)
        func has(_ needles: String...) -> Bool { needles.contains { s.contains($0) } }
        func isWord(_ words: String...) -> Bool {
            let tokens = Set(s.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init))
            return words.contains { tokens.contains($0) }
        }

        if s.isEmpty { return nil }
        if has("withdr", "cancel", "abandon", "rescind") { return .withdrawn }
        if has("no records", "no responsive", "no record", "nothing found", "records not found", "does not exist", "doesn't exist") {
            return .noResponsiveRecords
        }
        if has("litigation", "lawsuit", "suit filed", "complaint filed in", "superior court", "district court") { return .litigation }
        if has("appeal", "grc complaint", "denial of access complaint") { return .appealed }
        if has("in part", "partial", "partly", "some records", "redact", "first installment", "rolling") { return .partialResponse }
        if has("denied", "denial", "rejected", "refused", "declined", "exempt") { return .denied }
        if has("referr", "referred", "transferred", "forwarded to") { return .referred }
        if has("extension", "extended", "more time", "additional time") { return .extensionGranted }
        if has("draft", "not sent", "unsent", "to do", "todo") { return .draft }
        if has("ready to", "to send", "to submit") { return .readyToSubmit }
        if has("rec'd", "recd", "records received", "fulfilled", "fulfil", "complete", "done", "granted",
               "released", "produced", "provided", "satisfied", "answered", "received records", "full response") {
            return .completed
        }
        if isWord("closed", "close", "resolved", "finished") { return .closed }
        if has("acknowledg", "ack'd", "confirmed", "in process", "processing", "assigned", "under review", "being processed") {
            return .acknowledged
        }
        if has("awaiting", "waiting", "followed up", "follow-up", "follow up", "overdue", "late") { return .awaitingResponse }
        if has("submitted", "filed", "sent", "pending", "open", "in progress", "new", "requested") { return .submitted }
        if isWord("received", "ack") { return .acknowledged }
        return nil
    }

    /// Every distinct status a sheet uses (as written, first spelling
    /// wins), with how many rows use it, in order of first appearance.
    static func distinctStatuses(in values: [String]) -> [(text: String, count: Int)] {
        var order: [String] = []
        var spelling: [String: String] = [:]
        var counts: [String: Int] = [:]
        for value in values {
            let key = normalized(value)
            guard !key.isEmpty else { continue }
            if spelling[key] == nil {
                spelling[key] = value.trimmingCharacters(in: .whitespacesAndNewlines)
                order.append(key)
            }
            counts[key, default: 0] += 1
        }
        return order.map { (spelling[$0] ?? $0, counts[$0] ?? 0) }
    }
}
