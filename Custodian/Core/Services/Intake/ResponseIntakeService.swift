//
//  ResponseIntakeService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Response intake: a reply dropped on a request is filed exactly as any
//  other file is, then read (`ReplyReader`), and what it would change
//  waits here as a suggestion until the user reviews it. Reading never
//  writes. `apply` makes only the changes the user accepted, each through
//  the same `RequestWorkflowService` step its own sheet uses, so the
//  timeline, deadlines, reminders and Undo follow as they always do.
//
//  Suggestions live in memory. They are a convenience, not a record: any
//  filed document can be read again from its context menu.
//

import Foundation
import SwiftData

/// A request and the replies waiting to be reviewed on it: what the
/// review sheet is opened with.
struct ReplyReview: Identifiable {
    let id = UUID()
    let request: RecordsRequest
    let readings: [ReplyReading]
}

@MainActor
@Observable
final class ResponseIntakeService {
    private let workflow: RequestWorkflowService
    private let deadlineEngine: DeadlineEngine
    private let statusCatalog: StatusCatalog
    private let attachmentStore: AttachmentStore

    /// Replies read and not yet reviewed, by request (`uid`).
    private var waiting: [UUID: [ReplyReading]] = [:]
    /// Dropped files whose text hasn't been recognized yet.
    @ObservationIgnored private var awaitingText: Set<PersistentIdentifier> = []

    init(
        workflow: RequestWorkflowService,
        deadlineEngine: DeadlineEngine,
        statusCatalog: StatusCatalog,
        attachmentStore: AttachmentStore
    ) {
        self.workflow = workflow
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
        self.attachmentStore = attachmentStore
    }

    // MARK: Reading

    /// The request as a reply is read against it.
    func facts(for request: RecordsRequest) -> ReplyFacts {
        ReplyFacts(
            lawID: request.lawID,
            submittedAt: request.submittedAt,
            statutoryDueAt: request.statutoryDueAt,
            effectiveDueAt: request.effectiveDueDate,
            extendedDueAt: request.extendedDueAt,
            agencyStatedDueAt: request.agencyStatedDueAt,
            acknowledgedAt: request.acknowledgedAt,
            isResolved: !statusCatalog.isOpen(request.statusKey),
            statusKey: request.statusKey,
            feeAmounts: request.feeList.map(\.amount),
            exemptionCodes: request.exemptionList.map(\.code)
        )
    }

    /// What a filed document proposes for its request. Nil while its text
    /// hasn't been recognized, when it has none, or when it isn't filed
    /// on a request.
    func reading(of attachment: Attachment) -> ReplyReading? {
        guard let request = attachment.request, attachment.ocrState == .completed, !attachment.ocrText.isEmpty else {
            return nil
        }
        let document = ReplyDocument(
            name: attachment.fileName, text: attachment.ocrText, isEmail: attachment.category == .email
        )
        return ReplyReader(deadlineEngine: deadlineEngine).read(document, facts: facts(for: request))
    }

    /// What a filed email proposes for its request. Mail the requester
    /// sent proposes nothing.
    func reading(of email: EmailMessage) -> ReplyReading? {
        guard let request = email.request, email.direction == .incoming else { return nil }
        var text = [email.subject, email.bodyPreview].joined(separator: "\n")
        if !email.storedFileRelativePath.isEmpty,
           let data = try? Data(contentsOf: attachmentStore.url(forRelativePath: email.storedFileRelativePath)) {
            text = EMLParser.searchableText(data: data)
        }
        let document = ReplyDocument(name: email.displaySubject, text: text, isEmail: true, date: email.sentAt)
        return ReplyReader(deadlineEngine: deadlineEngine).read(document, facts: facts(for: request))
    }

    // MARK: Files dropped on a request

    /// Files `urls` on `request` (the same step as Add Files), then reads
    /// each new document. Emails are read at once; other files when their
    /// text has been recognized. What they propose waits in
    /// `suggestions(for:)`.
    func attachReplies(_ urls: [URL], to request: RecordsRequest, context: ModelContext) async {
        let attachmentsBefore = Set(request.attachmentList.map(\.persistentModelID))
        let emailsBefore = Set(request.emailList.map(\.persistentModelID))
        await workflow.attachFiles(urls, to: request, context: context)
        guard request.modelContext != nil, !request.isDeleted else { return }

        for email in request.emailsByDate where !emailsBefore.contains(email.persistentModelID) {
            offer(reading(of: email), for: request)
        }
        for attachment in request.attachmentsByDate where !attachmentsBefore.contains(attachment.persistentModelID) {
            if attachment.ocrState == .completed {
                offer(reading(of: attachment), for: request)
            } else if attachment.category.supportsTextExtraction {
                awaitingText.insert(attachment.persistentModelID)
            }
        }
    }

    /// Called when a document's text has been recognized (wired in
    /// `AppEnvironment`): a dropped file waiting for its text is read now.
    func textExtracted(for attachment: Attachment) {
        guard awaitingText.remove(attachment.persistentModelID) != nil, let request = attachment.request else { return }
        offer(reading(of: attachment), for: request)
    }

    private func offer(_ reading: ReplyReading?, for request: RecordsRequest) {
        guard let reading, !reading.proposals.isEmpty else { return }
        waiting[request.uid, default: []].append(reading)
    }

    // MARK: Suggestions

    /// Replies dropped on `request` that propose changes nobody has
    /// reviewed yet.
    func suggestions(for request: RecordsRequest) -> [ReplyReading] {
        waiting[request.uid] ?? []
    }

    /// Sets a request's suggestions aside without applying anything.
    func dismissSuggestions(for request: RecordsRequest) {
        waiting[request.uid] = nil
    }

    private func discard(_ reading: ReplyReading, for request: RecordsRequest) {
        guard var readings = waiting[request.uid] else { return }
        readings.removeAll { $0.id == reading.id }
        waiting[request.uid] = readings.isEmpty ? nil : readings
    }

    // MARK: Applying

    /// Makes the changes the user accepted, each through its workflow
    /// step and dated the day of the reply, and names the document they
    /// came from. Returns how many were made.
    @discardableResult
    func apply(
        _ proposals: [ReplyProposal],
        from reading: ReplyReading,
        to request: RecordsRequest,
        context: ModelContext
    ) -> Int {
        let day = reading.replyDate
        let source = "From “\(reading.documentName)”"
        var applied = 0
        for proposal in proposals.sorted(by: { $0.change.order < $1.change.order }) {
            switch proposal.change {
            case .acknowledge:
                workflow.recordReply(request, kind: .acknowledgement, on: day, summary: source, context: context)
            case .extend(let until, let tierID):
                let tier = deadlineEngine.lawRegistry.law(id: request.lawID)?.extensionTiers.first { $0.id == tierID }
                workflow.grantExtension(
                    request, until: until, tier: tier, noticeOn: tier == nil ? nil : day,
                    note: "New response date: \(Formatters.date.string(from: until)). \(source).",
                    on: day, context: context
                )
            case .statedDue(let date):
                workflow.setAgencyStatedDueDate(request, to: date, source: source, on: day, context: context)
            case .fee(let amount, let kind):
                workflow.addFee(amount: amount, kind: kind, note: source, on: day, to: request, context: context)
            case .exemption(let code, let name):
                workflow.recordExemption(code: code, name: name, on: request, detail: source, claimedOn: day, context: context)
            case .release(let inFull, let inPart, let withheld):
                let entry = try? workflow.recordRelease(
                    receivedOn: day, pagesReleasedInFull: inFull, pagesReleasedInPart: inPart,
                    pagesWithheld: withheld, note: source, to: request, context: context
                )
                if entry == nil { continue }
            case .respond(let outcome):
                workflow.recordResponse(request, outcome: outcome, summary: "", on: day, context: context)
            }
            applied += 1
        }
        if applied > 0 {
            discard(reading, for: request)
        }
        return applied
    }
}
