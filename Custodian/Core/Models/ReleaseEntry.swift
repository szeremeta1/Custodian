//
//  ReleaseEntry.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One line of a request's release ledger (V9): what a response handed
//  over, counted in pages released in full, released in part (with
//  redactions) and withheld. The totals give a withholding rate for the
//  request and, across requests, for an agency.
//

import Foundation
import SwiftData

@Model
final class ReleaseEntry {
    var uid: UUID = UUID()
    /// The day the response arrived.
    var receivedOn: Date = Date.now
    var pagesReleasedInFull: Int = 0
    /// Pages released with redactions.
    var pagesReleasedInPart: Int = 0
    var pagesWithheld: Int = 0
    var note: String = ""
    var createdAt: Date = Date.now
    /// The import that added this entry; reverting it removes the entry.
    var importBatchID: UUID?

    var request: RecordsRequest?

    init(
        receivedOn: Date = .now,
        pagesReleasedInFull: Int = 0,
        pagesReleasedInPart: Int = 0,
        pagesWithheld: Int = 0,
        note: String = ""
    ) {
        self.receivedOn = receivedOn
        self.pagesReleasedInFull = pagesReleasedInFull
        self.pagesReleasedInPart = pagesReleasedInPart
        self.pagesWithheld = pagesWithheld
        self.note = note
    }
}

extension ReleaseEntry {
    /// Every page this response accounted for.
    var pageCount: Int {
        pagesReleasedInFull + pagesReleasedInPart + pagesWithheld
    }
}

/// Page totals over any number of ledger entries.
nonisolated struct ReleaseTotals: Equatable, Sendable {
    var releasedInFull = 0
    var releasedInPart = 0
    var withheld = 0

    var pageCount: Int { releasedInFull + releasedInPart + withheld }

    /// Withheld pages as a share of all pages, 0…1; nil with no pages.
    var withheldShare: Double? {
        pageCount == 0 ? nil : Double(withheld) / Double(pageCount)
    }

    /// "312 pages: 200 in full, 100 in part, 12 withheld (4%)".
    var summary: String {
        guard pageCount > 0 else { return "No pages recorded" }
        var text = "\(pageCount.formatted()) page\(pageCount == 1 ? "" : "s"): "
            + "\(releasedInFull.formatted()) in full, \(releasedInPart.formatted()) in part, \(withheld.formatted()) withheld"
        if let share = withheldShare {
            text += " (\(share.formatted(.percent.precision(.fractionLength(0)))))"
        }
        return text
    }
}

extension RecordsRequest {
    var releasesByDate: [ReleaseEntry] {
        releaseList.sorted {
            $0.receivedOn == $1.receivedOn ? $0.createdAt < $1.createdAt : $0.receivedOn < $1.receivedOn
        }
    }

    var releaseTotals: ReleaseTotals {
        releaseList.reduce(into: ReleaseTotals()) { totals, entry in
            totals.releasedInFull += entry.pagesReleasedInFull
            totals.releasedInPart += entry.pagesReleasedInPart
            totals.withheld += entry.pagesWithheld
        }
    }
}
