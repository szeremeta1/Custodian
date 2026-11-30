//
//  DocumentImportPlan.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The dry run of a document import: every item the scan found, where
//  each would go, and the choices the user made on top. Codable so an
//  import interrupted by a quit can pick up where it stopped.
//

import Foundation

/// Where one document ends up.
nonisolated enum DocumentPlacement: Codable, Sendable, Hashable {
    /// Filed on this request.
    case request(UUID)
    /// Kept in the Inbox (the review tray) with no request.
    case inbox
    /// Not imported.
    case skip
}

nonisolated struct DocumentImportOptions: Codable, Sendable, Equatable {
    /// Read scanned pages and photos with text recognition when matching.
    var readScans = true
    /// Copy files into Custodian or link them where they are. Files that
    /// come out of a zip or an email are always copied.
    var storageMode: AttachmentStorageMode = .copied
}

/// What the user changed on the review list. Anything not listed here
/// follows the scan's suggestion.
nonisolated struct DocumentImportDecisions: Codable, Sendable, Equatable {
    var placements: [Int: DocumentPlacement] = [:]
    /// Suggested updates the user accepted, by item id. Suggestions are
    /// never applied unless accepted.
    var acceptedSuggestions: [Int: [DocumentSuggestion]] = [:]
}

nonisolated struct DocumentImportCounts: Sendable, Equatable {
    var filed = 0
    var needsReview = 0
    var inbox = 0
    var duplicates = 0
    var skipped = 0
    var problems = 0

    var toImport: Int { filed + needsReview + inbox }
}

nonisolated struct DocumentImportPlan: Codable, Sendable {
    /// Security-scoped bookmarks to the files and folders the user chose.
    var rootBookmarks: [Data]
    /// Their names, for the batch summary and the review list.
    var rootNames: [String]
    var items: [DocumentImportItem]

    /// Where an item goes when the user hasn't said: its match when the
    /// match is at least worth a look, else the Inbox.
    static func suggestedPlacement(for item: DocumentImportItem) -> DocumentPlacement {
        guard item.isImportable else { return .skip }
        if let uid = item.match.requestUID, item.match.score >= DocumentMatcher.reviewThreshold {
            return .request(uid)
        }
        return .inbox
    }

    func placement(of item: DocumentImportItem, decisions: DocumentImportDecisions) -> DocumentPlacement {
        guard item.isImportable else { return .skip }
        return decisions.placements[item.id] ?? Self.suggestedPlacement(for: item)
    }

    /// True when the document should stay flagged after import: it went to
    /// the Inbox, or to a match nobody confirmed and the scan wasn't sure of.
    func needsReview(_ item: DocumentImportItem, decisions: DocumentImportDecisions) -> Bool {
        switch placement(of: item, decisions: decisions) {
        case .inbox: true
        case .skip: false
        case .request: decisions.placements[item.id] == nil && !item.match.isConfident
        }
    }

    /// "Will file N, needs review N, Inbox N, already in Custodian N."
    func counts(decisions: DocumentImportDecisions) -> DocumentImportCounts {
        var counts = DocumentImportCounts()
        for item in items {
            if item.duplicateOf != nil { counts.duplicates += 1; continue }
            if item.problem != nil { counts.problems += 1; continue }
            switch placement(of: item, decisions: decisions) {
            case .skip: counts.skipped += 1
            case .inbox: counts.inbox += 1
            case .request: needsReview(item, decisions: decisions) ? (counts.needsReview += 1) : (counts.filed += 1)
            }
        }
        return counts
    }

    /// "Folder “OPRA 2025”", "3 files", "Records.zip".
    var sourceSummary: String {
        switch rootNames.count {
        case 0: "Nothing"
        case 1: rootNames[0]
        default: "\(rootNames[0]) and \(rootNames.count - 1) more"
        }
    }
}

/// Everything needed to carry on an interrupted import, kept on the batch.
nonisolated struct DocumentImportResume: Codable, Sendable {
    var plan: DocumentImportPlan
    var decisions: DocumentImportDecisions
    var options: DocumentImportOptions
}
