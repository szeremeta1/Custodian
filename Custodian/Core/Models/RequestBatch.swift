//
//  RequestBatch.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One request sent to many agencies (V10). The batch holds what was
//  drafted once (a name and the wording) and the requests filed from
//  it. Each of those is an ordinary request: its own agency, law,
//  reference number, deadlines and timeline. The batch only groups
//  them, so removing a batch removes no request, and deleting a request
//  leaves the batch and the rest of it alone.
//

import Foundation
import SwiftData

@Model
final class RequestBatch {
    /// Stable identity for export, import and assistants.
    var uid: UUID = UUID()
    var name: String = ""
    /// The wording the batch's requests were created with. A request
    /// added to the batch later starts from it; editing one request's
    /// text never changes it.
    var requestText: String = ""
    /// What the batch is for, in the user's words. Optional.
    var note: String = ""
    var createdAt: Date = Date.now
    /// The import that created this batch; reverting it removes the
    /// batch once nothing is left in it.
    var importBatchID: UUID?

    /// The requests in the batch. Removing the batch only ungroups them.
    @Relationship(deleteRule: .nullify, inverse: \RecordsRequest.batch)
    var requests: [RecordsRequest]?

    init(name: String = "", requestText: String = "", note: String = "") {
        self.name = name
        self.requestText = requestText
        self.note = note
    }
}

extension RequestBatch {
    var displayName: String {
        name.isEmpty ? "Untitled Batch" : name
    }

    var requestList: [RecordsRequest] { requests ?? [] }

    /// The batch's requests in a steady order: by agency, then by the
    /// order they were created, so the grid doesn't shuffle as statuses
    /// change.
    var requestsByAgency: [RecordsRequest] {
        requestList.sorted {
            let left = $0.agency?.displayName ?? $0.custodianName
            let right = $1.agency?.displayName ?? $1.custodianName
            let order = left.localizedStandardCompare(right)
            return order == .orderedSame ? $0.createdAt < $1.createdAt : order == .orderedAscending
        }
    }
}

extension ModelContext {
    /// The batch with this identifier, or nil once it's gone.
    func batch(withUID uid: UUID) -> RequestBatch? {
        var descriptor = FetchDescriptor<RequestBatch>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first
    }
}
