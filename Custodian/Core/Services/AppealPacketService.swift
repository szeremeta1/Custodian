//
//  AppealPacketService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Gathers what an appeal packet says from a request (on the main actor,
//  as values), has `AppealPacketRenderer` write the PDF off the main
//  thread, and notes the export on the request's timeline with the
//  file's fingerprint, the way an evidence package is noted. The venue's
//  wording comes from the request's law provider. Nothing else in the
//  library is changed by making a packet.
//

import Foundation
import SwiftData

@MainActor
final class AppealPacketService {
    /// The timeline entry an export leaves; chronologies leave it out.
    static let exportEventTitle = "Appeal Packet Exported"
    /// Timeline entries that record an export, not an event in the case.
    static let exportEventTitles: Set<String> = [exportEventTitle, EvidenceService.exportEventTitle]

    /// A document or saved message that can go in as an exhibit.
    struct Candidate: Identifiable {
        var id: PersistentIdentifier
        var exhibit: AppealPacketInput.Exhibit
        /// Ticked to begin with. The records an agency released are
        /// usually not what an appeal attaches, so they start unticked.
        var isSuggested: Bool
    }

    private let integrity: IntegrityService
    private let attachmentStore: AttachmentStore
    private let statusCatalog: StatusCatalog
    private let lawRegistry: LawRegistry
    private let deadlineEngine: DeadlineEngine
    private let settings: AppSettings
    private let workflow: RequestWorkflowService

    init(
        integrity: IntegrityService,
        attachmentStore: AttachmentStore,
        statusCatalog: StatusCatalog,
        lawRegistry: LawRegistry,
        deadlineEngine: DeadlineEngine,
        settings: AppSettings,
        workflow: RequestWorkflowService
    ) {
        self.integrity = integrity
        self.attachmentStore = attachmentStore
        self.statusCatalog = statusCatalog
        self.lawRegistry = lawRegistry
        self.deadlineEngine = deadlineEngine
        self.settings = settings
        self.workflow = workflow
    }

    // MARK: Choices

    /// Where a denial under the request's law can be challenged.
    func venues(for request: RecordsRequest) -> [AppealVenue] {
        lawRegistry.law(id: request.lawID)?.appealOptions ?? []
    }

    /// The venue of the request's latest appeal, or the law's first.
    func suggestedVenue(for request: RecordsRequest) -> AppealVenue? {
        let venues = venues(for: request)
        if let current = request.currentAppeal, let venue = venues.first(where: { $0.id == current.venueID }) {
            return venue
        }
        return venues.first
    }

    /// The venue's wording for the packet, from the law provider.
    func profile(for request: RecordsRequest, venue: AppealVenue?) -> AppealPacketProfile {
        lawRegistry.law(id: request.lawID)?.appealPacketProfile(for: venue) ?? AppealPacketProfile(
            filingName: "Appeal", venueName: venue?.name ?? "", filerRole: "Requester",
            respondentRole: "Records Custodian", citation: "", filingNotes: AppealPacketProfile.notes(for: venue)
        )
    }

    /// Every document and saved message on the request, oldest first:
    /// the order the exhibits take.
    func candidates(for request: RecordsRequest) -> [Candidate] {
        let documents = request.attachmentList.map { attachment -> Candidate in
            let item = integrity.item(for: attachment)
            let readable = attachment.storageMode == .copied && !attachment.relativePath.isEmpty
                ? attachmentStore.containedURL(forRelativePath: attachment.relativePath)
                : item.url
            return Candidate(
                id: attachment.persistentModelID,
                exhibit: .init(
                    kind: .document, name: attachment.fileName,
                    detail: attachment.documentKind?.displayName ?? "",
                    date: attachment.originalModifiedAt ?? attachment.addedAt,
                    contentURL: readable, originalURL: item.url, recordedSHA256: attachment.sha256
                ),
                isSuggested: attachment.documentKind != .recordsReleased
            )
        }
        let messages = request.emailList.compactMap { email -> Candidate? in
            guard let item = integrity.item(for: email) else { return nil }
            return Candidate(
                id: email.persistentModelID,
                exhibit: .init(
                    kind: .email, name: email.displaySubject, detail: Self.parties(of: email),
                    date: email.sentAt ?? email.addedAt,
                    contentURL: item.url, originalURL: nil, recordedSHA256: email.sha256
                ),
                isSuggested: true
            )
        }
        return (documents + messages).sorted {
            $0.exhibit.date == $1.exhibit.date
                ? $0.exhibit.name.localizedStandardCompare($1.exhibit.name) == .orderedAscending
                : $0.exhibit.date < $1.exhibit.date
        }
    }

    // MARK: Input

    /// Everything the packet says, as values safe to hand off the main
    /// actor. `exhibitIDs` picks the exhibits; nil takes the suggested ones.
    func input(
        for request: RecordsRequest,
        venue: AppealVenue?,
        exhibitIDs: Set<PersistentIdentifier>? = nil,
        now: Date = .now
    ) -> AppealPacketInput {
        let law = lawRegistry.law(id: request.lawID)
        let chosen = candidates(for: request).filter { exhibitIDs?.contains($0.id) ?? $0.isSuggested }
        let exhibitIndex = Dictionary(uniqueKeysWithValues: chosen.enumerated().map { ($1.id, $0) })

        // Anything written since the last save is sealed before it is read.
        request.modelContext?.saveWithoutUndo()
        let seals = TimelineSealer.report(for: request)

        var chronology = request.eventsByDate
            .filter { !ReportingService.bookkeepingKinds.contains($0.kind) && !Self.exportEventTitles.contains($0.title) }
            .map { AppealPacketInput.ChronologyEntry(date: $0.occurredAt, title: $0.title, detail: $0.detail) }
        chronology += request.emailList.map { email in
            AppealPacketInput.ChronologyEntry(
                date: email.sentAt ?? email.addedAt,
                title: "Email \(email.direction == .incoming ? "received" : "sent"): \(email.displaySubject)",
                detail: Self.parties(of: email),
                exhibitIndex: exhibitIndex[email.persistentModelID]
            )
        }
        // A stable sort: entries on the same moment keep timeline order.
        chronology = chronology.enumerated()
            .sorted { $0.element.date == $1.element.date ? $0.offset < $1.offset : $0.element.date < $1.element.date }
            .map(\.element)

        let appeal = request.appealList
            .filter { venue == nil || $0.venueID == venue?.id }
            .max { $0.createdAt < $1.createdAt }
        let appealFacts = appeal.map { appeal in
            AppealPacketInput.AppealFacts(
                status: appeal.status.displayName, deniedOn: appeal.deniedOn, fileBy: appeal.filingDeadline,
                filedOn: appeal.filedOn, docketNumber: appeal.docketNumber
            )
        }
        let catalog = law?.exemptionCatalog ?? []
        let exemptions = request.exemptionList
            .sorted { $0.claimedOn == $1.claimedOn ? $0.createdAt < $1.createdAt : $0.claimedOn < $1.claimedOn }
            .map { claim in
                AppealPacketInput.Exemption(
                    name: claim.displayName,
                    citation: catalog.first { $0.id == claim.code }?.citation ?? "",
                    basis: claim.detail, claimedOn: claim.claimedOn, outcome: claim.outcome.displayName
                )
            }
        let releases = request.releasesByDate.map { release in
            AppealPacketInput.Release(
                receivedOn: release.receivedOn, pagesInFull: release.pagesReleasedInFull,
                pagesInPart: release.pagesReleasedInPart, pagesWithheld: release.pagesWithheld, note: release.note
            )
        }
        let seal = EvidencePackageInput.TimelineSealSummary(
            newestSeal: seals.headSeal, sealedEntries: seals.sealedCount, intact: seals.isIntact,
            altered: Array(Set(seals.altered + seals.brokenLinks)).sorted(), removed: seals.removed
        )
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

        var input = AppealPacketInput(
            profile: profile(for: request, venue: venue),
            lawName: law?.displayName ?? "",
            lawCitation: law?.citation ?? "",
            title: request.displayTitle,
            timelineSeal: seal,
            createdAt: now,
            appVersion: version
        )
        input.referenceNumber = request.registerID
        input.confirmationNumber = request.confirmationNumber
        input.agencyName = request.agency?.name ?? ""
        input.custodianName = request.custodianName
        input.requesterName = settings.requesterName
        input.requestText = request.requestText
        input.statusName = statusCatalog.name(for: request.statusKey)
        input.submissionMethod = request.submittedAt == nil ? "" : request.submissionMethod.displayName
        input.recipient = request.recipient
        input.submittedOn = request.submittedAt
        input.receivedByAgencyOn = request.agencyReceivedAt
        input.statutoryDueOn = request.statutoryDueAt
        input.dueOn = request.effectiveDueDate
        input.appeal = appealFacts
        input.chronology = chronology
        input.exemptions = exemptions
        input.releases = releases
        input.releaseSummary = request.releaseList.isEmpty ? "" : request.releaseTotals.summary
        input.exhibits = chosen.map(\.exhibit)
        input.calendar = deadlineEngine.calendar
        return input
    }

    // MARK: Export

    /// Writes the packet and records the export on the timeline.
    func export(
        _ request: RecordsRequest,
        venue: AppealVenue?,
        exhibitIDs: Set<PersistentIdentifier>? = nil,
        to destination: URL,
        context: ModelContext,
        now: Date = .now
    ) async throws -> AppealPacketResult {
        let input = input(for: request, venue: venue, exhibitIDs: exhibitIDs, now: now)
        let result = try await Task.detached(priority: .userInitiated) {
            try AppealPacketRenderer.write(input, to: destination)
        }.value

        let filing = [input.profile.filingName, input.profile.venueName].filter { !$0.isEmpty }.joined(separator: ", ")
        workflow.appendEvent(
            .custom, to: request,
            title: Self.exportEventTitle,
            detail: "\(filing). \(result.pageCount) page\(result.pageCount == 1 ? "" : "s"), "
                + "\(result.includedExhibits) exhibit\(result.includedExhibits == 1 ? "" : "s"). "
                + "File fingerprint (SHA-256): \(result.fingerprint)"
                + (input.timelineSeal.newestSeal.isEmpty ? "" : ". Timeline seal at export: \(input.timelineSeal.newestSeal)"),
            occurredAt: now
        )
        request.updatedAt = now
        context.saveWithoutUndo()
        return result
    }

    /// "From records@example.gov to me@example.org".
    private static func parties(of email: EmailMessage) -> String {
        [email.sender.isEmpty ? "" : "From \(email.sender)", email.recipients.isEmpty ? "" : "to \(email.recipients)"]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
}
