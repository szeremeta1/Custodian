//
//  RequestWorkflowService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The behavioral heart of request management: every lifecycle transition
//  goes through here so timeline events, deadline computation, milestone
//  dates, and notification refreshes stay consistent. Views never mutate
//  request state directly.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers

/// How an agency response resolved (or partially resolved) a request.
nonisolated enum ResponseOutcome: String, CaseIterable, Identifiable, Sendable {
    case complete
    case partial
    case noRecords = "no-records"
    case denied

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .complete: "Records Provided"
        case .partial: "Partial Response"
        case .noRecords: "No Responsive Records"
        case .denied: "Denied"
        }
    }

    var statusKey: String {
        switch self {
        case .complete: BuiltInStatus.completed.rawValue
        case .partial: BuiltInStatus.partialResponse.rawValue
        case .noRecords: BuiltInStatus.noResponsiveRecords.rawValue
        case .denied: BuiltInStatus.denied.rawValue
        }
    }

    var eventKind: TimelineEventKind {
        switch self {
        case .complete: .completed
        case .partial: .partialResponse
        case .noRecords: .noResponsiveRecords
        case .denied: .denied
        }
    }

    /// Whether this outcome ends the request.
    var isTerminal: Bool {
        self != .partial
    }
}

@MainActor
final class RequestWorkflowService {
    let deadlineEngine: DeadlineEngine
    let statusCatalog: StatusCatalog
    let notifications: NotificationService
    let settings: AppSettings
    let attachmentStore: AttachmentStore
    let ocr: OCRCoordinator
    /// Unpacks Acrobat PDF portfolios as they're attached.
    let portfolios: PortfolioUnpacker
    /// The Dock badge and menu bar's copy of the agenda, kept current.
    private let glance: DeadlineGlanceService?
    /// The in-flight notification rebuild; superseded (cancelled) by each
    /// newer reschedule so rebuilds apply in order.
    private var rescheduleTask: Task<Void, Never>?

    init(
        deadlineEngine: DeadlineEngine,
        statusCatalog: StatusCatalog,
        notifications: NotificationService,
        settings: AppSettings,
        attachmentStore: AttachmentStore,
        ocr: OCRCoordinator,
        portfolios: PortfolioUnpacker,
        glance: DeadlineGlanceService? = nil
    ) {
        self.glance = glance
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
        self.notifications = notifications
        self.settings = settings
        self.attachmentStore = attachmentStore
        self.ocr = ocr
        self.portfolios = portfolios
    }

    // MARK: Creation

    /// Creates a request. It takes the library's next reference number
    /// (see `ReferenceNumbering`) unless `referenceNumber` is given; pass
    /// "" for none. A given number must not be in use (callers check with
    /// `isReferenceNumberTaken`).
    @discardableResult
    func createRequest(
        title: String,
        in workspace: Workspace?,
        agency: Agency?,
        referenceNumber: String? = nil,
        context: ModelContext
    ) -> RecordsRequest {
        let request = RecordsRequest(title: title, workspace: workspace, agency: agency)
        request.registerID = referenceNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? nextReferenceNumber(context: context) ?? ""
        context.insert(request)
        appendEvent(.created, to: request)
        save(context, undoName: "New Request")
        return request
    }

    @discardableResult
    func duplicate(_ source: RecordsRequest, context: ModelContext) -> RecordsRequest {
        let copy = RecordsRequest(title: source.title + " Copy", workspace: source.workspace, agency: source.agency)
        copy.registerID = nextReferenceNumber(context: context) ?? ""
        copy.requestText = source.requestText
        copy.custodianName = source.custodianName
        copy.municipality = source.municipality
        copy.county = source.county
        copy.lawID = source.lawID
        copy.assignedTo = source.assignedTo
        copy.isCommercialUse = source.isCommercialUse
        // How the request is filed and the FOIA facts the letter states
        // are choices, not history: the copy keeps them.
        copy.submissionMethodRaw = source.submissionMethodRaw
        copy.feeCategoryRaw = source.feeCategoryRaw
        copy.expeditedRequested = source.expeditedRequested
        copy.tags = source.tags
        context.insert(copy)
        appendEvent(.created, to: copy, detail: "Duplicated from “\(source.displayTitle)”.")
        save(context, undoName: "Duplicate Request")
        return copy
    }

    /// Moves a request to a different workspace (or out of all workspaces),
    /// valid at any lifecycle stage. The governing law never changes on
    /// move — deadlines were computed under the law in force at submission.
    func move(_ request: RecordsRequest, to workspace: Workspace?, context: ModelContext) {
        // Compared by identity: this file imports SwiftData but not SwiftUI,
        // and on the macOS 27 SDK the model's Equatable conformance is not
        // visible here.
        guard request.workspace?.persistentModelID != workspace?.persistentModelID else { return }
        let fromName = request.workspace?.displayName
        request.workspace = workspace
        request.updatedAt = .now

        let toName = workspace?.displayName ?? "No Workspace"
        appendEvent(
            .custom,
            to: request,
            title: "Moved to \(toName)",
            detail: fromName.map { "Previously in “\($0)”." } ?? ""
        )
        save(context, undoName: "Move to Workspace")
    }

    /// Edits a request's descriptive fields (title, text, venue, numbers,
    /// links, tags) as one undoable step. Status, dates and deadlines go
    /// through the transitions below, which log them on the timeline.
    func editDetails(
        of request: RecordsRequest,
        undoName: String = "Edit Request",
        context: ModelContext,
        _ edit: (RecordsRequest) -> Void
    ) {
        edit(request)
        request.updatedAt = .now
        save(context, undoName: undoName)
    }

    // MARK: Archive

    /// Archives requests: they leave every list but Archived and stop
    /// counting in statistics and reminders. Visibility only; status,
    /// deadlines and history stay as they are. One undoable step however
    /// many requests are archived; requests already archived keep their
    /// original date.
    func archive(_ requests: [RecordsRequest], on date: Date = .now, context: ModelContext) {
        let changing = requests.filter { !$0.isArchived }
        guard !changing.isEmpty else { return }
        for request in changing {
            request.archivedAt = date
            appendEvent(.custom, to: request, title: "Archived", occurredAt: date)
        }
        save(context, undoName: changing.count == 1 ? "Archive Request" : "Archive \(changing.count) Requests")
        rescheduleNotifications(context: context)
    }

    /// Brings archived requests back exactly as they were archived.
    func unarchive(_ requests: [RecordsRequest], context: ModelContext) {
        let changing = requests.filter(\.isArchived)
        guard !changing.isEmpty else { return }
        for request in changing {
            request.archivedAt = nil
            appendEvent(.custom, to: request, title: "Unarchived")
        }
        save(context, undoName: changing.count == 1 ? "Unarchive Request" : "Unarchive \(changing.count) Requests")
        rescheduleNotifications(context: context)
    }

    // MARK: Status & lifecycle transitions

    /// Central status change. Logs a timeline event, stamps milestone dates,
    /// and reschedules notifications. Pass `on:` when recording a historical
    /// transition so milestones and the timeline carry the real date.
    func changeStatus(_ request: RecordsRequest, to key: String, note: String = "", on date: Date = .now, context: ModelContext) {
        guard request.statusKey != key else { return }
        let oldName = statusCatalog.name(for: request.statusKey)
        let newName = statusCatalog.name(for: key)
        request.statusKey = key
        request.updatedAt = .now

        let builtIn = BuiltInStatus(rawValue: key)
        if builtIn == .acknowledged, request.acknowledgedAt == nil {
            request.acknowledgedAt = date
        }
        // The catalog decides what is resolved, so a user-defined closed
        // status counts exactly like a built-in one. Reopening clears the
        // resolution date so the request stops counting in completion and
        // response-time statistics.
        if statusCatalog.isOpen(key) {
            request.completedAt = nil
        } else if request.completedAt == nil {
            request.completedAt = date
        }

        if let kind = builtIn?.timelineEventKind {
            appendEvent(kind, to: request, detail: note, occurredAt: date)
        } else {
            appendEvent(.statusChanged, to: request, title: "Status: \(oldName) → \(newName)", detail: note, occurredAt: date)
        }

        save(context, undoName: "Change Status")
        rescheduleNotifications(context: context)
    }

    /// Marks a request submitted and lets the deadline engine compute the
    /// statutory response date.
    func markSubmitted(
        _ request: RecordsRequest,
        on date: Date,
        method: SubmissionMethod,
        confirmationNumber: String = "",
        context: ModelContext
    ) {
        applySubmission(to: request, on: date, method: method, confirmationNumber: confirmationNumber)
        save(context, undoName: "Mark Submitted")
        rescheduleNotifications(context: context)
    }

    /// What marking a request submitted writes, without the save: the
    /// filed date, the statutory due date under the request's own law,
    /// the status and the timeline entry. `markSubmitted` and
    /// `markBatchSubmitted` both file through this, so a request filed
    /// in a batch gets exactly the deadline it would get on its own.
    func applySubmission(
        to request: RecordsRequest,
        on date: Date,
        method: SubmissionMethod,
        confirmationNumber: String = ""
    ) {
        request.submittedAt = date
        request.submissionMethod = method
        if !confirmationNumber.isEmpty {
            request.confirmationNumber = confirmationNumber
        }
        request.statutoryDueAt = deadlineEngine.statutoryDueDate(
            forSubmissionOn: date, lawID: request.lawID, closures: request.agencyClosures
        )
        request.updatedAt = .now

        if request.statusKey != BuiltInStatus.submitted.rawValue {
            request.statusKey = BuiltInStatus.submitted.rawValue
        }
        let dueText = request.statutoryDueAt.map { Formatters.date.string(from: $0) } ?? "unknown"
        appendEvent(
            .submitted,
            to: request,
            detail: "Submitted via \(method.displayName). Response due \(dueText).",
            occurredAt: date
        )
        // Backdated entry: keep Created chronologically first on the timeline.
        SeedService.repairCreatedEventOrder(of: request)
    }

    /// Records an agency-granted extension and moves the effective deadline.
    /// Statutory tiers (OPRA 2024's redaction/storage/commercial tracks,
    /// FOIA's unusual circumstances) carry the tier and the custodian's
    /// notice date, so late notice is flagged as deemed-denial evidence.
    func grantExtension(
        _ request: RecordsRequest,
        until date: Date,
        tier: ExtensionTier? = nil,
        noticeOn: Date? = nil,
        note: String = "",
        on eventDate: Date = .now,
        context: ModelContext
    ) {
        request.extendedDueAt = date
        // Precedence is override > extension > statutory: a leftover manual
        // override would silently pin the old date, so the extension clears it.
        request.overrideDueAt = nil
        request.extensionTierID = tier?.id ?? ""
        request.extensionNoticeOn = noticeOn
        request.statusKey = BuiltInStatus.extensionGranted.rawValue
        request.updatedAt = .now

        var detail = note.isEmpty ? "New response date: \(Formatters.date.string(from: date))." : note
        if let tier {
            detail = "\(tier.name) (\(tier.citation)). " + detail
        }
        if request.extensionNoticeWasLate {
            detail += " Notice arrived after the original response deadline."
            if let consequence = tier?.lateNoticeConsequence, !consequence.isEmpty {
                detail += " " + consequence
            }
        }
        appendEvent(.extensionGranted, to: request, detail: detail, occurredAt: eventDate)
        save(context, undoName: "Grant Extension")
        rescheduleNotifications(context: context)
    }

    /// Records that the agency stopped the response clock (FOIA tolling)
    /// on `tolledOn` and that it restarted on `resumedOn`, when the agency
    /// received the requester's answer. The days left when the clock
    /// stopped run again from the restart, and the result becomes the
    /// deadline override so it outranks the statutory and extension dates.
    /// Returns the new due date, or nil when the request has no deadline.
    @discardableResult
    func recordTolling(
        _ request: RecordsRequest,
        rule: TollingRule,
        tolledOn: Date,
        resumedOn: Date,
        note: String = "",
        context: ModelContext
    ) -> Date? {
        guard let due = request.effectiveDueDate else { return nil }
        let newDue = deadlineEngine.tolledDueDate(
            dueDate: due, tolledOn: tolledOn, resumedOn: resumedOn, lawID: request.lawID
        )
        let stopped = deadlineEngine.tolledBusinessDays(
            tolledOn: tolledOn, resumedOn: resumedOn, lawID: request.lawID
        )
        request.overrideDueAt = newDue
        request.updatedAt = .now

        var detail = "\(rule.name) (\(rule.citation)). Clock stopped \(Formatters.date.string(from: tolledOn)), restarted \(Formatters.date.string(from: resumedOn)): \(stopped) business day\(stopped == 1 ? "" : "s") tolled. New response date: \(Formatters.date.string(from: newDue))."
        if !note.isEmpty { detail += " " + note }
        appendEvent(.custom, to: request, title: "Clock Tolled", detail: detail, occurredAt: resumedOn)
        save(context, undoName: "Record Tolling")
        rescheduleNotifications(context: context)
        return newDue
    }

    /// Manual deadline override (or nil to clear it). Pass
    /// `logEvent: false` for live date-picker adjustments so scrubbing a
    /// date doesn't flood the timeline; the initial set logs once.
    func overrideDeadline(_ request: RecordsRequest, to date: Date?, logEvent: Bool = true, context: ModelContext) {
        request.overrideDueAt = date
        request.updatedAt = .now
        if let date, logEvent {
            appendEvent(.custom, to: request, title: "Deadline Overridden",
                        detail: "Due date manually set to \(Formatters.date.string(from: date)).")
        }
        save(context, undoName: "Change Deadline")
        rescheduleNotifications(context: context)
    }

    /// Records the agency's response with an explicit outcome (records
    /// provided, partial, no responsive records, or denial). `date` may be
    /// in the past when logging historical requests.
    func recordResponse(
        _ request: RecordsRequest,
        outcome: ResponseOutcome,
        summary: String,
        on date: Date = .now,
        context: ModelContext
    ) {
        if !summary.isEmpty {
            request.recordsReceivedSummary = summary
        }
        request.updatedAt = .now
        request.statusKey = outcome.statusKey
        if outcome.isTerminal {
            request.completedAt = date
        } else {
            // A partial response reopens the request.
            request.completedAt = nil
        }
        appendEvent(outcome.eventKind, to: request, detail: summary, occurredAt: date)
        save(context, undoName: "Record Response")
        rescheduleNotifications(context: context)
    }

    // MARK: Appeals

    /// Opens an appeal in the given venue. The filing deadline comes from
    /// the law engine (nil for venues without a fixed window). The request
    /// keeps its current status until the appeal is actually filed.
    @discardableResult
    func startAppeal(
        for request: RecordsRequest,
        venue: AppealVenue,
        deniedOn: Date,
        notes: String = "",
        context: ModelContext
    ) -> Appeal {
        let appeal = Appeal(venueID: venue.id, venueName: venue.name, deniedOn: deniedOn)
        appeal.notes = notes
        appeal.filingDeadline = deadlineEngine.appealFilingDeadline(
            deniedOn: deniedOn,
            window: venue.filingWindow,
            lawID: request.lawID
        )
        appeal.request = request
        context.insert(appeal)

        // The appeal challenges whatever the agency has claimed so far:
        // link the request's unresolved exemption claims to it, so a win
        // updates the ledger.
        for claim in request.exemptionList where claim.outcome == .pending && claim.appeal == nil {
            claim.appeal = appeal
        }

        var detail = "Venue: \(venue.name)."
        if let deadline = appeal.filingDeadline {
            detail += " File by \(Formatters.date.string(from: deadline))."
        }
        appendEvent(.custom, to: request, title: "Appeal Started", detail: detail)
        save(context, undoName: "Start Appeal")
        rescheduleNotifications(context: context)
        return appeal
    }

    /// Records that the appeal was filed. Moves the request to Appealed
    /// with the timeline event backdated to the actual filing date, and
    /// remembers the prior state so withdrawal can restore it.
    func markAppealFiled(
        _ appeal: Appeal,
        on date: Date,
        docketNumber: String = "",
        context: ModelContext
    ) {
        guard isAlive(appeal) else { return }
        appeal.filedOn = date
        appeal.status = .filed
        if !docketNumber.isEmpty {
            appeal.docketNumber = docketNumber
        }
        appeal.updatedAt = .now

        if let request = appeal.request {
            // Status change applied directly (not via changeStatus) so the
            // Appealed event carries the real filing date.
            appeal.previousStatusKey = request.statusKey
            appeal.previousCompletedAt = request.completedAt
            request.statusKey = BuiltInStatus.appealed.rawValue
            request.completedAt = nil  // the matter is active again
            request.updatedAt = .now
            var detail = "Filed with \(appeal.displayVenueName)."
            if !appeal.docketNumber.isEmpty {
                detail += " Docket \(appeal.docketNumber)."
            }
            appendEvent(.appealed, to: request, detail: detail, occurredAt: date)
        }
        save(context, undoName: "Mark Appeal Filed")
        rescheduleNotifications(context: context)
    }

    /// Records the venue's decision. `newRequestStatusKey` (chosen by the
    /// user in the decision sheet, defaulted from the outcome) moves the
    /// request forward; pass nil to leave the request status untouched.
    func recordAppealDecision(
        _ appeal: Appeal,
        outcome: AppealOutcome,
        on date: Date,
        summary: String = "",
        newRequestStatusKey: String? = nil,
        context: ModelContext
    ) {
        guard isAlive(appeal) else { return }
        appeal.status = .decided
        appeal.outcome = outcome
        appeal.decidedOn = date
        appeal.decisionSummary = summary
        appeal.updatedAt = .now

        // Clear-cut outcomes settle the linked exemption claims; partial
        // and settled decisions leave them pending for per-claim judgment
        // in the exemption ledger.
        for claim in (appeal.exemptions ?? []) where claim.outcome == .pending {
            switch outcome {
            case .accessGranted: claim.outcome = .released
            case .accessDenied: claim.outcome = .sustained
            case .partialAccess, .settled, .dismissed: break
            }
        }

        if let request = appeal.request {
            let detail = summary.isEmpty
                ? "\(appeal.displayVenueName): \(outcome.displayName)."
                : "\(appeal.displayVenueName): \(outcome.displayName). \(summary)"
            appendEvent(.custom, to: request, title: "Appeal Decided", detail: detail, occurredAt: date)

            if let newRequestStatusKey, request.statusKey != newRequestStatusKey {
                changeStatus(request, to: newRequestStatusKey,
                             note: "Following the appeal decision.", on: date, context: context)

                // A won appeal that reopens the request restarts the clock:
                // assessing against the long-past original deadline would
                // flag a just-won request as overdue. Compliance is due one
                // fresh statutory response window from the decision.
                if statusCatalog.deadlineApplies(to: newRequestStatusKey) {
                    request.overrideDueAt = deadlineEngine.statutoryDueDate(
                        forSubmissionOn: date,
                        lawID: request.lawID,
                        closures: request.agencyClosures
                    )
                }
            }
        }
        save(context, undoName: "Record Appeal Decision")
        rescheduleNotifications(context: context)
    }

    /// Abandons an appeal without a decision. If filing the appeal had
    /// moved the request to Appealed, the pre-filing status and resolution
    /// date are restored.
    func withdrawAppeal(_ appeal: Appeal, context: ModelContext) {
        guard isAlive(appeal) else { return }
        appeal.status = .withdrawn
        appeal.updatedAt = .now
        if let request = appeal.request {
            var detail = appeal.displayVenueName
            if let restoredName = restorePreAppealState(of: request, from: appeal) {
                detail += ". Status restored to \(restoredName)."
            }
            appendEvent(.custom, to: request, title: "Appeal Withdrawn", detail: detail)
        }
        save(context, undoName: "Withdraw Appeal")
        rescheduleNotifications(context: context)
    }

    /// Removes an appeal entirely (e.g. created by mistake), restoring the
    /// pre-filing request state when the appeal had been filed.
    func deleteAppeal(_ appeal: Appeal, context: ModelContext) {
        guard isAlive(appeal) else { return }
        let request = appeal.request
        let venueName = appeal.displayVenueName
        let restoredName = request.flatMap { restorePreAppealState(of: $0, from: appeal) }
        context.delete(appeal)
        if let request {
            var detail = venueName
            if let restoredName {
                detail += ". Status restored to \(restoredName)."
            }
            appendEvent(.custom, to: request, title: "Appeal Removed", detail: detail)
        }
        save(context, undoName: "Delete Appeal")
        rescheduleNotifications(context: context)
    }

    /// Puts a request back where it was before an appeal was filed — only
    /// when the appeal actually drove the current status, so a manual
    /// status change made in the meantime is never clobbered. Returns the
    /// restored status name, or nil if nothing changed.
    private func restorePreAppealState(of request: RecordsRequest, from appeal: Appeal) -> String? {
        guard request.statusKey == BuiltInStatus.appealed.rawValue,
              !appeal.previousStatusKey.isEmpty else { return nil }
        request.statusKey = appeal.previousStatusKey
        request.completedAt = appeal.previousCompletedAt
        request.updatedAt = .now
        return statusCatalog.name(for: appeal.previousStatusKey)
    }

    /// A model is safe to mutate only while it's alive in a context —
    /// another window could have deleted it under an open sheet.
    private func isAlive(_ appeal: Appeal) -> Bool {
        appeal.modelContext != nil && !appeal.isDeleted
    }

    // MARK: Notes, fees, milestones

    @discardableResult
    func addNote(_ text: String, to request: RecordsRequest, context: ModelContext) -> Note {
        let note = Note(text: text)
        note.request = request
        context.insert(note)
        appendEvent(.noteAdded, to: request, detail: String(text.prefix(120)))
        save(context, undoName: "Add Note")
        return note
    }

    @discardableResult
    func addFee(
        amount: Decimal,
        kind: FeeKind,
        note: String,
        on date: Date = .now,
        to request: RecordsRequest,
        context: ModelContext
    ) -> FeeRecord {
        let fee = FeeRecord(amount: amount, kind: kind, note: note, incurredAt: date)
        fee.request = request
        context.insert(fee)
        appendEvent(
            .feeRecorded,
            to: request,
            detail: "\(kind.displayName): \(Formatters.currencyText(amount))",
            occurredAt: date
        )
        save(context, undoName: "Add Fee")
        return fee
    }

    /// Adds a timeline milestone. `kind` defaults to a plain milestone; a
    /// typed kind (response received, extension granted, …) is for
    /// recording history that happened outside the app.
    func addMilestone(
        title: String,
        detail: String,
        date: Date,
        kind: TimelineEventKind = .custom,
        to request: RecordsRequest,
        context: ModelContext
    ) {
        appendEvent(kind, to: request, title: title, detail: detail, occurredAt: date)
        save(context, undoName: "Add Milestone")
    }

    /// Removes a note. Its "Note Added" timeline entry stays: the
    /// timeline records that it existed.
    func deleteNote(_ note: Note, context: ModelContext) {
        note.request?.updatedAt = .now
        context.delete(note)
        save(context, undoName: "Delete Note")
    }

    /// Removes a fee entry. Its timeline entry stays, as for notes.
    func deleteFee(_ fee: FeeRecord, context: ModelContext) {
        fee.request?.updatedAt = .now
        context.delete(fee)
        save(context, undoName: "Delete Fee")
    }

    /// Removes one timeline entry — an explicit edit of the audit history
    /// the user confirms first.
    func deleteEvent(_ event: TimelineEvent, context: ModelContext) {
        event.request?.updatedAt = .now
        context.delete(event)
        save(context, undoName: "Delete Timeline Event")
    }

    // MARK: Follow-up

    /// Sets a follow-up date by hand (stored as that calendar day), or
    /// clears it with nil to go back to the computed date.
    func setFollowUpOverride(_ request: RecordsRequest, to date: Date?, context: ModelContext) {
        let day = date.map { deadlineEngine.calendar.startOfDay(for: $0) }
        request.followUpOverrideAt = day
        request.updatedAt = .now
        appendEvent(
            .custom,
            to: request,
            title: day == nil ? "Follow-Up Date Cleared" : "Follow-Up Date Set",
            detail: day.map { "Follow up on \(Formatters.date.string(from: $0))." } ?? "Using the computed follow-up date."
        )
        save(context, undoName: "Change Follow-Up Date")
        rescheduleNotifications(context: context)
    }

    /// Records a follow-up we sent the agency (a chase, a status inquiry,
    /// a request for mediation) and when to follow up next. After the due
    /// date it takes the request off the Overdue list: it waits, shown as
    /// chased, until `nextFollowUp` (by default a working week after the
    /// chase, `FollowUpPolicy.chaseWindowBusinessDays`) and is overdue
    /// again if that day comes with no answer. Returns the next date.
    @discardableResult
    func logFollowUp(
        _ request: RecordsRequest,
        channel: FollowUpChannel? = nil,
        summary: String = "",
        on date: Date = .now,
        nextFollowUp: Date? = nil,
        context: ModelContext
    ) -> Date? {
        let next = nextFollowUp.map { deadlineEngine.calendar.startOfDay(for: $0) }
        var lines: [String] = []
        let summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !summary.isEmpty { lines.append(summary) }
        if let channel { lines.append("Via \(channel.displayName.lowercased()).") }
        if let next { lines.append("Follow up again on \(Formatters.date.string(from: next)).") }
        appendEvent(.followUpSent, to: request, detail: lines.joined(separator: "\n"), occurredAt: date)
        // A date chosen here replaces the old one. Without one, a manual
        // date on or before this chase gives way to the computed date
        // (FollowUpPolicy), so nothing stale holds the request.
        if let next {
            request.followUpOverrideAt = next
        } else if let override = request.followUpOverrideAt,
                  deadlineEngine.calendar.startOfDay(for: override) <= deadlineEngine.calendar.startOfDay(for: date) {
            request.followUpOverrideAt = nil
        }
        request.updatedAt = .now
        save(context, undoName: "Log Follow-Up")
        rescheduleNotifications(context: context)
        return deadlineEngine.followUpDate(for: request, statusCatalog: statusCatalog)
    }

    /// Puts off a follow-up that has come due: the request leaves every
    /// Follow up badge, filter and count until the snoozed day, when it
    /// is due (and reminds) again. Stored as the manual follow-up date,
    /// so backups, exports and assistants already carry it. Does nothing
    /// when no follow-up is due.
    func snoozeFollowUp(_ request: RecordsRequest, for snooze: FollowUpSnooze, asOf now: Date = .now, context: ModelContext) {
        guard !request.isArchived,
              deadlineEngine.isFollowUpDue(for: request, statusCatalog: statusCatalog, asOf: now) else { return }
        let day = deadlineEngine.snoozedFollowUpDate(snooze, lawID: request.lawID, asOf: now)
        request.followUpOverrideAt = day
        request.updatedAt = .now
        appendEvent(
            .custom,
            to: request,
            title: "Follow-Up Snoozed",
            detail: "Follow up on \(Formatters.date.string(from: day))."
        )
        save(context, undoName: "Snooze Follow-Up")
        rescheduleNotifications(context: context)
    }

    // MARK: Attachments

    /// Ingests files (from drag & drop or an open panel) as attachments and
    /// queues text recognition.
    func attachFiles(_ urls: [URL], to request: RecordsRequest, context: ModelContext) async {
        for url in urls {
            // Emails get first-class treatment.
            if url.pathExtension.lowercased() == "eml" {
                await linkEmailFile(url, to: request, context: context)
                continue
            }
            do {
                let stored = try await attachmentStore.importFile(at: url, mode: settings.attachmentStorageMode)
                let attachment = makeAttachment(from: stored)
                attachment.request = request
                context.insert(attachment)
                appendEvent(.attachmentAdded, to: request, detail: stored.fileName)
                await unpackPortfolioAfterAttaching(attachment, on: request, context: context)
            } catch {
                appendEvent(.custom, to: request, title: "Attachment Failed",
                            detail: "\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }
        save(context)
        // Stored files were copied: the undo history ends here.
        context.clearUndoHistory()
    }

    // MARK: Exemption ledger

    /// Records an exemption the agency claimed. The unit of the ledger:
    /// dashboards compute per-exemption win rates from these rows.
    @discardableResult
    func recordExemption(
        code: String,
        name: String,
        on request: RecordsRequest,
        detail: String = "",
        claimedOn: Date = .now,
        context: ModelContext
    ) -> ExemptionClaim {
        let claim = ExemptionClaim(code: code, name: name, lawID: request.lawID, claimedOn: claimedOn)
        claim.detail = detail
        claim.request = request
        // A live appeal challenges everything claimed so far.
        claim.appeal = request.activeAppeal
        context.insert(claim)
        request.updatedAt = .now
        appendEvent(.custom, to: request, title: "Exemption Claimed",
                    detail: name.isEmpty ? code : name, occurredAt: claimedOn)
        save(context, undoName: "Record Exemption")
        return claim
    }

    func setExemptionOutcome(_ claim: ExemptionClaim, to outcome: ExemptionOutcome, context: ModelContext) {
        guard claim.outcome != outcome else { return }
        claim.outcome = outcome
        if let request = claim.request {
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Exemption \(outcome.displayName)",
                        detail: claim.displayName)
        }
        save(context, undoName: "Change Exemption Outcome")
    }

    func removeExemption(_ claim: ExemptionClaim, context: ModelContext) {
        if let request = claim.request {
            request.updatedAt = .now
            appendEvent(.custom, to: request, title: "Exemption Removed", detail: claim.displayName)
        }
        context.delete(claim)
        save(context, undoName: "Remove Exemption")
    }

    // MARK: Correspondence tripwire

    /// Flags a still-interested / scope / closure letter on the timeline
    /// and fires an immediate notification — these letters kill requests
    /// when they sit unread in a folder.
    private func flagCorrespondenceThreat(
        _ detection: CorrespondenceTripwire.Detection,
        on request: RecordsRequest,
        source: String
    ) {
        appendEvent(
            .custom,
            to: request,
            title: detection.title,
            detail: "“\(detection.matchedPhrase)” detected in \(source). \(detection.guidance)"
        )
        let notifications = notifications
        let title = detection.title
        let body = "\(request.displayTitle): respond before the agency closes the request."
        Task {
            await notifications.notifyNow(
                identifier: "tripwire.\(request.uid.uuidString)",
                title: title,
                body: body,
                settings: settings
            )
        }
    }

    /// Called by the OCR pipeline when an attachment's text lands, so
    /// scanned letters (not just .eml) trip the wire too.
    func scanForCorrespondenceThreats(in attachment: Attachment) {
        guard let request = attachment.request,
              let detection = CorrespondenceTripwire.scan(attachment.ocrText) else { return }
        // The app raised this flag, not the user: it stays off the Undo menu.
        if let context = attachment.modelContext {
            context.saveWithoutUndo {
                flagCorrespondenceThreat(detection, on: request, source: attachment.fileName)
            }
        } else {
            flagCorrespondenceThreat(detection, on: request, source: attachment.fileName)
        }
    }

    /// Imports an .eml file: parses headers into an EmailMessage, preserves
    /// the original in the store, and links both to the request.
    func linkEmailFile(_ url: URL, to request: RecordsRequest, context: ModelContext) async {
        let data: Data
        do {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            data = try Data(contentsOf: url)
        } catch {
            appendEvent(.custom, to: request, title: "Email Import Failed",
                        detail: "\(url.lastPathComponent): \(error.localizedDescription)")
            save(context)
            return
        }
        await linkEmail(data: data, fileName: url.lastPathComponent, to: request, context: context)
    }

    /// Files a raw RFC 822 message (an .eml file's bytes) as correspondence:
    /// parses the headers into an EmailMessage, preserves the original in
    /// the store, links both to the request and runs the tripwire. Returns
    /// the message, or nil when the original couldn't be stored (the
    /// failure is logged on the timeline). A message from the agency
    /// moves the request's last reply date; pass `countsAsReply: false`
    /// for one that may not belong on the request.
    @discardableResult
    func linkEmail(
        data: Data,
        fileName: String,
        to request: RecordsRequest,
        countsAsReply: Bool = true,
        context: ModelContext
    ) async -> EmailMessage? {
        var rescheduleAfterSave = false
        do {
            let parsed = EMLParser.parse(data: data)
            let stored = try await attachmentStore.store(
                data: data,
                fileName: fileName,
                contentType: .emailMessage
            )

            let message = EmailMessage(subject: parsed.subject, sender: parsed.from, recipients: parsed.to)
            message.sentAt = parsed.date
            message.bodyPreview = parsed.bodyPreview
            message.storedFileRelativePath = stored.relativePath
            message.messageID = parsed.messageID
            message.inReplyTo = parsed.inReplyTo
            message.references = parsed.references.joined(separator: " ")
            message.sha256 = FileHasher.sha256(of: data)
            message.direction = settings.direction(ofSender: parsed.from)
            message.request = request
            context.insert(message)

            appendEvent(.emailLinked, to: request, detail: parsed.subject.isEmpty ? fileName : parsed.subject)

            // A message from the agency is its latest reply: the follow-up
            // date counts from it. Only ever moves the date forward, and
            // never past today (a wrong clock in a header can't hide a
            // request from the follow-ups).
            if countsAsReply, message.direction == .incoming, request.submittedAt != nil,
               let sent = parsed.date, sent <= Date.now,
               request.lastReplyAt.map({ $0 < sent }) ?? true {
                request.lastReplyAt = sent
                request.updatedAt = .now
                rescheduleAfterSave = true
            }
            // A message we sent is a chase: after the due date it moves the
            // follow-up date a working week on (FollowUpPolicy) and takes the
            // request off the Overdue list until then.
            if countsAsReply, message.direction == .outgoing, parsed.date != nil {
                request.updatedAt = .now
                rescheduleAfterSave = true
            }

            // Incoming mail runs through the tripwire: a "still interested"
            // or closure letter deserves more than a quiet row.
            if message.direction == .incoming,
               let detection = CorrespondenceTripwire.scan(EMLParser.searchableText(data: data)) {
                flagCorrespondenceThreat(
                    detection,
                    on: request,
                    source: parsed.subject.isEmpty ? fileName : "“\(parsed.subject)”"
                )
            }
            save(context)
            if rescheduleAfterSave { rescheduleNotifications(context: context) }
            return message
        } catch {
            appendEvent(.custom, to: request, title: "Email Import Failed",
                        detail: "\(fileName): \(error.localizedDescription)")
            save(context)
            return nil
        }
    }

    /// Stores in-memory file contents as a copied attachment and queues
    /// text recognition: for files that reach Custodian as bytes rather
    /// than as a file the user chose (so there is nothing to link to).
    /// .eml contents are filed as correspondence instead. Like
    /// `attachFiles`, it ends the undo history.
    func attachData(_ data: Data, fileName: String, to request: RecordsRequest, context: ModelContext) async {
        if (fileName as NSString).pathExtension.lowercased() == "eml" {
            await linkEmail(data: data, fileName: fileName, to: request, context: context)
            context.clearUndoHistory()
            return
        }
        let type = UTType(filenameExtension: (fileName as NSString).pathExtension)
        do {
            let stored = try await attachmentStore.store(data: data, fileName: fileName, contentType: type)
            let attachment = makeAttachment(from: stored)
            attachment.sha256 = FileHasher.sha256(of: data)
            attachment.request = request
            context.insert(attachment)
            appendEvent(.attachmentAdded, to: request, detail: stored.fileName)
            await unpackPortfolioAfterAttaching(attachment, on: request, context: context)
        } catch {
            appendEvent(.custom, to: request, title: "Attachment Failed",
                        detail: "\(fileName): \(error.localizedDescription)")
        }
        save(context)
        context.clearUndoHistory()
    }

    /// A new attachment that is an Acrobat PDF portfolio becomes a PDF of
    /// the documents inside (the portfolio is kept beside it), and files
    /// inside that aren't documents join the request. Then text
    /// recognition is queued for all of it.
    func unpackPortfolioAfterAttaching(_ attachment: Attachment, on request: RecordsRequest, context: ModelContext) async {
        let outcome = await portfolios.unpackIfPortfolio(attachment, context: context)
        switch outcome {
        case .unpacked(let documents, let others):
            let contents = documents == 1 ? "1 document" : "\(documents) documents"
            let extra = others.isEmpty ? "" : (others.count == 1 ? " and 1 other file" : " and \(others.count) other files")
            appendEvent(.custom, to: request, title: "PDF Portfolio Unpacked",
                        detail: "\(attachment.fileName): \(contents)\(extra). The original portfolio is kept.")
            for other in others { appendEvent(.attachmentAdded, to: request, detail: other.fileName) }
        case .failed(let reason):
            appendEvent(.custom, to: request, title: "PDF Portfolio Not Unpacked",
                        detail: "\(attachment.fileName): \(reason)")
        case .notPortfolio:
            break
        }
        ocr.enqueue(attachment)
        for other in outcome.addedAttachments { ocr.enqueue(other) }
    }

    func removeAttachment(_ attachment: Attachment, context: ModelContext) async {
        let path = attachment.relativePath
        releaseLinkedFiles(of: [attachment])
        deleteEndingUndoHistory(attachment, context: context)
        if !path.isEmpty {
            await attachmentStore.removeFile(atRelativePath: path)
        }
    }

    /// Removes a linked email and its preserved .eml file.
    func removeEmail(_ email: EmailMessage, context: ModelContext) async {
        let path = email.storedFileRelativePath
        deleteEndingUndoHistory(email, context: context)
        if !path.isEmpty {
            await attachmentStore.removeFile(atRelativePath: path)
        }
    }

    // MARK: Deletion

    /// Deletes a request and cleans up its stored files.
    func delete(_ request: RecordsRequest, context: ModelContext) async {
        var paths = request.attachmentList.map(\.relativePath).filter { !$0.isEmpty }
        paths += request.emailList.map(\.storedFileRelativePath).filter { !$0.isEmpty }
        releaseLinkedFiles(of: request.attachmentList)
        deleteEndingUndoHistory(request, context: context)
        await attachmentStore.removeFiles(atRelativePaths: paths)
        rescheduleNotifications(context: context)
    }

    /// Deletes a workspace, its requests, and every stored file underneath.
    func delete(_ workspace: Workspace, context: ModelContext) async {
        var paths: [String] = []
        for request in workspace.requestList {
            paths += request.attachmentList.map(\.relativePath).filter { !$0.isEmpty }
            paths += request.emailList.map(\.storedFileRelativePath).filter { !$0.isEmpty }
            releaseLinkedFiles(of: request.attachmentList)
        }
        deleteEndingUndoHistory(workspace, context: context)
        await attachmentStore.removeFiles(atRelativePaths: paths)
        rescheduleNotifications(context: context)
    }

    /// Closes sandbox access to linked files that are going away.
    func releaseLinkedFiles(of attachments: [Attachment]) {
        for bookmark in attachments.compactMap(\.bookmarkData) {
            attachmentStore.releaseReferencedFile(bookmarkData: bookmark)
        }
    }

    // MARK: Restoring a snapshot (undoing an assistant's change)

    /// Takes back one change to a request: the fields it changed go back
    /// to their values in `snapshot`, and the timeline entries, notes,
    /// fees, files and correspondence that appeared by `after` go. Fields
    /// the change didn't touch keep whatever they hold now, so later,
    /// unrelated edits survive. The caller checks first that each changed
    /// field still holds its `after` value. Files go with their rows, so,
    /// as for any deletion of files, the undo history ends here.
    func restore(
        _ request: RecordsRequest,
        to snapshot: RequestSnapshot,
        removingRowsAddedBy after: RequestSnapshot,
        context: ModelContext
    ) async {
        let added = snapshot.childrenAdded(in: after)
        func isAdded(_ kind: String, _ model: some PersistentModel) -> Bool {
            added[kind]?.contains(model.persistentModelID) == true
        }
        let changed = snapshot.fieldsDiffering(from: after)

        let undoManager = context.undoManager
        context.undoManager = nil
        for field in RequestSnapshot.stringFields where changed.contains(field.name) {
            request[keyPath: field.keyPath] = snapshot.strings[field.name] ?? ""
        }
        for field in RequestSnapshot.dateFields where changed.contains(field.name) {
            request[keyPath: field.keyPath] = snapshot.dates[field.name]
        }
        for field in RequestSnapshot.boolFields where changed.contains(field.name) {
            request[keyPath: field.keyPath] = snapshot.bools[field.name] ?? false
        }
        if changed.contains("workspace") {
            request.workspace = snapshot.workspace.flatMap { existing(Workspace.self, $0, in: context) }
        }
        if changed.contains("agency") {
            request.agency = snapshot.agency.flatMap { existing(Agency.self, $0, in: context) }
        }
        if changed.contains("batch") {
            request.batch = snapshot.batch.flatMap { existing(RequestBatch.self, $0, in: context) }
        }
        if changed.contains("tags") {
            request.tags = snapshot.tags.compactMap { existing(Tag.self, $0, in: context) }
        }
        request.updatedAt = .now

        var paths: [String] = []
        let attachments = request.attachmentList.filter { isAdded("attachments", $0) }
        releaseLinkedFiles(of: attachments)
        for attachment in attachments {
            paths.append(attachment.relativePath)
            context.delete(attachment)
        }
        for email in request.emailList where isAdded("emails", email) {
            paths.append(email.storedFileRelativePath)
            context.delete(email)
        }
        request.eventList.filter { isAdded("events", $0) }.forEach(context.delete)
        request.noteList.filter { isAdded("notes", $0) }.forEach(context.delete)
        request.feeList.filter { isAdded("fees", $0) }.forEach(context.delete)
        request.appealList.filter { isAdded("appeals", $0) }.forEach(context.delete)
        request.exemptionList.filter { isAdded("exemptions", $0) }.forEach(context.delete)
        request.clockPauseList.filter { isAdded("clock_pauses", $0) }.forEach(context.delete)
        (request.linksOut ?? []).filter { isAdded("links", $0) }.forEach(context.delete)
        request.releaseList.filter { isAdded("releases", $0) }.forEach(context.delete)
        try? context.save()
        context.undoManager = undoManager
        undoManager?.removeAllActions()

        await attachmentStore.removeFiles(atRelativePaths: paths.filter { !$0.isEmpty })
        rescheduleNotifications(context: context)
    }

    /// The live record with this identity, or nil once it's gone.
    func existing<Model: PersistentModel>(
        _ type: Model.Type,
        _ identifier: PersistentIdentifier,
        in context: ModelContext
    ) -> Model? {
        var descriptor = FetchDescriptor<Model>(predicate: #Predicate { $0.persistentModelID == identifier })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    // MARK: Notifications

    /// Rebuilds notification schedules from every request in the store,
    /// and has the Dock badge and menu bar glance catch up: every step
    /// that changes a deadline ends here.
    /// Snapshots are taken synchronously so the async scheduling work never
    /// touches live models (they could be deleted mid-flight).
    func rescheduleNotifications(context: ModelContext) {
        glance?.setNeedsRefresh(context: context)
        let reminders = deadlineReminders(context: context)
        let notifications = notifications
        let settings = settings
        // Serialize rebuilds: rapid successive mutations must not let an
        // older snapshot's clear-and-rebuild finish after a newer one.
        rescheduleTask?.cancel()
        rescheduleTask = Task {
            await notifications.refreshSchedules(reminders: reminders, settings: settings)
        }
    }

    /// Every reminder the library calls for right now: running response
    /// deadlines, appeal filing windows while an appeal is prepared, and
    /// follow-up dates, on requests that aren't archived.
    func deadlineReminders(context: ModelContext) -> [DeadlineReminder] {
        // Archived requests never remind.
        let requests = ((try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []).unarchived
        let leadDays = settings.notifyDueSoon ? settings.dueSoonLeadDays : 0
        var reminders: [DeadlineReminder] = requests.compactMap { request in
            // A date the agency gave a request no law gives a deadline is
            // an estimate: it is followed up, never announced as overdue.
            guard deadlineEngine.deadlineRuns(for: request, statusCatalog: statusCatalog),
                  deadlineEngine.hasLegalDeadline(request),
                  let due = request.effectiveDueDate else { return nil }
            return DeadlineReminder(
                uid: request.uid,
                title: request.displayTitle,
                agencyName: request.agency?.displayName ?? request.municipality,
                dueDate: due,
                kind: .response,
                dueSoonOn: deadlineEngine.dueSoonReminderDate(for: due, leadDays: leadDays, lawID: request.lawID),
                overdueOn: deadlineEngine.overdueReminderDate(for: due),
                leadDays: leadDays
            )
        }
        // Appeal filing deadlines: only while an appeal is being prepared.
        for request in requests {
            guard let appeal = request.currentAppeal,
                  appeal.status == .preparing,
                  let deadline = appeal.filingDeadline else { continue }
            reminders.append(DeadlineReminder(
                uid: request.uid,
                title: request.displayTitle,
                agencyName: appeal.displayVenueName,
                dueDate: deadline,
                kind: .appealFiling,
                dueSoonOn: deadlineEngine.appealReminderDate(for: deadline, leadDays: leadDays),
                overdueOn: deadlineEngine.overdueReminderDate(for: deadline),
                leadDays: leadDays
            ))
        }
        // Follow-up dates: computed, set by hand, or snoozed to.
        for request in requests {
            guard let followUp = deadlineEngine.followUpDate(for: request, statusCatalog: statusCatalog) else { continue }
            reminders.append(DeadlineReminder(
                uid: request.uid,
                title: request.displayTitle,
                agencyName: request.agency?.displayName ?? request.municipality,
                dueDate: followUp,
                kind: .followUp,
                overdueOn: followUp,
                leadDays: 0
            ))
        }
        return reminders
    }

    // MARK: Helpers

    func makeAttachment(from stored: StoredFile) -> Attachment {
        let attachment = Attachment(fileName: stored.fileName)
        attachment.relativePath = stored.relativePath
        attachment.bookmarkData = stored.bookmarkData
        attachment.storageMode = stored.bookmarkData == nil ? .copied : .referenced
        attachment.contentTypeIdentifier = stored.contentTypeIdentifier
        attachment.byteCount = stored.byteCount
        attachment.sha256 = stored.sha256
        return attachment
    }

    func appendEvent(
        _ kind: TimelineEventKind,
        to request: RecordsRequest,
        title: String = "",
        detail: String = "",
        occurredAt: Date = .now
    ) {
        let event = TimelineEvent(kind: kind, title: title, detail: detail, occurredAt: occurredAt)
        event.request = request
        request.modelContext?.insert(event)
        // For requests not yet inserted, the relationship carries the event in.
        if request.modelContext == nil {
            request.events = request.eventList + [event]
        }
    }

    /// Deletes a record whose files go with it, ending the undo history.
    /// Nothing is registered for the deletion itself: the history is
    /// cleared straight after, and registering it made SwiftData trap
    /// ("A snapshot should exist before creating a new snapshot for undo")
    /// when the record had been changed in an earlier undoable step.
    /// Pausing undo registration isn't enough to avoid that; with the undo
    /// manager detached, SwiftData takes no undo snapshots at all.
    func deleteEndingUndoHistory(_ model: some PersistentModel, context: ModelContext) {
        let undoManager = context.undoManager
        context.undoManager = nil
        context.delete(model)
        try? context.save()
        context.undoManager = undoManager
        undoManager?.removeAllActions()
    }

    /// Saves, naming the step on the Edit menu ("Undo Change Status").
    func save(_ context: ModelContext, undoName: String? = nil) {
        try? context.saveForUndo()
        // Naming is only valid inside an open undo group; outside one (no
        // window, or a step that registered nothing) the menu stays "Undo".
        if let undoName, let undoManager = context.undoManager, undoManager.groupingLevel > 0 {
            undoManager.setActionName(undoName)
        }
    }
}
