//
//  TimelineSeal.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The arithmetic behind a tamper-evident timeline. Every entry on a
//  request's timeline is sealed: a SHA-256 over the entry's own content
//  and the seal of the entry sealed before it. Changing an entry breaks
//  its seal; removing one leaves a hole in the numbering; and the newest
//  seal stands for the whole history, so noting it somewhere else (an
//  evidence package carries it) pins the timeline as it stood that day.
//
//  The seals use no secret. They show a change made around Custodian, by
//  another tool or by damage on disk; they cannot stop someone who
//  rewrites every seal after an edit. Only a copy of the newest seal
//  kept outside the library answers that.
//
//  Pure value code: no SwiftData, nothing stored.
//

import CryptoKit
import Foundation

/// One timeline entry as the seal sees it.
nonisolated struct TimelineSealEntry: Sendable, Equatable {
    /// The entry's number on its request, from 1.
    var order: Int
    /// The stored seal, in hex. Empty for an entry not yet sealed.
    var seal: String
    var previousSeal: String
    /// Numbers the entry held before Custodian changed it itself.
    var supersededOrders: [Int]
    var kindRaw: String
    var title: String
    var detail: String
    var occurredAt: Date
    var createdAt: Date
    var sealedAt: Date?
}

/// What checking one request's timeline found.
nonisolated struct TimelineSealReport: Sendable, Equatable {
    /// Entries carrying a seal.
    var sealedCount = 0
    /// Entries not sealed yet (only a library mid-save has any).
    var pendingCount = 0
    /// Numbers of entries whose content no longer matches their seal.
    var altered: [Int] = []
    /// Numbers of entries that don't follow on from the entry before.
    var brokenLinks: [Int] = []
    /// Numbers that were sealed once and are gone.
    var removed: [Int] = []
    /// Numbers given up when Custodian changed an entry and sealed it
    /// again under a new number.
    var resealed: [Int] = []
    /// The request's running total or newest seal disagrees with the
    /// entries.
    var headMismatch = false
    /// Entries sealed well after they were written: history that was
    /// already there when sealing began.
    var sealedLater = 0
    /// The earliest sealing time among the entries.
    var sealedSince: Date?
    /// The newest seal, as stored on the request.
    var headSeal = ""

    /// True when every entry present is exactly as it was sealed and in
    /// its place. Removed entries are reported separately: removing one is
    /// something the app lets its user do.
    var isIntact: Bool {
        altered.isEmpty && brokenLinks.isEmpty && !headMismatch
    }
}

nonisolated enum TimelineSeal {
    /// Part of every seal, so a later change of recipe can't collide.
    static let recipe = "custodian-timeline-seal-v1"

    /// How long after it was written an entry can be sealed and still
    /// count as sealed on the spot.
    static let promptSealing: TimeInterval = 60

    /// The seal for an entry: SHA-256, in hex, over the recipe, the
    /// request, the entry's number, the seal before it and its content.
    /// Every field is length-prefixed, so no two different entries share
    /// one encoding.
    static func seal(requestID: UUID, entry: TimelineSealEntry) -> String {
        var hasher = SHA256()
        let fields = [
            recipe,
            requestID.uuidString.lowercased(),
            String(entry.order),
            entry.previousSeal,
            entry.supersededOrders.map(String.init).joined(separator: ","),
            entry.kindRaw,
            entry.title,
            entry.detail,
            String(milliseconds(entry.occurredAt)),
            String(milliseconds(entry.createdAt)),
            String(entry.sealedAt.map(milliseconds) ?? 0),
        ]
        for field in fields {
            let bytes = Data(field.utf8)
            withUnsafeBytes(of: UInt64(bytes.count).bigEndian) { hasher.update(bufferPointer: $0) }
            hasher.update(data: bytes)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Checks a request's entries against their seals, its running total
    /// and its newest seal.
    static func verify(
        requestID: UUID,
        entries: [TimelineSealEntry],
        count: Int,
        headSeal: String
    ) -> TimelineSealReport {
        var report = TimelineSealReport()
        report.headSeal = headSeal
        let sealed = entries.filter { !$0.seal.isEmpty }.sorted { $0.order < $1.order }
        report.sealedCount = sealed.count
        report.pendingCount = entries.count - sealed.count
        report.sealedSince = sealed.compactMap(\.sealedAt).min()

        var byOrder: [Int: TimelineSealEntry] = [:]
        for entry in sealed {
            if byOrder[entry.order] != nil || entry.order < 1 {
                // Two entries can't hold one number.
                report.altered.append(entry.order)
                continue
            }
            byOrder[entry.order] = entry
        }

        for entry in sealed where byOrder[entry.order] == entry {
            if seal(requestID: requestID, entry: entry) != entry.seal {
                report.altered.append(entry.order)
            }
            if entry.order == 1 {
                if !entry.previousSeal.isEmpty { report.brokenLinks.append(entry.order) }
            } else if let before = byOrder[entry.order - 1], before.seal != entry.previousSeal {
                report.brokenLinks.append(entry.order)
            }
            if let sealedAt = entry.sealedAt, sealedAt.timeIntervalSince(entry.createdAt) > promptSealing {
                report.sealedLater += 1
            }
        }

        let highest = sealed.last?.order ?? 0
        if highest > count || count < 0 {
            report.headMismatch = true
        } else if let newest = byOrder[count], newest.seal != headSeal {
            report.headMismatch = true
        } else if count == 0, !headSeal.isEmpty {
            report.headMismatch = true
        }

        let resealed = Set(sealed.flatMap(\.supersededOrders))
        report.resealed = resealed.sorted()
        // A total far beyond the entries is not a real total.
        if count <= sealed.count + resealed.count + 100_000 {
            report.removed = (1...max(count, 1)).filter { $0 <= count && byOrder[$0] == nil && !resealed.contains($0) }
        } else {
            report.headMismatch = true
        }
        report.altered = Array(Set(report.altered)).sorted()
        return report
    }

    /// The numbers in a stored, comma-separated list.
    static func orders(in list: String) -> [Int] {
        list.split(separator: ",").compactMap { Int($0) }
    }

    /// Whole milliseconds since 1970: the precision a seal keeps, so a
    /// date survives the store unchanged.
    static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }
}
