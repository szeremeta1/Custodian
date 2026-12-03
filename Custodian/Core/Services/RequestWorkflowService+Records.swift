//
//  RequestWorkflowService+Records.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Corrections to a request's record that aren't lifecycle steps: the day
//  it was filed or received, the agency's interim replies, its register
//  number, stopping and restarting the statutory clock, its agency and
//  law, and moving files on and off it. The inspector, the Request menu
//  and assistants all come here, so the timeline and deadlines follow
//  the same way whoever makes the change.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers

/// An agency's reply that doesn't settle the request. Raw values are what
/// assistants pass; never change one.
nonisolated enum InterimReplyKind: String, CaseIterable, Identifiable, Sendable {
    case acknowledgement
    case feeNotice = "fee-notice"
    case clarification
    case extensionNotice = "extension-notice"
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .acknowledgement: "Acknowledgement"
        case .feeNotice: "Fee Notice"
        case .clarification: "Clarification Request"
        case .extensionNotice: "Extension Notice"
        case .other: "Reply"
        }
    }
}

/// Why a correction couldn't be made, in words for the user.
nonisolated struct RecordCorrectionError: Error, LocalizedError, Sendable {
    var message: String
    var errorDescription: String? { message }
}

extension RequestWorkflowService {
    // MARK: Filed and received dates

    /// Corrects the day a request was filed and works its statutory due
    /// date out again. Unlike Mark Submitted it leaves the status alone:
    /// it fixes the record, it isn't a new step.
    func correctFiledDate(_ request: RecordsRequest, to date: Date, context: ModelContext) {
        let previous = request.submittedAt
        request.submittedAt = date
        recomputeStatutoryDue(request)
        request.updatedAt = .now
        appendEvent(
            .custom, to: request, title: "Filed Date Corrected",
            detail: "Filed \(Formatters.date.string(from: date))"
                + (previous.map { " (was \(Formatters.date.string(from: $0)))" } ?? "")
                + ". Response due \(request.statutoryDueAt.map { Formatters.date.string(from: $0) } ?? "unknown")."
        )
        SeedService.repairCreatedEventOrder(of: request)
        save(context, undoName: "Correct Filed Date")
        rescheduleNotifications(context: context)
    }

    /// Records (or with nil clears) the day the agency received the
    /// request. The statutory clock runs from it when it's set.
    func setAgencyReceivedDate(_ request: RecordsRequest, to date: Date?, context: ModelContext) {
        request.agencyReceivedAt = date
        recomputeStatutoryDue(request)
        request.updatedAt = .now
        appendEvent(
            .custom, to: request,
            title: date == nil ? "Received Date Cleared" : "Received by Agency",
            detail: (date.map { "Received \(Formatters.date.string(from: $0)). " } ?? "")
                + "Response due \(request.statutoryDueAt.map { Formatters.date.string(from: $0) } ?? "unknown")."
        )
        save(context, undoName: "Change Received Date")
        rescheduleNotifications(context: context)
    }

    /// The statutory due date from the day the clock starts, plus the
    /// business days any finished clock stop added.
    func recomputeStatutoryDue(_ request: RecordsRequest) {
        guard let due = deadlineEngine.statutoryDueDate(for: request) else {
            request.statutoryDueAt = nil
            return
        }
        let paused = request.clockPauseList.reduce(0) { $0 + ($1.isOpen ? 0 : $1.businessDaysAdded) }
        request.statutoryDueAt = deadlineEngine.shifting(due, byBusinessDays: paused, lawID: request.lawID, closures: request.agencyClosures)
    }

    /// Works out the statutory due date of every filed, open request to
    /// `agency` again, after its closed days changed. Each request whose
    /// date moves gets a timeline entry saying why. Extended and
    /// hand-set dates are the agency's and the user's own and stay.
    /// Returns the requests whose statutory date moved.
    @discardableResult
    func recomputeDeadlines(for agency: Agency, context: ModelContext) -> [RecordsRequest] {
        var moved: [RecordsRequest] = []
        for request in agency.requestList where request.submittedAt != nil && statusCatalog.isOpen(request.statusKey) {
            let before = request.statutoryDueAt
            recomputeStatutoryDue(request)
            guard request.statutoryDueAt != before else { continue }
            request.updatedAt = .now
            appendEvent(
                .custom, to: request, title: "Due Date Recounted",
                detail: "\(agency.displayName)'s closed days changed. Response due \(request.statutoryDueAt.map { Formatters.date.string(from: $0) } ?? "unknown")"
                    + (before.map { " (was \(Formatters.date.string(from: $0)))" } ?? "") + "."
            )
            moved.append(request)
        }
        if !moved.isEmpty {
            save(context, undoName: "Change Closed Days")
            rescheduleNotifications(context: context)
        }
        return moved
    }

    // MARK: Interim replies

    /// Records a reply that doesn't settle the request (an
    /// acknowledgement, a fee notice, a clarification): moves the last
    /// reply date and logs it. An acknowledgement of a submitted request
    /// also marks it acknowledged, as the status menu would.
    func recordReply(
        _ request: RecordsRequest,
        kind: InterimReplyKind,
        on date: Date,
        summary: String = "",
        confirmationNumber: String = "",
        context: ModelContext
    ) {
        if request.lastReplyAt.map({ $0 < date }) ?? true {
            request.lastReplyAt = date
        }
        // The agency's own number for the request, from its receipt.
        var summary = summary
        if !confirmationNumber.isEmpty, confirmationNumber != request.confirmationNumber {
            let previous = request.confirmationNumber
            request.confirmationNumber = confirmationNumber
            let line = "Confirmation number \(confirmationNumber)" + (previous.isEmpty ? "." : " (was \(previous)).")
            summary = summary.isEmpty ? line : "\(summary) \(line)"
        }
        request.updatedAt = .now
        if kind == .acknowledgement {
            if request.acknowledgedAt == nil { request.acknowledgedAt = date }
            if request.statusKey == BuiltInStatus.submitted.rawValue {
                request.statusKey = BuiltInStatus.acknowledged.rawValue
            }
            appendEvent(.acknowledged, to: request, detail: summary, occurredAt: date)
        } else {
            appendEvent(.responseReceived, to: request, title: kind.displayName, detail: summary, occurredAt: date)
        }
        save(context, undoName: "Record Reply")
        rescheduleNotifications(context: context)
    }

    /// Sets (or with nil clears) the last reply date by hand.
    func setLastReplyDate(_ request: RecordsRequest, to date: Date?, context: ModelContext) {
        request.lastReplyAt = date
        request.updatedAt = .now
        save(context, undoName: "Change Last Reply")
        // The follow-up date counts from the last reply.
        rescheduleNotifications(context: context)
    }

    /// Records (or with nil clears) the date the agency itself says it
    /// will answer by. It sits beside the statutory due date and never
    /// replaces it; the follow-up date takes the later of the two.
    /// `source` names the letter the date came from.
    func setAgencyStatedDueDate(
        _ request: RecordsRequest,
        to date: Date?,
        source: String = "",
        on eventDate: Date = .now,
        context: ModelContext
    ) {
        request.agencyStatedDueAt = date
        request.updatedAt = .now
        if let date {
            var detail = "The agency says it will respond by \(Formatters.date.string(from: date))."
            if !source.isEmpty { detail += " \(source)." }
            appendEvent(.custom, to: request, title: "Agency Stated a Due Date", detail: detail, occurredAt: eventDate)
        }
        save(context, undoName: "Change Stated Due Date")
        rescheduleNotifications(context: context)
    }

    // MARK: Reference number

    /// Gives a request its reference number ("R-211"), or clears it with
    /// an empty string. Numbers are unique: one already used by another
    /// request is refused.
    func setReferenceNumber(_ request: RecordsRequest, to number: String, context: ModelContext) throws {
        let trimmed = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != request.registerID else { return }
        if let other = requestUsing(referenceNumber: trimmed, except: request, context: context) {
            throw RecordCorrectionError(message: "\(trimmed) is already the reference number of “\(other.displayTitle)”.")
        }
        request.registerID = trimmed
        request.updatedAt = .now
        save(context, undoName: "Change Reference Number")
    }

    /// The request already using `number`, other than `request`; nil for
    /// an empty number.
    func requestUsing(referenceNumber number: String, except request: RecordsRequest? = nil, context: ModelContext) -> RecordsRequest? {
        let key = number.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }
        let all = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        return all.first { $0.uid != request?.uid && ReferenceNumbering.isTaken(key, among: [$0.registerID]) }
    }

    /// The number a new request would get next, or nil when the library
    /// doesn't number its requests.
    func nextReferenceNumber(context: ModelContext) -> String? {
        let all = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        return ReferenceNumbering.next(after: all.map(\.registerID))
    }

    // MARK: Stopping the clock

    /// Stops the statutory clock: no deadline runs, counts or reminds
    /// until it restarts. One stop at a time.
    @discardableResult
    func pauseClock(_ request: RecordsRequest, on date: Date, reason: String, context: ModelContext) throws -> ClockPause {
        guard request.openClockPause == nil else {
            throw RecordCorrectionError(message: "The clock on “\(request.displayTitle)” is already stopped.")
        }
        let pause = ClockPause(startedOn: date, reason: reason)
        pause.request = request
        context.insert(pause)
        request.updatedAt = .now
        appendEvent(.custom, to: request, title: "Clock Stopped", detail: reason, occurredAt: date)
        save(context, undoName: "Stop Clock")
        rescheduleNotifications(context: context)
        return pause
    }

    /// Restarts a stopped clock. The business days it was stopped move
    /// the statutory and extended due dates out by as much; a manual
    /// override stays as the user set it.
    func resumeClock(_ request: RecordsRequest, on date: Date, context: ModelContext) throws {
        guard let pause = request.openClockPause else {
            throw RecordCorrectionError(message: "The clock on “\(request.displayTitle)” isn't stopped.")
        }
        guard deadlineEngine.calendar.startOfDay(for: date) >= deadlineEngine.calendar.startOfDay(for: pause.startedOn) else {
            throw RecordCorrectionError(message: "The clock can't restart before it stopped (\(Formatters.date.string(from: pause.startedOn))).")
        }
        let closures = request.agencyClosures
        let days = deadlineEngine.businessDaysPaused(from: pause.startedOn, to: date, lawID: request.lawID, closures: closures)
        pause.endedOn = date
        pause.businessDaysAdded = days
        if let statutory = request.statutoryDueAt {
            request.statutoryDueAt = deadlineEngine.shifting(statutory, byBusinessDays: days, lawID: request.lawID, closures: closures)
        }
        if let extended = request.extendedDueAt {
            request.extendedDueAt = deadlineEngine.shifting(extended, byBusinessDays: days, lawID: request.lawID, closures: closures)
        }
        request.updatedAt = .now
        let due = request.effectiveDueDate.map { " Response now due \(Formatters.date.string(from: $0))." } ?? ""
        appendEvent(
            .custom, to: request, title: "Clock Restarted",
            detail: "Stopped \(days == 1 ? "1 business day" : "\(days) business days").\(due)",
            occurredAt: date
        )
        save(context, undoName: "Restart Clock")
        rescheduleNotifications(context: context)
    }

    // MARK: Agency and law

    /// Gives a request another agency. A newly assigned agency contributes
    /// its venue defaults, and its law governs a draft (picking the FBI
    /// makes it a FOIA request); after submission the law that computed
    /// the deadline is part of the record and the method it was sent by
    /// stays as it was.
    func changeAgency(of request: RecordsRequest, to agency: Agency?, context: ModelContext) {
        guard agency?.persistentModelID != request.agency?.persistentModelID else { return }
        request.agency = agency
        if let agency {
            let recordedMethod = request.submissionMethodRaw
            request.adoptAgencyDefaults(from: agency)
            if request.submittedAt != nil {
                request.submissionMethodRaw = recordedMethod
            }
        }
        if request.submittedAt == nil {
            let newLawID: String
            if let agencyLaw = agency?.defaultLawID, !agencyLaw.isEmpty {
                newLawID = agencyLaw
            } else {
                newLawID = request.workspace?.defaultLawID ?? NewJerseyOPRA.lawID
            }
            applyLaw(newLawID, to: request)
        } else if statusCatalog.isOpen(request.statusKey) {
            // The new agency's closed days count for an open request.
            recomputeStatutoryDue(request)
        }
        request.updatedAt = .now
        save(context, undoName: "Change Agency")
        rescheduleNotifications(context: context)
    }

    /// Corrects the law of a request that is already filed: it was
    /// recorded under the wrong one (an enquiry to a foreign archive
    /// filed as OPRA). The statutory due date is worked out again under
    /// the right law, or cleared when that law sets none, and the
    /// timeline says what changed. An extension or a date set by hand is
    /// left as it is. `lawID` is a registered law or
    /// `LawRegistry.otherLawID`.
    func correctLaw(of request: RecordsRequest, to lawID: String, reason: String = "", context: ModelContext) {
        guard request.lawID != lawID else { return }
        let name: (String) -> String = { [deadlineEngine] id in
            deadlineEngine.lawRegistry.law(id: id)?.displayName ?? LawRegistry.otherLawName
        }
        let oldName = name(request.lawID)
        let oldDue = request.statutoryDueAt
        applyLaw(lawID, to: request)
        // A tier belongs to the law that defines it.
        if deadlineEngine.lawRegistry.law(id: lawID)?.extensionTiers.contains(where: { $0.id == request.extensionTierID }) != true {
            request.extensionTierID = ""
        }
        recomputeStatutoryDue(request)
        request.updatedAt = .now
        var detail = "\(oldName) → \(name(lawID)). Response due \(request.statutoryDueAt.map { Formatters.date.string(from: $0) } ?? "not set by this law")"
            + (oldDue.map { " (was \(Formatters.date.string(from: $0)))" } ?? "") + "."
        if !reason.isEmpty { detail += " \(reason)" }
        appendEvent(.custom, to: request, title: "Law Corrected", detail: detail)
        save(context, undoName: "Correct Law")
        rescheduleNotifications(context: context)
    }

    /// Changes a draft's law. A submitted request keeps the law its
    /// deadline was computed under.
    func changeLaw(of request: RecordsRequest, to lawID: String, context: ModelContext) throws {
        guard request.submittedAt == nil else {
            throw RecordCorrectionError(message: "A submitted request keeps the law its deadline was computed under.")
        }
        applyLaw(lawID, to: request)
        request.updatedAt = .now
        save(context, undoName: "Change Law")
    }

    private func applyLaw(_ lawID: String, to request: RecordsRequest) {
        guard request.lawID != lawID else { return }
        request.lawID = lawID
        // FOIA-only facts don't belong on requests governed by other laws.
        if lawID != FederalFOIA.lawID {
            request.feeCategoryRaw = ""
            request.expeditedRequested = false
        }
    }

    // MARK: Files handed over whole

    /// Files a file Custodian already holds in a scratch folder (an
    /// assistant's upload) on a request: moved into the store, never read
    /// into memory, fingerprinted with the hash already worked out, then
    /// unpacked if it's a portfolio and queued for text recognition. An
    /// .eml file is filed as correspondence. Ends the undo history, like
    /// any file step. Returns the attachment or email it made, or nil when
    /// it couldn't be stored (the timeline says why).
    func attachStagedFile(
        at url: URL,
        fileName: String,
        sha256: String,
        to request: RecordsRequest,
        context: ModelContext
    ) async -> (any PersistentModel)? {
        defer { context.clearUndoHistory() }
        if (fileName as NSString).pathExtension.lowercased() == "eml" {
            guard let data = try? Data(contentsOf: url) else { return nil }
            try? FileManager.default.removeItem(at: url)
            return await linkEmail(data: data, fileName: fileName, to: request, context: context)
        }
        do {
            let stored = try await attachmentStore.adoptFile(
                at: url, fileName: fileName,
                contentType: UTType(filenameExtension: (fileName as NSString).pathExtension)
            )
            let attachment = makeAttachment(from: stored)
            attachment.sha256 = sha256
            attachment.request = request
            context.insert(attachment)
            appendEvent(.attachmentAdded, to: request, detail: stored.fileName)
            await unpackPortfolioAfterAttaching(attachment, on: request, context: context)
            save(context)
            return attachment
        } catch {
            appendEvent(.custom, to: request, title: "Attachment Failed", detail: "\(fileName): \(error.localizedDescription)")
            save(context)
            return nil
        }
    }

    // MARK: Moving between requests

    /// Files a document or email on another request, logged on both
    /// timelines. Returns the target's timeline entry.
    @discardableResult
    func moveFiled(_ row: any PersistentModel, from source: RecordsRequest, to target: RecordsRequest, context: ModelContext) -> TimelineEvent? {
        let name: String
        if let attachment = row as? Attachment {
            attachment.request = target
            name = attachment.fileName
        } else if let email = row as? EmailMessage {
            email.request = target
            name = email.displaySubject
        } else {
            return nil
        }
        source.updatedAt = .now
        target.updatedAt = .now
        appendEvent(.custom, to: source, title: "Moved to Another Request", detail: "“\(name)” is now on “\(target.displayTitle)”.")
        let event = TimelineEvent(kind: .custom, title: "Moved from Another Request", detail: "“\(name)” came from “\(source.displayTitle)”.")
        event.request = target
        context.insert(event)
        save(context, undoName: "Move to Request")
        return event
    }

    // MARK: Renaming and setting aside

    /// Renames an attachment as Custodian shows it. The file on disk keeps
    /// its name, so links into the store never break.
    func renameAttachment(_ attachment: Attachment, to name: String, context: ModelContext) {
        let old = attachment.fileName
        guard old != name else { return }
        if attachment.originalFileName.isEmpty { attachment.originalFileName = old }
        attachment.fileName = name
        if let request = attachment.request {
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Attachment Renamed", detail: "“\(old)” is now “\(name)”.")
        }
        save(context, undoName: "Rename Attachment")
    }

    /// Removes an attachment but keeps its file aside so the removal can
    /// be undone. Returns where the file waits (nil for a linked file,
    /// whose original was never Custodian's to keep).
    func removeAttachmentKeepingFile(_ attachment: Attachment, context: ModelContext) async -> String? {
        let path = attachment.relativePath
        if let request = attachment.request {
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Attachment Removed", detail: attachment.fileName)
        }
        releaseLinkedFiles(of: [attachment])
        deleteEndingUndoHistory(attachment, context: context)
        return await attachmentStore.setAside(relativePath: path)
    }

    /// Removes an email but keeps its original aside, like
    /// `removeAttachmentKeepingFile`.
    func removeEmailKeepingFile(_ email: EmailMessage, context: ModelContext) async -> String? {
        let path = email.storedFileRelativePath
        if let request = email.request {
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Email Removed", detail: email.displaySubject)
        }
        deleteEndingUndoHistory(email, context: context)
        return await attachmentStore.setAside(relativePath: path)
    }
}
