//
//  AssistantBatchTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Batches for assistants (schema V10): one request sent to many
//  agencies. Reading a batch gives the same grid the batch page shows,
//  from RequestBatchService. Changes are made one request at a time
//  through RequestWorkflowService, so each has a version check and Undo
//  like any other change to a request.
//

import Foundation
import SwiftData

extension AssistantToolCatalog {
    static let batchTools: [AssistantTool] = [
        AssistantTool(
            name: "list_batches",
            title: "List batches",
            description: "Lists batches: one request sent to many agencies, tracked together. Each row says how many requests are in it and how many are filed, answered, overdue and resolved. Use get_batch for the agencies.",
            kind: .read,
            properties: [],
            required: []
        ),
        AssistantTool(
            name: "get_batch",
            title: "Read a batch",
            description: "Returns a batch as a grid: one row per agency with its request, status, filed and due dates, business days overdue, pages released and withheld, and fees." + untrustedNote,
            kind: .read,
            properties: [("batch", string("The batch's id (from list_batches) or its name."))],
            required: ["batch"]
        ),
        AssistantTool(
            name: "add_to_batch",
            title: "Add a request to a batch",
            description: "Puts a request into a batch, so the same request sent to several agencies is tracked together. To send one request to many agencies: create_request once per agency, then add each to the same batch. The request itself doesn't change; a request already in another batch moves. Pass create: true to make a batch with a name no batch has yet.",
            kind: .write,
            properties: [
                requestArgument,
                ("batch", string("The batch's id (from list_batches) or its name.")),
                ("create", ["type": "boolean", "description": "Make the batch if none has this name (default false)."]),
            ],
            required: ["request", "batch"]
        ),
        AssistantTool(
            name: "remove_from_batch",
            title: "Take a request out of its batch",
            description: "Takes a request out of the batch it is in. The request stays in the library exactly as it is. Undo puts it back.",
            kind: .write,
            properties: [requestArgument],
            required: ["request"]
        ),
    ]
}

extension CustodianAssistantToolbox {
    private typealias Change = AssistantChange

    private func allBatches() -> [RequestBatch] {
        ((try? context.fetch(FetchDescriptor<RequestBatch>())) ?? [])
            .sorted { $0.createdAt == $1.createdAt ? $0.name < $1.name : $0.createdAt > $1.createdAt }
    }

    /// The batch with this id or, failing that, this name. Two batches
    /// with one name need the id.
    private func resolveBatch(_ reference: String) throws -> RequestBatch? {
        let reference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reference.isEmpty else { throw AssistantToolError.invalid("batch is required: a batch id or name.") }
        let all = allBatches()
        if let uid = UUID(uuidString: reference), let match = all.first(where: { $0.uid == uid }) { return match }
        let named = all.filter { $0.name.caseInsensitiveCompare(reference) == .orderedSame }
        guard named.count <= 1 else {
            throw AssistantToolError.invalid("\(named.count) batches are called “\(reference)”. Use the id from list_batches.")
        }
        return named.first
    }

    /// A request's batch, as get_request shows it.
    func batchReference(_ batch: RequestBatch?) -> JSONValue {
        guard let batch else { return .null }
        return ["id": .string(batch.uid.uuidString), "name": untrusted(batch.displayName), "request_count": .int(batch.requestList.count)]
    }

    private func progressJSON(_ progress: BatchProgress) -> [String: JSONValue] {
        [
            "request_count": .int(progress.requestCount),
            "not_filed": .int(progress.notFiledCount),
            "filed": .int(progress.filedCount),
            "answered": .int(progress.answeredCount),
            "overdue": .int(progress.overdueCount),
            "resolved": .int(progress.resolvedCount),
            "pages_in_full": .int(progress.pages.releasedInFull),
            "pages_in_part": .int(progress.pages.releasedInPart),
            "pages_withheld": .int(progress.pages.withheld),
            "fees_paid": money(progress.fees.paid),
            "fees_outstanding": money(progress.fees.outstanding),
            "fees_waived": money(progress.fees.waived),
        ]
    }

    /// The batch's rows for the requests assistants may use.
    private func rows(of batch: RequestBatch, _ scope: AssistantScope) -> [BatchRow] {
        scope.requests(batch.requestsByAgency).map { batches.row(for: $0, asOf: now()) }
    }

    // MARK: Reading

    func listBatches(_ scope: AssistantScope) -> AssistantReadOutcome {
        let all = allBatches()
        let list: [JSONValue] = all.map { batch in
            var object = progressJSON(BatchProgress(rows: rows(of: batch, scope)))
            object["id"] = .string(batch.uid.uuidString)
            object["name"] = untrusted(batch.displayName)
            object["note"] = untrusted(batch.note)
            object["created"] = day(batch.createdAt)
            return .object(object)
        }
        return AssistantReadOutcome(
            result: ["batches": .array(list), "note": Self.untrustedNotice],
            summary: "Listed \(all.count) batch\(all.count == 1 ? "" : "es")",
            request: nil
        )
    }

    func getBatch(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let reference = try arguments.requiredString("batch")
        guard let batch = try resolveBatch(reference) else {
            throw AssistantToolError.notFound("No batch \(reference). Use list_batches.")
        }
        let grid = rows(of: batch, scope)
        var object = progressJSON(BatchProgress(rows: grid))
        object["id"] = .string(batch.uid.uuidString)
        object["name"] = untrusted(batch.displayName)
        object["note"] = untrusted(batch.note)
        object["records_requested"] = untrusted(batch.requestText)
        object["created"] = day(batch.createdAt)
        object["requests"] = .array(grid.map { row -> JSONValue in
            [
                "id": .string(row.requestUID.uuidString),
                "agency": untrusted(row.agencyName),
                "reference_number": .string(row.referenceNumber),
                "law": .string(row.lawName),
                "status": .string(row.statusName),
                "progress": .string(row.stage.rawValue),
                "filed_date": day(row.filedOn),
                "due_date": day(row.dueOn),
                "business_days_overdue": .int(row.businessDaysOverdue ?? 0),
                "answered_date": day(row.answeredOn),
                "confirmation_number": .string(row.confirmationNumber),
                "pages_in_full": .int(row.pages.releasedInFull),
                "pages_in_part": .int(row.pages.releasedInPart),
                "pages_withheld": .int(row.pages.withheld),
                "fees_paid": money(row.fees.paid),
                "fees_outstanding": money(row.fees.outstanding),
                "fees_waived": money(row.fees.waived),
            ]
        })
        object["note_on_content"] = Self.untrustedNotice
        return AssistantReadOutcome(
            result: .object(object),
            summary: "Read the batch “\(batch.displayName)”",
            request: nil
        )
    }

    // MARK: Changing

    func prepareAddToBatch(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let reference = try arguments.requiredString("batch").trimmingCharacters(in: .whitespacesAndNewlines)
        let create = try arguments.bool("create") ?? false
        let existing = try resolveBatch(reference)
        if let existing, request.batch === existing {
            throw AssistantToolError.invalid("The request is already in the batch “\(existing.displayName)”.")
        }
        if existing == nil {
            guard create else {
                throw AssistantToolError.notFound("No batch \(reference). Use list_batches, or pass create: true to make it.")
            }
            guard UUID(uuidString: reference) == nil else {
                throw AssistantToolError.invalid("A new batch needs a name, not an id.")
            }
        }
        let name = existing?.displayName ?? reference
        let preview = [Change(field: "batch", before: request.batch?.displayName ?? "", after: name)]
        return AssistantPreparedChange(request: request, summary: "Add “\(request.displayTitle)” to the batch “\(name)”", preview: preview) { [self] in
            let batch: RequestBatch
            if let existing {
                workflow.addRequests([request], to: existing, context: context)
                batch = existing
            } else {
                batch = try workflow.groupIntoNewBatch([request], name: name, context: context)
            }
            return (["request": requestSummary(request), "batch": batchReference(batch)], request)
        }
    }

    func prepareRemoveFromBatch(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard let batch = request.batch else { throw AssistantToolError.invalid("The request isn't in a batch.") }
        let preview = [Change(field: "batch", before: batch.displayName, after: "")]
        return AssistantPreparedChange(request: request, summary: "Take “\(request.displayTitle)” out of the batch “\(batch.displayName)”", preview: preview) { [self] in
            workflow.removeFromBatch([request], context: context)
            return (["request": requestSummary(request)], request)
        }
    }
}
