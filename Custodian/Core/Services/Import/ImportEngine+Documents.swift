//
//  ImportEngine+Documents.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Document imports: scan (read-only, off the main actor), review, then
//  file. Filing stamps every attachment, email, timeline entry and fee
//  with the batch, saves every few dozen items so a quit loses little,
//  and keeps the plan on the batch so the import can carry on at the
//  next launch. Files already in Custodian (same SHA-256) are never filed
//  twice, which is also what makes resuming safe.
//

import Foundation
import Observation
import SwiftData
import UniformTypeIdentifiers

/// The state of the document import on screen: scanning, waiting for the
/// user's review, filing, or done. One at a time.
@MainActor
@Observable
final class DocumentImportProgress {
    enum Phase: Equatable {
        case scanning
        case reviewing
        case importing
        case finished
        case cancelled
    }

    var phase: Phase = .scanning
    var found = 0
    var examined = 0
    var imported = 0
    var total = 0
    var currentName = ""
    /// "name: reason" for each file that couldn't be filed.
    var failures: [String] = []
    var plan: DocumentImportPlan?
    var decisions = DocumentImportDecisions()
    var options = DocumentImportOptions()
    var batchID: UUID?

    @ObservationIgnored var task: Task<Void, Never>?

    var fractionComplete: Double {
        switch phase {
        case .scanning: found == 0 ? 0 : Double(examined) / Double(found)
        case .importing: total == 0 ? 0 : Double(imported) / Double(total)
        case .reviewing, .finished, .cancelled: 1
        }
    }

    func cancel() { task?.cancel() }

    fileprivate func update(_ scan: DocumentScanProgress) {
        found = scan.found
        examined = scan.examined
        currentName = scan.currentName
    }
}

/// Reads import items' bytes away from the main actor, keeping the zip
/// or email in use open between items.
private actor DocumentSourceReader {
    private var reader: DocumentScanner.Reader

    init(roots: [URL]) { reader = DocumentScanner.Reader(roots: roots) }

    func data(of source: DocumentItemSource) throws -> Data? { try reader.data(of: source) }

    nonisolated func fileURL(of source: DocumentItemSource, roots: [URL]) -> URL? {
        guard roots.indices.contains(source.root) else { return nil }
        return source.path.reduce(roots[source.root]) { $0.appending(path: $1) }
    }

    func emailMessageData(of source: DocumentItemSource, fileName: String, roots: [URL]) throws -> Data {
        let raw = try reader.data(of: source)
            ?? Data(contentsOf: fileURL(of: source, roots: roots) ?? URL(fileURLWithPath: "/"))
        return MailFile.messageData(from: raw, fileExtension: (fileName as NSString).pathExtension)
    }
}

extension ImportEngine {
    // MARK: Scanning

    /// What the matcher knows about the library.
    func requestFacts(context: ModelContext) -> [RequestFacts] {
        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        return requests.map { request in
            RequestFacts(
                uid: request.uid,
                title: request.displayTitle,
                agencyName: request.agency?.name ?? request.municipality,
                confirmationNumber: request.confirmationNumber,
                filedAt: request.submittedAt,
                closedAt: request.completedAt,
                messageIDs: request.emailList.map(\.messageID).filter { !$0.isEmpty },
                emailSubjects: request.emailList.map(\.subject).filter { !$0.isEmpty }
            )
        }
    }

    /// SHA-256 of every document and email already in Custodian, with a
    /// line saying where it is. Fingerprints files added before imports
    /// existed first.
    func existingDocumentHashes(context: ModelContext) async -> [String: String] {
        await backfillHashes(context: context)
        var hashes: [String: String] = [:]
        for attachment in (try? context.fetch(FetchDescriptor<Attachment>())) ?? [] where !attachment.sha256.isEmpty {
            hashes[attachment.sha256] = attachment.request.map { "on “\($0.displayTitle)”" } ?? "in the Inbox"
        }
        for email in (try? context.fetch(FetchDescriptor<EmailMessage>())) ?? [] where !email.sha256.isEmpty {
            hashes[email.sha256] = email.request.map { "on “\($0.displayTitle)”" } ?? "in the Inbox"
        }
        return hashes
    }

    /// Fingerprints stored files that have none yet (added before V6).
    /// The app's own bookkeeping: saved at once, never on the Undo menu.
    func backfillHashes(context: ModelContext) async {
        let store = attachmentStore
        let attachments = ((try? context.fetch(FetchDescriptor<Attachment>())) ?? [])
            .filter { $0.sha256.isEmpty && !$0.relativePath.isEmpty }
        let emails = ((try? context.fetch(FetchDescriptor<EmailMessage>())) ?? [])
            .filter { $0.sha256.isEmpty && !$0.storedFileRelativePath.isEmpty }
        guard !attachments.isEmpty || !emails.isEmpty else { return }
        let paths = attachments.map(\.relativePath) + emails.map(\.storedFileRelativePath)
        let hashes = await Self.hashStoredFiles(paths.map { store.url(forRelativePath: $0) })
        context.saveWithoutUndo {
            for (attachment, hash) in zip(attachments, hashes) where !hash.isEmpty { attachment.sha256 = hash }
            for (email, hash) in zip(emails, hashes.dropFirst(attachments.count)) where !hash.isEmpty { email.sha256 = hash }
        }
    }

    @concurrent
    private static func hashStoredFiles(_ urls: [URL]) async -> [String] {
        urls.map { (try? FileHasher.sha256(ofFileAt: $0)) ?? "" }
    }

    /// Scans what the user chose and returns the plan, reporting progress
    /// on `progress`. Nothing is written. Returns nil when cancelled.
    func planDocuments(
        _ urls: [URL],
        options: DocumentImportOptions,
        progress: DocumentImportProgress,
        context: ModelContext
    ) async -> DocumentImportPlan? {
        progress.phase = .scanning
        progress.options = options
        let bookmarks = urls.map { url in
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            return (try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)) ?? Data()
        }
        let hashes = await existingDocumentHashes(context: context)
        let facts = requestFacts(context: context)
        let enumerated = await Self.enumerate(urls)
        progress.found = enumerated.count
        let items = await DocumentScanner.examine(
            enumerated,
            roots: urls,
            requests: facts,
            existingHashes: hashes,
            readScans: options.readScans,
            isCancelled: { Task.isCancelled },
            progress: { update in Task { @MainActor in progress.update(update) } }
        )
        guard !Task.isCancelled else {
            progress.phase = .cancelled
            return nil
        }
        let plan = DocumentImportPlan(rootBookmarks: bookmarks, rootNames: urls.map(Self.rootName), items: items)
        progress.plan = plan
        progress.found = items.count
        progress.examined = items.count
        progress.phase = .reviewing
        return plan
    }

    @concurrent
    private static func enumerate(_ urls: [URL]) async -> [DocumentImportItem] {
        DocumentScanner.enumerate(roots: urls)
    }

    private static func rootName(_ url: URL) -> String {
        url.hasDirectoryPath ? "Folder “\(url.lastPathComponent)”" : url.lastPathComponent
    }

    // MARK: Filing

    /// Files the plan as decided and returns the batch (completed, or
    /// cancelled with what was filed so far kept). Register the undo with
    /// `registerUndo(for:context:)` once this returns.
    @discardableResult
    func importDocuments(
        plan: DocumentImportPlan,
        decisions: DocumentImportDecisions,
        options: DocumentImportOptions,
        progress: DocumentImportProgress,
        context: ModelContext
    ) async -> ImportBatch {
        let batch = ImportBatch(kind: .documents, sourceSummary: plan.sourceSummary)
        batch.resumeData = try? JSONEncoder().encode(DocumentImportResume(plan: plan, decisions: decisions, options: options))
        context.saveWithoutUndo { context.insert(batch) }
        await file(plan: plan, decisions: decisions, options: options, into: batch, progress: progress, context: context)
        return batch
    }

    /// Imports a quit interrupted: still marked running, plan kept.
    func interruptedImports(context: ModelContext) -> [ImportBatch] {
        let running = ImportBatchState.running.rawValue
        let batches = (try? context.fetch(FetchDescriptor<ImportBatch>(predicate: #Predicate { $0.stateRaw == running }))) ?? []
        return batches.filter { $0.resumeData != nil }
    }

    /// Carries on an interrupted import. Items already filed are found by
    /// their fingerprint and passed over.
    func resume(_ batch: ImportBatch, progress: DocumentImportProgress, context: ModelContext) async {
        guard let data = batch.resumeData,
              let resume = try? JSONDecoder().decode(DocumentImportResume.self, from: data) else {
            context.saveWithoutUndo { batch.state = .cancelled }
            return
        }
        progress.plan = resume.plan
        progress.decisions = resume.decisions
        progress.options = resume.options
        await file(plan: resume.plan, decisions: resume.decisions, options: resume.options,
                   into: batch, progress: progress, context: context)
    }

    /// Marks imports that can't carry on (no plan kept) as stopped, so
    /// Import History never shows one running forever.
    func closeAbandonedImports(context: ModelContext) {
        let running = ImportBatchState.running.rawValue
        let batches = (try? context.fetch(FetchDescriptor<ImportBatch>(predicate: #Predicate { $0.stateRaw == running }))) ?? []
        let abandoned = batches.filter { $0.resumeData == nil }
        guard !abandoned.isEmpty else { return }
        context.saveWithoutUndo {
            for batch in abandoned { batch.state = .cancelled; batch.finishedAt = batch.finishedAt ?? .now }
        }
    }

    private func file(
        plan: DocumentImportPlan,
        decisions: DocumentImportDecisions,
        options: DocumentImportOptions,
        into batch: ImportBatch,
        progress: DocumentImportProgress,
        context: ModelContext
    ) async {
        let undoManager = context.undoManager
        context.undoManager = nil
        defer {
            context.undoManager = undoManager
            undoManager?.removeAllActions()
        }
        progress.phase = .importing
        progress.batchID = batch.uid
        progress.imported = 0
        progress.total = plan.items.count(where: { plan.placement(of: $0, decisions: decisions) != .skip })

        let roots = plan.rootBookmarks.map(Self.resolveBookmark)
        let accessing = roots.map { $0?.startAccessingSecurityScopedResource() ?? false }
        defer { for (root, open) in zip(roots, accessing) where open { root?.stopAccessingSecurityScopedResource() } }
        let rootURLs = roots.map { $0 ?? URL(fileURLWithPath: "/nonexistent") }
        let reader = DocumentSourceReader(roots: rootURLs)

        let requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        let byUID = Dictionary(requests.map { ($0.uid, $0) }) { first, _ in first }
        var present = Set(((try? context.fetch(FetchDescriptor<Attachment>())) ?? []).map(\.sha256))
        present.formUnion(((try? context.fetch(FetchDescriptor<EmailMessage>())) ?? []).map(\.sha256))
        present.remove("")

        var filed: [Attachment] = []
        var changes = batch.fieldChanges
        var sinceSave = 0
        for item in plan.items {
            if Task.isCancelled { break }
            let placement = plan.placement(of: item, decisions: decisions)
            if placement == .skip {
                if let problem = item.problem {
                    batch.failures += 1
                    batch.failureLog += (batch.failureLog.isEmpty ? "" : "\n") + "\(item.fileName): \(problem)"
                } else {
                    batch.skipped += 1
                }
                continue
            }
            progress.currentName = item.fileName
            defer { progress.imported += 1 }
            guard !present.contains(item.sha256) else { continue }
            var request: RecordsRequest?
            if case .request(let uid) = placement {
                request = byUID[uid]
            }
            do {
                if item.isEmail, let request {
                    try await fileEmail(item, on: request, reader: reader, roots: rootURLs, batch: batch, context: context)
                    batch.emailsAdded += 1
                } else {
                    let attachment = try await fileDocument(item, options: options, reader: reader, roots: rootURLs)
                    attachment.importBatchID = batch.uid
                    attachment.needsReview = plan.needsReview(item, decisions: decisions)
                    attachment.matchNote = decisions.placements[item.id] == nil ? item.match.reason : "Filed by you."
                    attachment.request = request
                    context.insert(attachment)
                    if let request { addEvent(.attachmentAdded, detail: attachment.fileName, to: request, batch: batch, context: context) }
                    filed.append(attachment)
                    batch.documentsAdded += 1
                    if attachment.needsReview { batch.needsReview += 1 }
                    // A portfolio is filed as the documents inside it.
                    for other in await workflow.portfolios.unpackIfPortfolio(attachment, context: context).addedAttachments {
                        if let request { addEvent(.attachmentAdded, detail: other.fileName, to: request, batch: batch, context: context) }
                        present.insert(other.sha256)
                        filed.append(other)
                        batch.documentsAdded += 1
                        if other.needsReview { batch.needsReview += 1 }
                    }
                }
                present.insert(item.sha256)
                if let request, let accepted = decisions.acceptedSuggestions[item.id] {
                    changes += apply(accepted, from: item, to: request, batch: batch, context: context)
                }
            } catch {
                batch.failures += 1
                let line = "\(item.fileName): \(error.localizedDescription)"
                batch.failureLog += (batch.failureLog.isEmpty ? "" : "\n") + line
                progress.failures.append(line)
            }
            sinceSave += 1
            if sinceSave >= 25 {
                batch.fieldChanges = changes
                try? context.save()
                sinceSave = 0
            }
        }

        batch.fieldChanges = changes
        batch.state = Task.isCancelled ? .cancelled : .completed
        batch.finishedAt = .now
        batch.resumeData = nil
        try? context.save()
        progress.phase = Task.isCancelled ? .cancelled : .finished
        progress.currentName = ""
        for attachment in filed { ocr.enqueue(attachment) }
        workflow.rescheduleNotifications(context: context)
    }

    private static func resolveBookmark(_ data: Data) -> URL? {
        guard !data.isEmpty else { return nil }
        var stale = false
        return try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    /// Stores one document's bytes (copied, or linked when the user chose
    /// that and the file stands on its own on disk) as a new attachment.
    private func fileDocument(
        _ item: DocumentImportItem,
        options: DocumentImportOptions,
        reader: DocumentSourceReader,
        roots: [URL]
    ) async throws -> Attachment {
        let stored: StoredFile
        if let data = try await reader.data(of: item.source) {
            stored = try await attachmentStore.store(
                data: data, fileName: MailFile.sanitizedFileName(item.fileName),
                contentType: UTType(filenameExtension: (item.fileName as NSString).pathExtension)
            )
        } else if let url = reader.fileURL(of: item.source, roots: roots) {
            stored = try await attachmentStore.importFile(at: url, mode: options.storageMode)
        } else {
            throw CocoaError(.fileNoSuchFile)
        }
        let attachment = workflow.makeAttachment(from: stored)
        attachment.fileName = item.displayName
        attachment.originalFileName = item.displayName == item.fileName ? "" : item.fileName
        attachment.sha256 = item.sha256
        attachment.documentKind = item.kind
        attachment.originalModifiedAt = item.modifiedAt
        if item.isEmail { attachment.contentTypeIdentifier = UTType.emailMessage.identifier }
        return attachment
    }

    /// Files an email as correspondence on `request`, keeping the original.
    private func fileEmail(
        _ item: DocumentImportItem,
        on request: RecordsRequest,
        reader: DocumentSourceReader,
        roots: [URL],
        batch: ImportBatch,
        context: ModelContext
    ) async throws {
        let data = try await reader.emailMessageData(of: item.source, fileName: item.fileName, roots: roots)
        let name = ((item.fileName as NSString).deletingPathExtension as NSString).appendingPathExtension("eml") ?? item.fileName
        let stored = try await attachmentStore.store(data: data, fileName: MailFile.sanitizedFileName(name), contentType: .emailMessage)
        let message = makeEmail(from: data, relativePath: stored.relativePath)
        message.importBatchID = batch.uid
        message.request = request
        context.insert(message)
        addEvent(.emailLinked, detail: message.displaySubject, at: message.sentAt, to: request, batch: batch, context: context)
    }

    private func makeEmail(from data: Data, relativePath: String) -> EmailMessage {
        let parsed = EMLParser.parse(data: data)
        let message = EmailMessage(subject: parsed.subject, sender: parsed.from, recipients: parsed.to)
        message.sentAt = parsed.date
        message.bodyPreview = parsed.bodyPreview
        message.storedFileRelativePath = relativePath
        message.messageID = parsed.messageID
        message.inReplyTo = parsed.inReplyTo
        message.references = parsed.references.joined(separator: " ")
        message.sha256 = FileHasher.sha256(of: data)
        let me = settings.requesterEmail
        message.direction = !me.isEmpty && parsed.from.localizedCaseInsensitiveContains(me) ? .outgoing : .incoming
        return message
    }

    private func addEvent(
        _ kind: TimelineEventKind,
        title: String = "",
        detail: String,
        at date: Date? = nil,
        to request: RecordsRequest,
        batch: ImportBatch? = nil,
        context: ModelContext
    ) {
        let event = TimelineEvent(kind: kind, title: title, detail: detail, occurredAt: date ?? .now)
        event.importBatchID = batch?.uid
        event.request = request
        context.insert(event)
        request.updatedAt = .now
    }

    /// Applies the updates the user accepted for one document, recording
    /// every field it changes so reverting the import puts them back.
    private func apply(
        _ suggestions: [DocumentSuggestion],
        from item: DocumentImportItem,
        to request: RecordsRequest,
        batch: ImportBatch,
        context: ModelContext
    ) -> [ImportFieldChange] {
        var changes: [ImportFieldChange] = []
        func set(_ field: ImportField, _ change: () -> Void) {
            changes.append(ImportFieldChange(
                requestUID: request.uid, field: field.rawValue,
                previous: RequestRowWriter.currentValue(of: field, on: request)
            ))
            change()
        }
        let source = "From “\(item.displayName)”"
        for suggestion in suggestions {
            switch suggestion {
            case .markAcknowledged(let date):
                set(.acknowledgedDate) { request.acknowledgedAt = date }
                if request.statusKey == BuiltInStatus.submitted.rawValue || request.statusKey == BuiltInStatus.awaitingResponse.rawValue {
                    set(.statusName) { request.statusKey = BuiltInStatus.acknowledged.rawValue }
                }
                addEvent(.acknowledged, detail: source, at: date, to: request, batch: batch, context: context)
            case .addFee(let amount):
                let fee = FeeRecord(amount: amount, kind: .charged, note: source, incurredAt: item.date ?? .now)
                fee.importBatchID = batch.uid
                fee.request = request
                context.insert(fee)
                addEvent(.feeRecorded, detail: "\(FeeKind.charged.displayName): \(Formatters.currencyText(amount))",
                         at: item.date, to: request, batch: batch, context: context)
            case .markDenied(let date):
                set(.statusName) { request.statusKey = BuiltInStatus.denied.rawValue }
                set(.completedDate) { request.completedAt = date }
                set(.responseDate) { request.lastReplyAt = date }
                addEvent(.denied, detail: source, at: date, to: request, batch: batch, context: context)
            case .recordResponse(let date):
                set(.responseDate) { request.lastReplyAt = date }
                addEvent(.responseReceived, detail: source, at: date, to: request, batch: batch, context: context)
            }
        }
        return changes
    }

    // MARK: Review tray

    /// Files a document from the review tray (or moves it back to the
    /// Inbox with `request` nil). An email filed on a request becomes
    /// correspondence. A person decided, so it no longer needs review.
    func file(_ attachment: Attachment, on request: RecordsRequest?, context: ModelContext) async {
        defer { workflow.rescheduleNotifications(context: context) }
        if let request, attachment.contentTypeIdentifier == UTType.emailMessage.identifier, !attachment.relativePath.isEmpty,
           let data = try? Data(contentsOf: attachmentStore.url(forRelativePath: attachment.relativePath)) {
            // A delete with undo attached can trap SwiftData (see
            // RequestWorkflowService.deleteEndingUndoHistory): detach it.
            let undoManager = context.undoManager
            context.undoManager = nil
            let message = makeEmail(from: data, relativePath: attachment.relativePath)
            message.importBatchID = attachment.importBatchID
            message.request = request
            context.insert(message)
            addEvent(.emailLinked, detail: message.displaySubject, at: message.sentAt, to: request, context: context)
            context.delete(attachment)
            try? context.save()
            context.undoManager = undoManager
            undoManager?.removeAllActions()
            return
        }
        attachment.request = request
        attachment.needsReview = request == nil
        attachment.matchNote = request == nil ? "Moved to the Inbox." : "Filed by you."
        try? context.saveForUndo()
        if let undoManager = context.undoManager, undoManager.groupingLevel > 0 {
            undoManager.setActionName(request == nil ? "Move to Inbox" : "File Document")
        }
    }

    /// Confirms an import's guess: the document stays where it is.
    func confirmPlacement(of attachment: Attachment, context: ModelContext) {
        attachment.needsReview = false
        try? context.saveForUndo()
        if let undoManager = context.undoManager, undoManager.groupingLevel > 0 {
            undoManager.setActionName("Confirm Document")
        }
    }

    // MARK: One-step imports (Shortcuts, assistants)

    /// Scans and files without a review step: confident and likely matches
    /// are filed (the likely ones flagged), the rest go to the Inbox, and
    /// no suggestion is applied. Returns nil when cancelled.
    func importDocumentsAutomatically(_ urls: [URL], options: DocumentImportOptions, context: ModelContext) async -> ImportBatch? {
        let progress = DocumentImportProgress()
        guard let plan = await planDocuments(urls, options: options, progress: progress, context: context) else { return nil }
        let batch = await importDocuments(plan: plan, decisions: DocumentImportDecisions(), options: options,
                                          progress: progress, context: context)
        registerUndo(for: batch, context: context)
        return batch
    }

    /// Attaches files to one request, with the import's fingerprinting
    /// (the same file is never attached twice), classification and undo.
    func attach(_ urls: [URL], to request: RecordsRequest, options: DocumentImportOptions, context: ModelContext) async -> ImportBatch? {
        let progress = DocumentImportProgress()
        guard let plan = await planDocuments(urls, options: options, progress: progress, context: context) else { return nil }
        var decisions = DocumentImportDecisions()
        for item in plan.items where item.isImportable { decisions.placements[item.id] = .request(request.uid) }
        let batch = await importDocuments(plan: plan, decisions: decisions, options: options, progress: progress, context: context)
        registerUndo(for: batch, context: context)
        return batch
    }
}
