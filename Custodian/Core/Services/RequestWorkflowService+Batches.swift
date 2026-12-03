//
//  RequestWorkflowService+Batches.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One request sent to many agencies (schema V10). A batch is drafted
//  once and filed as ordinary requests, one per agency: each takes its
//  agency's law, the library's next reference number and, when filed,
//  its own deadline from the deadline engine. The batch only groups
//  them. Every step here is one save and one Undo.
//

import Foundation
import SwiftData

/// Why a batch can't be made or changed.
nonisolated enum RequestBatchError: Error, LocalizedError, Equatable {
    case noName
    case noAgencies

    var errorDescription: String? {
        switch self {
        case .noName: "Give the batch a name."
        case .noAgencies: "Choose at least one agency to send the request to."
        }
    }
}

/// What a batch is drafted with: written once, copied to every request.
nonisolated struct BatchDraft: Equatable, Sendable {
    /// The batch's name, and the title of each request in it.
    var name: String
    /// The records asked for, in the words every agency receives.
    var requestText: String
    var note = ""
    var isCommercialUse = false

    init(name: String, requestText: String, note: String = "", isCommercialUse: Bool = false) {
        self.name = name
        self.requestText = requestText
        self.note = note
        self.isCommercialUse = isCommercialUse
    }
}

extension RequestWorkflowService {
    // MARK: Creating a batch

    /// Creates a batch and one draft request per agency. An agency named
    /// twice gets one request. Nothing is filed: each request is a draft
    /// until it is marked submitted, alone or with `markBatchSubmitted`.
    @discardableResult
    func createBatch(
        _ draft: BatchDraft,
        agencies: [Agency],
        in workspace: Workspace?,
        context: ModelContext
    ) throws -> RequestBatch {
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw RequestBatchError.noName }
        let recipients = Self.distinct(agencies)
        guard !recipients.isEmpty else { throw RequestBatchError.noAgencies }

        let batch = RequestBatch(
            name: name,
            requestText: draft.requestText,
            note: draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        context.insert(batch)
        var numbers = referenceNumbersInUse(context: context)
        for agency in recipients {
            addRequest(
                for: agency, to: batch, in: workspace, isCommercialUse: draft.isCommercialUse,
                numbers: &numbers, context: context
            )
        }
        save(context, undoName: "New Batch")
        return batch
    }

    /// Adds a draft request to `batch` for each agency that doesn't have
    /// one in it yet, from the batch's own wording. Returns the requests
    /// it made.
    @discardableResult
    func addAgencies(
        _ agencies: [Agency],
        to batch: RequestBatch,
        in workspace: Workspace?,
        context: ModelContext
    ) -> [RecordsRequest] {
        let present = batch.requestList.compactMap(\.agency)
        let recipients = Self.distinct(agencies).filter { agency in !present.contains { $0 === agency } }
        guard !recipients.isEmpty else { return [] }
        let isCommercialUse = batch.requestList.contains(where: \.isCommercialUse)
        var numbers = referenceNumbersInUse(context: context)
        let added = recipients.map { agency in
            addRequest(
                for: agency, to: batch, in: workspace, isCommercialUse: isCommercialUse,
                numbers: &numbers, context: context
            )
        }
        save(context, undoName: added.count == 1 ? "Add Agency to Batch" : "Add \(added.count) Agencies to Batch")
        return added
    }

    /// One draft request in `batch`, to `agency`. No save.
    @discardableResult
    private func addRequest(
        for agency: Agency,
        to batch: RequestBatch,
        in workspace: Workspace?,
        isCommercialUse: Bool,
        numbers: inout [String],
        context: ModelContext
    ) -> RecordsRequest {
        // The initializer picks the law the way a single new request
        // does: the agency's own, else the workspace's default.
        let request = RecordsRequest(title: batch.name, workspace: workspace, agency: agency)
        request.requestText = batch.requestText
        request.isCommercialUse = isCommercialUse
        if let number = ReferenceNumbering.next(after: numbers) {
            request.registerID = number
            numbers.append(number)
        }
        context.insert(request)
        request.batch = batch
        appendEvent(.created, to: request, detail: "Part of the batch “\(batch.displayName)”.")
        return request
    }

    /// Every reference number in the library, pending requests included.
    private func referenceNumbersInUse(context: ModelContext) -> [String] {
        ((try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []).map(\.registerID)
    }

    /// `agencies` in order, each once.
    private static func distinct(_ agencies: [Agency]) -> [Agency] {
        var result: [Agency] = []
        for agency in agencies where !result.contains(where: { $0 === agency }) {
            result.append(agency)
        }
        return result
    }

    // MARK: Filing a batch

    /// The requests in `batch` that haven't been filed: no filed date and
    /// not archived.
    func unfiledRequests(in batch: RequestBatch) -> [RecordsRequest] {
        batch.requestsByAgency.filter { $0.submittedAt == nil && !$0.isArchived }
    }

    /// Marks every unfiled request in the batch submitted on `date`.
    /// Each keeps its own delivery method and gets its own statutory due
    /// date, under its own law and holiday calendar, exactly as Mark
    /// Submitted would give it. Requests already filed are left alone.
    /// Returns how many were filed.
    @discardableResult
    func markBatchSubmitted(_ batch: RequestBatch, on date: Date, context: ModelContext) -> Int {
        let unfiled = unfiledRequests(in: batch)
        guard !unfiled.isEmpty else { return 0 }
        for request in unfiled {
            applySubmission(to: request, on: date, method: request.submissionMethod)
        }
        save(context, undoName: "Mark Batch Submitted")
        rescheduleNotifications(context: context)
        return unfiled.count
    }

    // MARK: Membership

    /// Puts existing requests into `batch`. A request in another batch
    /// moves; one already in this batch is left alone. Nothing else about
    /// a request changes.
    func addRequests(_ requests: [RecordsRequest], to batch: RequestBatch, context: ModelContext) {
        let joining = requests.filter { $0.batch !== batch }
        guard !joining.isEmpty else { return }
        for request in joining {
            request.batch = batch
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Added to Batch", detail: batch.displayName)
        }
        save(context, undoName: joining.count == 1 ? "Add to Batch" : "Add \(joining.count) Requests to Batch")
    }

    /// Groups existing requests into a new batch named `name`. The
    /// batch's wording is the first request's, for agencies added later.
    @discardableResult
    func groupIntoNewBatch(_ requests: [RecordsRequest], name: String, context: ModelContext) throws -> RequestBatch {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw RequestBatchError.noName }
        let batch = RequestBatch(name: name, requestText: requests.first?.requestText ?? "")
        context.insert(batch)
        for request in requests {
            request.batch = batch
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Added to Batch", detail: batch.displayName)
        }
        save(context, undoName: "New Batch")
        return batch
    }

    /// Takes requests out of their batch. They stay in the library as
    /// they are.
    func removeFromBatch(_ requests: [RecordsRequest], context: ModelContext) {
        let leaving = requests.filter { $0.batch != nil }
        guard !leaving.isEmpty else { return }
        for request in leaving {
            let name = request.batch?.displayName ?? ""
            request.batch = nil
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Removed from Batch", detail: name)
        }
        save(context, undoName: leaving.count == 1 ? "Remove from Batch" : "Remove \(leaving.count) Requests from Batch")
    }

    // MARK: The batch itself

    /// Renames a batch or changes its note. The requests keep their own
    /// titles: they may have been edited one by one.
    func updateBatch(_ batch: RequestBatch, name: String, note: String, context: ModelContext) throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw RequestBatchError.noName }
        batch.name = name
        batch.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        save(context, undoName: "Edit Batch")
    }

    /// Removes the batch and keeps every request: they are ungrouped, and
    /// each one's timeline says so.
    func deleteBatch(_ batch: RequestBatch, context: ModelContext) {
        let name = batch.displayName
        for request in batch.requestList {
            request.batch = nil
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Removed from Batch", detail: "The batch “\(name)” was removed.")
        }
        context.delete(batch)
        save(context, undoName: "Remove Batch")
    }
}
