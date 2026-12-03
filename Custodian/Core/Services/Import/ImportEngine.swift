//
//  ImportEngine.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The one import layer. The Import window, the Setup Assistant, the
//  Shortcuts action and the assistant (MCP) tools all plan and apply
//  imports here, so every path gets the same matching, dedupe, dry run
//  and undo. Planning is pure (RequestImportPlanner, DocumentMatcher);
//  this service turns a plan into records, stamps each one with its
//  ImportBatch, and reverts a batch by deleting what carries its id and
//  putting back the fields it filled in.
//
//  Built once in AppEnvironment. Requests: this file. Documents:
//  ImportEngine+Documents.swift.
//

import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class ImportEngine {
    @ObservationIgnored let deadlineEngine: DeadlineEngine
    @ObservationIgnored let statusCatalog: StatusCatalog
    @ObservationIgnored let settings: AppSettings
    @ObservationIgnored let attachmentStore: AttachmentStore
    @ObservationIgnored let ocr: OCRCoordinator
    @ObservationIgnored let workflow: RequestWorkflowService

    /// The document import running now, if any (one at a time).
    var activeDocumentImport: DocumentImportProgress?

    init(
        deadlineEngine: DeadlineEngine,
        statusCatalog: StatusCatalog,
        settings: AppSettings,
        attachmentStore: AttachmentStore,
        ocr: OCRCoordinator,
        workflow: RequestWorkflowService
    ) {
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
        self.settings = settings
        self.attachmentStore = attachmentStore
        self.ocr = ocr
        self.workflow = workflow
    }

    // MARK: Planning requests

    /// The library as the request planner sees it.
    func existingRequestSummaries(context: ModelContext) -> [ExistingRequestSummary] {
        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        return requests.map { request in
            ExistingRequestSummary(
                uid: request.uid,
                title: request.displayTitle,
                agencyName: request.agency?.name ?? request.municipality,
                confirmationNumber: request.confirmationNumber,
                filedAt: request.submittedAt,
                filledFields: Self.filledFields(of: request)
            )
        }
    }

    func agencyNames(context: ModelContext) -> [String] {
        ((try? context.fetch(FetchDescriptor<Agency>(sortBy: [SortDescriptor(\.name)]))) ?? []).map(\.name)
    }

    /// The user's status catalog as (key, name) pairs for StatusMapper.
    var statusCatalogPairs: [(key: String, name: String)] {
        statusCatalog.definitions.map { ($0.key, $0.name) }
    }

    /// The dry run: what importing would do right now.
    func planRequests(preview: ImportPreview, options: RequestImportOptions, context: ModelContext) -> RequestImportPlan {
        let agencies = (try? context.fetch(FetchDescriptor<Agency>())) ?? []
        let laws = Dictionary(agencies.map { ($0.name, $0.defaultLawID) }) { first, _ in first }
        let engine = deadlineEngine
        return RequestImportPlanner.plan(
            preview: preview,
            options: options,
            existing: existingRequestSummaries(context: context),
            existingAgencyLaws: laws,
            dueDate: { engine.statutoryDueDate(forSubmissionOn: $0, lawID: $1) }
        )
    }

    /// Options with everything guessed: header aliases, suggested
    /// statuses, confident agency matches. What a one-step import (the
    /// Shortcuts action, an assistant) uses.
    func automaticOptions(for preview: ImportPreview, context: ModelContext) -> RequestImportOptions {
        let mapping = mappingPresets.mapping(for: preview.headers) ?? ImportService.guessMapping(headers: preview.headers)
        var options = RequestImportOptions(mapping: mapping, defaultLawID: settings.defaultLawID)
        for entry in RequestImportPlanner.statusSuggestions(preview: preview, mapping: mapping, catalog: statusCatalogPairs) {
            if let key = entry.key { options.statusKeys[StatusMapper.normalized(entry.text)] = key }
        }
        options.agencies = RequestImportPlanner.defaultAgencyResolutions(
            RequestImportPlanner.agencySuggestions(preview: preview, mapping: mapping, existingAgencyNames: agencyNames(context: context))
        )
        return options
    }

    /// Mappings remembered per spreadsheet layout.
    var mappingPresets: ImportMappingPresets {
        settings.importMappingPresetsData.flatMap { try? JSONDecoder().decode(ImportMappingPresets.self, from: $0) }
            ?? ImportMappingPresets()
    }

    /// Remembers how this layout was mapped, for the next import of it.
    func rememberMapping(_ mapping: ImportMapping, for headers: [String]) {
        var presets = mappingPresets
        presets.remember(mapping, for: headers)
        settings.importMappingPresetsData = try? JSONEncoder().encode(presets)
    }

    // MARK: Applying requests

    /// Writes the plan: adds and merges rows as decided, records every
    /// filled field, and returns the finished batch. One save; the undo
    /// history ends here and is replaced by a single "Undo Import of N
    /// Requests" (see `registerUndo`).
    @discardableResult
    func applyRequests(
        plan: RequestImportPlan,
        decisions: [Int: RequestRowDecision] = [:],
        preview: ImportPreview,
        options: RequestImportOptions,
        workspace: Workspace?,
        sourceSummary: String,
        context: ModelContext
    ) -> ImportBatch {
        let batch = ImportBatch(kind: .requests, sourceSummary: sourceSummary)
        let undoManager = context.undoManager
        context.undoManager = nil
        defer {
            context.undoManager = undoManager
            undoManager?.removeAllActions()
        }
        context.insert(batch)

        var writer = RequestRowWriter(engine: self, batch: batch, context: context)
        var changes: [ImportFieldChange] = []
        let byUID = Dictionary(
            ((try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []).map { ($0.uid, $0) }
        ) { first, _ in first }

        for row in plan.rows {
            let rawRow = preview.rows[row.index]
            switch plan.action(for: row, decisions: decisions) {
            case .add:
                writer.insert(row.values, raw: rawRow, mapping: options.mapping, workspace: workspace)
                batch.requestsAdded += 1
            case .merge(let uid, let fields):
                guard let existing = byUID[uid] else { batch.skipped += 1; continue }
                let filled = writer.merge(row.values, raw: rawRow, mapping: options.mapping, into: existing,
                                          fields: fields.isEmpty ? RequestImportPlanner.mergeableFields : fields)
                if filled.isEmpty {
                    batch.skipped += 1
                } else {
                    changes += filled
                    batch.requestsUpdated += 1
                }
            case .skip(.blank):
                continue
            case .skip, .review:
                batch.skipped += 1
            }
        }
        writer.linkAddedRequests()
        batch.fieldChanges = changes
        batch.state = .completed
        batch.finishedAt = .now
        try? context.save()
        workflow.rescheduleNotifications(context: context)
        return batch
    }

    // MARK: Undo and revert

    /// Puts "Undo Import of N …" on the Edit menu. Undoing reverts the
    /// batch; there is no redo, since reverting removes files.
    func registerUndo(for batch: ImportBatch, context: ModelContext) {
        guard let undoManager = context.undoManager else { return }
        undoContext = context
        let batchID = batch.uid
        undoManager.registerUndo(withTarget: self) { engine in
            MainActor.assumeIsolated {
                engine.undoImport(batchID: batchID)
            }
        }
        undoManager.setActionName(batch.undoActionName)
    }

    /// The context whose undo manager holds the last import's undo.
    @ObservationIgnored private weak var undoContext: ModelContext?

    private func undoImport(batchID: UUID) {
        guard let context = undoContext else { return }
        Task { await revert(batchID: batchID, context: context) }
    }

    func batch(withID id: UUID, context: ModelContext) -> ImportBatch? {
        var descriptor = FetchDescriptor<ImportBatch>(predicate: #Predicate { $0.uid == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func revert(batchID: UUID, context: ModelContext) async {
        guard let batch = batch(withID: batchID, context: context) else { return }
        await revert(batch, context: context)
    }

    /// Takes an import back: deletes the requests, documents and mail it
    /// added (and their stored files), empties the fields it filled on
    /// requests that were already there, and removes agencies,
    /// workspaces and tags it created that nothing else uses. The batch
    /// stays in Import History, marked reverted.
    func revert(_ batch: ImportBatch, context: ModelContext) async {
        guard batch.state != .reverted else { return }
        let id: UUID? = batch.uid
        let undoManager = context.undoManager
        context.undoManager = nil

        var paths: [String] = []
        var linked: [Data] = []

        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        for request in requests {
            paths += request.attachmentList.map(\.relativePath)
            paths += request.emailList.map(\.storedFileRelativePath)
            linked += request.attachmentList.compactMap(\.bookmarkData)
            context.delete(request)
        }
        let attachments = (try? context.fetch(FetchDescriptor<Attachment>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        for attachment in attachments where !attachment.isDeleted {
            paths.append(attachment.relativePath)
            if let bookmark = attachment.bookmarkData { linked.append(bookmark) }
            context.delete(attachment)
        }
        let emails = (try? context.fetch(FetchDescriptor<EmailMessage>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        for email in emails where !email.isDeleted {
            paths.append(email.storedFileRelativePath)
            context.delete(email)
        }
        // Timeline entries and fees an import added to requests that stay.
        for event in (try? context.fetch(FetchDescriptor<TimelineEvent>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where !event.isDeleted {
            context.delete(event)
        }
        for fee in (try? context.fetch(FetchDescriptor<FeeRecord>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where !fee.isDeleted {
            context.delete(fee)
        }
        for entry in (try? context.fetch(FetchDescriptor<ReleaseEntry>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where !entry.isDeleted {
            context.delete(entry)
        }
        restoreFields(batch.fieldChanges, context: context)
        try? context.save()

        // Containers last, and only when nothing else still uses them.
        for agency in (try? context.fetch(FetchDescriptor<Agency>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where agency.requestList.isEmpty && (agency.contacts ?? []).isEmpty {
            context.delete(agency)
        }
        for workspace in (try? context.fetch(FetchDescriptor<Workspace>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where workspace.requestList.isEmpty {
            context.delete(workspace)
        }
        for tag in (try? context.fetch(FetchDescriptor<Tag>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where (tag.requests ?? []).isEmpty {
            context.delete(tag)
        }
        for requestBatch in (try? context.fetch(FetchDescriptor<RequestBatch>(predicate: #Predicate { $0.importBatchID == id }))) ?? []
        where requestBatch.requestList.isEmpty {
            context.delete(requestBatch)
        }

        batch.state = .reverted
        batch.revertedAt = .now
        batch.resumeData = nil
        try? context.save()
        context.undoManager = undoManager
        undoManager?.removeAllActions()

        workflow.rescheduleNotifications(context: context)
        // Files last, after every use of the context: once the records are
        // gone nothing waits on this, and the context may not outlive it.
        for bookmark in linked { attachmentStore.releaseReferencedFile(bookmarkData: bookmark) }
        await attachmentStore.removeFiles(atRelativePaths: paths.filter { !$0.isEmpty })
    }

    /// Every import, newest first.
    func history(context: ModelContext) -> [ImportBatch] {
        (try? context.fetch(FetchDescriptor<ImportBatch>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? []
    }

    // MARK: Helpers

    /// The mergeable fields that already hold a value on `request`.
    static func filledFields(of request: RecordsRequest) -> Set<ImportField> {
        var filled: Set<ImportField> = []
        func check(_ field: ImportField, _ isFilled: Bool) { if isFilled { filled.insert(field) } }
        check(.requestText, !request.requestText.isEmpty)
        check(.confirmationNumber, !request.confirmationNumber.isEmpty)
        check(.submittedDate, request.submittedAt != nil)
        check(.dueDate, request.statutoryDueAt != nil || request.overrideDueAt != nil)
        check(.completedDate, request.completedAt != nil)
        check(.acknowledgedDate, request.acknowledgedAt != nil)
        check(.responseDate, request.lastReplyAt != nil)
        check(.custodianName, !request.custodianName.isEmpty)
        check(.municipality, !request.municipality.isEmpty)
        check(.county, !request.county.isEmpty)
        check(.referenceURL, !request.referenceURLString.isEmpty)
        check(.recordsReceived, !request.recordsReceivedSummary.isEmpty)
        check(.assignedTo, !request.assignedTo.isEmpty)
        // A status is only "empty" while the request is still a draft, and
        // the method only when the request was never sent.
        check(.statusName, request.statusKey != BuiltInStatus.draft.rawValue)
        check(.submissionMethod, request.submittedAt != nil)
        return filled
    }

    private func restoreFields(_ changes: [ImportFieldChange], context: ModelContext) {
        guard !changes.isEmpty else { return }
        let uids = Set(changes.map(\.requestUID))
        let requests = ((try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []).filter { uids.contains($0.uid) }
        let byUID = Dictionary(requests.map { ($0.uid, $0) }) { first, _ in first }
        // Newest change first, so a field filled twice ends at its original.
        for change in changes.reversed() {
            guard let request = byUID[change.requestUID], let field = ImportField(rawValue: change.field) else { continue }
            RequestRowWriter.restore(field, to: change.previous, on: request)
            request.updatedAt = .now
        }
    }
}
