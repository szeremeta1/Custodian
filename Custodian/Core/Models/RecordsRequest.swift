//
//  RecordsRequest.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The central entity: a single public-records request tracked from
//  draft through completion. Venue fields (custodian, municipality,
//  county) are denormalized from the agency at creation time so that
//  later edits to the agency never rewrite the historical record.
//

import Foundation
import SwiftData

@Model
final class RecordsRequest {
    // MARK: Identity & content
    /// Stable identity used for notification identifiers and export/import
    /// round-trips (persistent model IDs are store-specific).
    var uid: UUID = UUID()

    var title: String = ""
    var requestText: String = ""

    /// Identifier of the governing public-records law (see `LawRegistry`).
    var lawID: String = NewJerseyOPRA.lawID

    /// Key into the status catalog (see `StatusDefinition` / `BuiltInStatus`).
    var statusKey: String = BuiltInStatus.draft.rawValue

    // MARK: Venue (denormalized from agency; independently editable)
    var custodianName: String = ""
    var municipality: String = ""
    var county: String = ""

    // MARK: Submission
    var submittedAt: Date?
    var submissionMethodRaw: String = SubmissionMethod.email.rawValue
    var confirmationNumber: String = ""

    // MARK: Deadlines
    /// Due date computed by the deadline engine when the request is submitted.
    var statutoryDueAt: Date?
    /// Due date after the agency was granted an extension.
    var extendedDueAt: Date?
    /// Manual override; wins over both dates above when set.
    var overrideDueAt: Date?
    /// Statutory extension tier the custodian invoked (see
    /// `PublicRecordsLaw.extensionTiers`, e.g. OPRA 2024's 14-day
    /// Daniel's Law track); empty for custom extensions.
    var extensionTierID: String = ""
    /// When the custodian's extension notice arrived. OPRA 2024 requires
    /// notice within the original response window — a later date is
    /// evidence of a deemed denial.
    var extensionNoticeOn: Date?

    /// When the agency received the request, if later than it was sent
    /// (V7). The statutory clock runs from this day when it's set.
    var agencyReceivedAt: Date?

    // MARK: Milestones
    var acknowledgedAt: Date?
    var completedAt: Date?

    // MARK: Tracking
    var assignedTo: String = ""
    var recordsReceivedSummary: String = ""
    var referenceURLString: String = ""
    var isCommercialUse: Bool = false

    /// FOIA requester fee category (see `FOIAFeeCategory`); empty for
    /// laws without fee categories (OPRA).
    var feeCategoryRaw: String = ""
    /// FOIA expedited processing requested (5 U.S.C. § 552(a)(6)(E)).
    var expeditedRequested: Bool = false

    // MARK: Tracking details (V4)
    // Added in V4 for a records-register sync that has since been removed.
    // V9 dropped the seven fields nothing wrote or showed (type, kind,
    // status note, file references, related rows, synced status and
    // date); their contents moved into a note on each request and into
    // linked requests (see `RegisterFieldRetirement`).
    /// The request's own reference number, e.g. "R-042". Unique when set.
    var registerID: String = ""
    /// Delivery channel exactly as logged ("email+portal");
    /// `submissionMethod` is its normalized form.
    var channelDetail: String = ""
    /// Address or portal the request went to.
    var recipient: String = ""
    /// Investigation or subject the request belongs to.
    var topic: String = ""
    /// Lots, tail numbers, case numbers and other identifiers named in it.
    var identifiers: String = ""
    /// Most recent reply from the agency.
    var lastReplyAt: Date?
    /// A due date the agency itself stated ("due 15 Dec 2026").
    var agencyStatedDueAt: Date?
    /// Manual follow-up date; wins over the computed follow-up date.
    var followUpOverrideAt: Date?

    // MARK: Archive (V5)
    /// When the user archived the request; nil while it isn't archived.
    /// Archiving only hides: the status, deadlines and history stay as they
    /// were, and unarchiving brings the request back unchanged. Read it
    /// through `isArchived` and `RecordsRequest.unarchived`.
    var archivedAt: Date?

    // MARK: Import (V6)
    /// The import that created this request; nil for requests made in the
    /// app. Reverting that import deletes the request.
    var importBatchID: UUID?
    /// Where the imported due date came from: "given" (a column in the
    /// file) or "computed" (worked out from the filed date and the law).
    /// Empty for requests made in the app. See `ImportedDueDateSource`.
    var importedDueDateSourceRaw: String = ""

    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    // MARK: Relationships
    // To-many relationships are optional (CloudKit requirement); use the
    // non-optional `…List` / `…ByDate` accessors below.
    var workspace: Workspace?
    var agency: Agency?
    var tags: [Tag]?

    @Relationship(deleteRule: .cascade, inverse: \Attachment.request)
    var attachments: [Attachment]?

    @Relationship(deleteRule: .cascade, inverse: \TimelineEvent.request)
    var events: [TimelineEvent]?

    @Relationship(deleteRule: .cascade, inverse: \Note.request)
    var notes: [Note]?

    @Relationship(deleteRule: .cascade, inverse: \FeeRecord.request)
    var fees: [FeeRecord]?

    @Relationship(deleteRule: .cascade, inverse: \EmailMessage.request)
    var emails: [EmailMessage]?

    @Relationship(deleteRule: .cascade, inverse: \Appeal.request)
    var appeals: [Appeal]?

    @Relationship(deleteRule: .cascade, inverse: \ExemptionClaim.request)
    var exemptions: [ExemptionClaim]?

    // MARK: Timeline seal (V8; written only by `TimelineSealer`)

    /// How many timeline entries have ever been sealed on this request.
    /// Numbers are never reused, so a missing one is a removed entry.
    var timelineSealCount: Int = 0
    /// The newest seal: one value that stands for the whole timeline.
    var timelineHeadSeal: String = ""

    /// Times the statutory clock was stopped (V7).
    @Relationship(deleteRule: .cascade, inverse: \ClockPause.request)
    var clockPauses: [ClockPause]?

    // MARK: Linked requests and releases (V9)

    /// Links that start here: "this request is a follow-up of that one".
    @Relationship(deleteRule: .cascade, inverse: \RequestLink.source)
    var linksOut: [RequestLink]?
    /// Links that end here: "that request is a follow-up of this one".
    @Relationship(deleteRule: .cascade, inverse: \RequestLink.target)
    var linksIn: [RequestLink]?

    /// What each response released, in pages (the release ledger).
    @Relationship(deleteRule: .cascade, inverse: \ReleaseEntry.request)
    var releases: [ReleaseEntry]?

    // MARK: Batch (V10)

    /// The batch this request was filed in, when it is one of several
    /// agencies sent the same request. Nil for a request on its own.
    var batch: RequestBatch?

    init(title: String = "", workspace: Workspace? = nil, agency: Agency? = nil) {
        self.title = title
        self.workspace = workspace
        self.agency = agency
        self.lawID = Self.defaultLawID(workspace: workspace, agency: agency)
        if let agency {
            adoptAgencyDefaults(from: agency)
        }
    }

    /// The law a new request to `agency` in `workspace` starts under. The
    /// agency knows its own law best: picking the FBI makes this a FOIA
    /// request regardless of the workspace default.
    static func defaultLawID(workspace: Workspace?, agency: Agency?) -> String {
        if let agencyLaw = agency?.defaultLawID, !agencyLaw.isEmpty {
            return agencyLaw
        }
        return workspace?.defaultLawID ?? NewJerseyOPRA.lawID
    }
}

// MARK: - Conveniences

extension RecordsRequest {
    var displayTitle: String {
        title.isEmpty ? "Untitled Request" : title
    }

    var submissionMethod: SubmissionMethod {
        get { SubmissionMethod(rawValue: submissionMethodRaw) ?? .email }
        set { submissionMethodRaw = newValue.rawValue }
    }

    /// The date the response is due: the agency has until the end of this
    /// day. A manual override wins. Otherwise it is the extended date (or,
    /// with no extension, the statutory one), or a later date the agency
    /// itself gave: an agency that says "you'll have it by the 3rd" isn't
    /// late, and isn't chased, before the 3rd has passed. A stated date
    /// earlier than the law's never shortens the deadline.
    var effectiveDueDate: Date? {
        if let overrideDueAt { return overrideDueAt }
        let computed = extendedDueAt ?? statutoryDueAt
        guard let agencyStatedDueAt else { return computed }
        guard let computed else { return agencyStatedDueAt }
        return max(computed, agencyStatedDueAt)
    }

    /// Where `effectiveDueDate` comes from.
    var dueDateBasis: DueDateBasis? {
        guard let due = effectiveDueDate else { return nil }
        if overrideDueAt != nil { return .manualOverride }
        if let agencyStatedDueAt, agencyStatedDueAt == due, (extendedDueAt ?? statutoryDueAt) != due { return .agencyStated }
        return extendedDueAt != nil ? .extension : .statutory
    }

    /// The agency's own closed days (see `AgencyClosures`); none for a
    /// request with no agency.
    var agencyClosures: AgencyClosures {
        guard let text = agency?.closedDays, !text.isEmpty else { return .none }
        return AgencyClosures(text: text)
    }

    var hasManualDeadlineOverride: Bool {
        overrideDueAt != nil
    }

    var referenceURL: URL? {
        WebAddress.url(from: referenceURLString)
    }

    // MARK: Non-optional relationship accessors

    var tagList: [Tag] { tags ?? [] }
    var attachmentList: [Attachment] { attachments ?? [] }
    var emailList: [EmailMessage] { emails ?? [] }
    var feeList: [FeeRecord] { fees ?? [] }
    var eventList: [TimelineEvent] { events ?? [] }
    var noteList: [Note] { notes ?? [] }
    var appealList: [Appeal] { appeals ?? [] }
    var exemptionList: [ExemptionClaim] { exemptions ?? [] }
    var clockPauseList: [ClockPause] { clockPauses ?? [] }
    var releaseList: [ReleaseEntry] { releases ?? [] }

    /// The pause in force, while the statutory clock is stopped.
    var openClockPause: ClockPause? {
        clockPauseList.first(where: \.isOpen)
    }

    /// The day the statutory clock starts: when the agency received the
    /// request if that's recorded, otherwise when it was sent.
    var clockStartDate: Date? {
        agencyReceivedAt ?? submittedAt
    }

    /// OPRA 2024 notice compliance: the custodian's extension notice had to
    /// arrive within the original statutory window. Late (or undated) notice
    /// on a tiered extension is evidence of a deemed denial.
    var extensionNoticeWasLate: Bool {
        guard !extensionTierID.isEmpty,
              let notice = extensionNoticeOn,
              let originalDue = statutoryDueAt else { return false }
        return Calendar.current.startOfDay(for: notice)
            > Calendar.current.startOfDay(for: originalDue)
    }

    /// The most recent appeal, decided or not (drives the appeal card).
    var currentAppeal: Appeal? {
        appealList.max { $0.createdAt < $1.createdAt }
    }

    /// The appeal currently in play (preparing or filed), if any.
    var activeAppeal: Appeal? {
        currentAppeal.flatMap { $0.status.isActive ? $0 : nil }
    }

    var eventsByDate: [TimelineEvent] {
        eventList.sorted {
            $0.occurredAt == $1.occurredAt
                ? $0.createdAt < $1.createdAt
                : $0.occurredAt < $1.occurredAt
        }
    }

    var notesByDate: [Note] {
        noteList.sorted { $0.createdAt > $1.createdAt }
    }

    var attachmentsByDate: [Attachment] {
        attachmentList.sorted { $0.addedAt > $1.addedAt }
    }

    var emailsByDate: [EmailMessage] {
        emailList.sorted { ($0.sentAt ?? $0.addedAt) > ($1.sentAt ?? $1.addedAt) }
    }

    var feesByDate: [FeeRecord] {
        feeList.sorted { $0.incurredAt > $1.incurredAt }
    }

    func addTag(_ tag: Tag) {
        guard !tagList.contains(where: { $0 === tag }) else { return }
        tags = tagList + [tag]
    }

    func removeTag(_ tag: Tag) {
        tags = tagList.filter { $0 !== tag }
    }

    /// Sum of fee entries of a given kind.
    func feeTotal(_ kind: FeeKind) -> Decimal {
        feeList.filter { $0.kind == kind }.reduce(Decimal.zero) { $0 + $1.amount }
    }

    /// Copies venue details from an agency. Called when the agency is first
    /// assigned; the user can freely edit the copies afterward.
    func adoptAgencyDefaults(from agency: Agency) {
        if custodianName.isEmpty { custodianName = agency.custodianName }
        if municipality.isEmpty { municipality = agency.municipality }
        if county.isEmpty { county = agency.county }
        submissionMethodRaw = agency.preferredSubmissionMethodRaw
    }

    /// Days between submission and completion, if both exist.
    var responseDurationDays: Int? {
        guard let submittedAt, let completedAt else { return nil }
        let days = Calendar.current.dateComponents(
            [.day],
            from: Calendar.current.startOfDay(for: submittedAt),
            to: Calendar.current.startOfDay(for: completedAt)
        ).day
        return days.map { max($0, 0) }
    }

    /// One string covering every searchable text field on the request itself.
    var searchableText: String {
        var fields = [
            title, requestText, custodianName, municipality, county,
            confirmationNumber, assignedTo, recordsReceivedSummary,
            agency?.name ?? "",
            registerID, recipient, topic, identifiers,
        ]
        fields += appealList.map { "\($0.venueName) \($0.docketNumber)" }
        return fields.joined(separator: " ")
    }
}

// MARK: - Assignee

extension RecordsRequest {
    /// Finds one request with someone in "Assigned to", if the library has
    /// any. The field is only offered in a library that uses it.
    static var assignedDescriptor: FetchDescriptor<RecordsRequest> {
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.assignedTo != "" })
        descriptor.fetchLimit = 1
        return descriptor
    }
}

// MARK: - Archive

extension RecordsRequest {
    /// Archived requests are out of sight: no list but Archived shows them,
    /// and no count, chart, report or reminder includes them.
    var isArchived: Bool { archivedAt != nil }
}

extension Sequence<RecordsRequest> {
    /// The requests that count: everything not archived. The one rule every
    /// list, statistic and reminder applies, so archived requests drop out
    /// of all of them alike.
    var unarchived: [RecordsRequest] { filter { !$0.isArchived } }

    /// The archived requests, for the Archived list.
    var archived: [RecordsRequest] { filter(\.isArchived) }
}

/// Which date a request's due date is.
nonisolated enum DueDateBasis: String, Sendable {
    /// Counted by the deadline engine from the law's response period.
    case statutory
    /// An extension the agency took or was granted.
    case `extension`
    /// A later date the agency itself gave.
    case agencyStated = "agency-stated"
    /// Set by hand.
    case manualOverride = "manual-override"

    var displayName: String {
        switch self {
        case .statutory: "Statutory"
        case .extension: "Extended"
        case .agencyStated: "Agency's date"
        case .manualOverride: "Set by hand"
        }
    }
}

/// Where an imported request's due date came from (V6).
nonisolated enum ImportedDueDateSource: String, Codable, Sendable {
    /// A due-date column in the imported file.
    case given
    /// Worked out from the filed date and the law, because the file had none.
    case computed
}

extension RecordsRequest {
    var importedDueDateSource: ImportedDueDateSource? {
        get { ImportedDueDateSource(rawValue: importedDueDateSourceRaw) }
        set { importedDueDateSourceRaw = newValue?.rawValue ?? "" }
    }
}

extension ModelContext {
    /// The request with this identifier, or nil once it's gone.
    func request(withUID uid: UUID) -> RecordsRequest? {
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try? fetch(descriptor).first
    }
}
