//
//  ImportBatch.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One import, as the user sees it in Import History: what came in, from
//  where, and how it went. Everything an import creates carries the
//  batch's `uid` in its own `importBatchID`, so reverting the import is a
//  fetch by that identifier, not a walk of relationships (V6).
//

import Foundation
import SwiftData

@Model
final class ImportBatch {
    var uid: UUID = UUID()
    var startedAt: Date = Date.now
    var finishedAt: Date?
    /// What was imported, in the user's words: "Requests.csv",
    /// "Folder “OPRA 2025”", "3 emails".
    var sourceSummary: String = ""
    /// See `ImportBatchKind`.
    var kindRaw: String = ImportBatchKind.requests.rawValue
    /// See `ImportBatchState`.
    var stateRaw: String = ImportBatchState.running.rawValue

    var requestsAdded: Int = 0
    var requestsUpdated: Int = 0
    var documentsAdded: Int = 0
    var emailsAdded: Int = 0
    var skipped: Int = 0
    /// Documents filed without a confident match, left for review.
    var needsReview: Int = 0
    var failures: Int = 0
    /// One line per file or row that failed: "name: reason".
    var failureLog: String = ""

    /// JSON of `ImportFieldChange` values: the fields this import filled
    /// on requests that already existed, with what they held before, so a
    /// revert can put them back.
    var changeLogData: Data?
    /// JSON of the work still to do, while the import runs; lets an
    /// import interrupted by a quit carry on at the next launch.
    var resumeData: Data?
    var revertedAt: Date?

    init(kind: ImportBatchKind = .requests, sourceSummary: String = "") {
        self.kindRaw = kind.rawValue
        self.sourceSummary = sourceSummary
    }
}

nonisolated enum ImportBatchKind: String, Codable, Sendable {
    case requests
    case documents
}

nonisolated enum ImportBatchState: String, Codable, Sendable {
    /// Still running, or interrupted by a quit before it finished.
    case running
    case completed
    /// Stopped by the user; what was filed before stopping is kept.
    case cancelled
    case reverted
}

/// A field an import filled on a request that already existed. Merges fill
/// only empty fields, so `previous` is usually empty, but it is kept so a
/// revert restores exactly what was there.
nonisolated struct ImportFieldChange: Codable, Sendable, Equatable {
    var requestUID: UUID
    var field: String
    var previous: String
}

extension ImportBatch {
    var kind: ImportBatchKind {
        get { ImportBatchKind(rawValue: kindRaw) ?? .requests }
        set { kindRaw = newValue.rawValue }
    }

    var state: ImportBatchState {
        get { ImportBatchState(rawValue: stateRaw) ?? .completed }
        set { stateRaw = newValue.rawValue }
    }

    var isReverted: Bool { state == .reverted }

    var fieldChanges: [ImportFieldChange] {
        get { changeLogData.flatMap { try? JSONDecoder().decode([ImportFieldChange].self, from: $0) } ?? [] }
        set { changeLogData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    /// "42 requests, 318 documents" — what this import brought in.
    var countsSummary: String {
        var parts: [String] = []
        func add(_ count: Int, _ singular: String, _ plural: String) {
            guard count > 0 else { return }
            parts.append("\(count.formatted()) \(count == 1 ? singular : plural)")
        }
        add(requestsAdded, "new request", "new requests")
        add(requestsUpdated, "request updated", "requests updated")
        add(documentsAdded, "document", "documents")
        add(emailsAdded, "email", "emails")
        add(skipped, "skipped", "skipped")
        return parts.isEmpty ? "Nothing imported" : parts.joined(separator: ", ")
    }

    /// The Edit menu's name for undoing this import: "Import of 318 Documents".
    var undoActionName: String {
        let total = requestsAdded + requestsUpdated
        if kind == .requests {
            return "Import of \(total.formatted()) \(total == 1 ? "Request" : "Requests")"
        }
        let files = documentsAdded + emailsAdded
        return "Import of \(files.formatted()) \(files == 1 ? "Document" : "Documents")"
    }
}
