//
//  CustodianSchemaV10.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  FROZEN snapshot of the schema of the batch requests release (V9 plus
//  the RequestBatch model and the optional RecordsRequest.batch; see
//  CustodianSchema.swift). These nested model classes exist so the
//  migration plan can describe the V10 → V11 transition; application
//  code never touches them otherwise.
//  Do not edit — history doesn't change.
//

import Foundation
import SwiftData

nonisolated enum CustodianSchemaV10: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(10, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [
            Workspace.self,
            RecordsRequest.self,
            Agency.self,
            Contact.self,
            Tag.self,
            TimelineEvent.self,
            Note.self,
            FeeRecord.self,
            Attachment.self,
            EmailMessage.self,
            RequestTemplate.self,
            FormTemplate.self,
            StatusDefinition.self,
            Appeal.self,
            ExemptionClaim.self,
            ImportBatch.self,
            ClockPause.self,
            RequestLink.self,
            ReleaseEntry.self,
            RequestBatch.self,
        ]
    }

    @Model
    final class Workspace {
        var name: String = ""
        var summary: String = ""
        var iconSystemName: String = "folder"
        var colorHex: String = "#0A84FF"
        var sortOrder: Int = 0
        var isArchived: Bool = false
        var defaultLawID: String = "us-nj-opra"
        var importBatchID: UUID?
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        @Relationship(deleteRule: .cascade, inverse: \RecordsRequest.workspace)
        var requests: [RecordsRequest]?
        @Relationship(deleteRule: .cascade, inverse: \Note.workspace)
        var notes: [Note]?
        @Relationship(deleteRule: .nullify, inverse: \Contact.workspace)
        var contacts: [Contact]?

        init() {}
    }

    @Model
    final class RecordsRequest {
        var uid: UUID = UUID()
        var title: String = ""
        var requestText: String = ""
        var lawID: String = "us-nj-opra"
        var statusKey: String = "draft"
        var custodianName: String = ""
        var municipality: String = ""
        var county: String = ""
        var submittedAt: Date?
        var submissionMethodRaw: String = "email"
        var confirmationNumber: String = ""
        var statutoryDueAt: Date?
        var extendedDueAt: Date?
        var overrideDueAt: Date?
        var extensionTierID: String = ""
        var extensionNoticeOn: Date?
        var acknowledgedAt: Date?
        var agencyReceivedAt: Date?
        var completedAt: Date?
        var assignedTo: String = ""
        var recordsReceivedSummary: String = ""
        var referenceURLString: String = ""
        var isCommercialUse: Bool = false
        var feeCategoryRaw: String = ""
        var expeditedRequested: Bool = false
        var registerID: String = ""
        var channelDetail: String = ""
        var recipient: String = ""
        var topic: String = ""
        var identifiers: String = ""
        var lastReplyAt: Date?
        var agencyStatedDueAt: Date?
        var followUpOverrideAt: Date?
        var archivedAt: Date?
        var importBatchID: UUID?
        var importedDueDateSourceRaw: String = ""
        var timelineSealCount: Int = 0
        var timelineHeadSeal: String = ""
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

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
        @Relationship(deleteRule: .cascade, inverse: \ClockPause.request)
        var clockPauses: [ClockPause]?
        @Relationship(deleteRule: .cascade, inverse: \RequestLink.source)
        var linksOut: [RequestLink]?
        @Relationship(deleteRule: .cascade, inverse: \RequestLink.target)
        var linksIn: [RequestLink]?
        @Relationship(deleteRule: .cascade, inverse: \ReleaseEntry.request)
        var releases: [ReleaseEntry]?

        var batch: RequestBatch?

        init() {}
    }

    @Model
    final class Agency {
        var name: String = ""
        var municipality: String = ""
        var county: String = ""
        var custodianName: String = ""
        var email: String = ""
        var phone: String = ""
        var fax: String = ""
        var website: String = ""
        var mailingAddress: String = ""
        var preferredSubmissionMethodRaw: String = "email"
        var notes: String = ""
        var parentOrganization: String = ""
        var portalURL: String = ""
        var appealOfficeContact: String = ""
        var defaultLawID: String = ""
        var importBatchID: UUID?
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now

        @Relationship(deleteRule: .nullify, inverse: \RecordsRequest.agency)
        var requests: [RecordsRequest]?
        @Relationship(deleteRule: .nullify, inverse: \Contact.agency)
        var contacts: [Contact]?
        @Relationship(deleteRule: .nullify, inverse: \RequestTemplate.agency)
        var templates: [RequestTemplate]?
        @Relationship(deleteRule: .nullify, inverse: \FormTemplate.agency)
        var forms: [FormTemplate]?

        init() {}
    }

    @Model
    final class Contact {
        var name: String = ""
        var role: String = ""
        var organization: String = ""
        var email: String = ""
        var phone: String = ""
        var notes: String = ""
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now
        var agency: Agency?
        var workspace: Workspace?

        init() {}
    }

    @Model
    final class Tag {
        var name: String = ""
        var colorHex: String = "#8E8E93"
        var importBatchID: UUID?
        var createdAt: Date = Date.now

        @Relationship(deleteRule: .nullify, inverse: \RecordsRequest.tags)
        var requests: [RecordsRequest]?

        init() {}
    }

    @Model
    final class TimelineEvent {
        var kindRaw: String = "custom"
        var title: String = ""
        var detail: String = ""
        var occurredAt: Date = Date.now
        var importBatchID: UUID?
        var createdAt: Date = Date.now
        var sealOrder: Int = 0
        var seal: String = ""
        var previousSeal: String = ""
        var sealedAt: Date?
        var supersededSealOrders: String = ""
        var request: RecordsRequest?

        init() {}
    }

    @Model
    final class Note {
        var text: String = ""
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now
        var request: RecordsRequest?
        var workspace: Workspace?

        init() {}
    }

    @Model
    final class FeeRecord {
        var amount: Decimal = Decimal.zero
        var kindRaw: String = "charged"
        var note: String = ""
        var incurredAt: Date = Date.now
        var importBatchID: UUID?
        var createdAt: Date = Date.now
        var request: RecordsRequest?

        init() {}
    }

    @Model
    final class Attachment {
        var fileName: String = ""
        var relativePath: String = ""
        var bookmarkData: Data?
        var storageModeRaw: String = "copied"
        var contentTypeIdentifier: String = ""
        var byteCount: Int64 = 0
        var addedAt: Date = Date.now
        var ocrText: String = ""
        var ocrStateRaw: String = "pending"
        var sha256: String = ""
        var originalFileName: String = ""
        var documentKindRaw: String = ""
        var importBatchID: UUID?
        var originalModifiedAt: Date?
        var needsReview: Bool = false
        var matchNote: String = ""
        var request: RecordsRequest?

        init() {}
    }

    @Model
    final class EmailMessage {
        var subject: String = ""
        var sender: String = ""
        var recipients: String = ""
        var sentAt: Date?
        var bodyPreview: String = ""
        var directionRaw: String = "incoming"
        var storedFileRelativePath: String = ""
        var addedAt: Date = Date.now
        var messageID: String = ""
        var inReplyTo: String = ""
        var references: String = ""
        var sha256: String = ""
        var importBatchID: UUID?
        var request: RecordsRequest?

        init() {}
    }

    @Model
    final class RequestTemplate {
        var name: String = ""
        var summary: String = ""
        var kindRaw: String = "request-letter"
        var bodyText: String = ""
        var lawID: String = "us-nj-opra"
        var isBuiltIn: Bool = false
        var builtInIdentifier: String = ""
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now
        var agency: Agency?

        init() {}
    }

    @Model
    final class FormTemplate {
        var name: String = ""
        var summary: String = ""
        var lawID: String = "us-nj-opra"
        var municipality: String = ""
        var county: String = ""
        var fileName: String = ""
        var relativePath: String = ""
        var contentTypeIdentifier: String = ""
        var byteCount: Int64 = 0
        var addedAt: Date = Date.now
        var updatedAt: Date = Date.now
        var agency: Agency?

        init() {}
    }

    @Model
    final class StatusDefinition {
        var key: String = ""
        var name: String = ""
        var colorHex: String = "#8E8E93"
        var systemImage: String = "circle"
        var sortOrder: Int = 0
        var isBuiltIn: Bool = false
        var isOpen: Bool = true
        var deadlineApplies: Bool = false

        init() {}
    }

    @Model
    final class Appeal {
        var venueID: String = ""
        var venueName: String = ""
        var statusRaw: String = "preparing"
        var outcomeRaw: String = ""
        var deniedOn: Date = Date.now
        var filingDeadline: Date?
        var filedOn: Date?
        var docketNumber: String = ""
        var decidedOn: Date?
        var decisionSummary: String = ""
        var notes: String = ""
        var previousStatusKey: String = ""
        var previousCompletedAt: Date?
        var createdAt: Date = Date.now
        var updatedAt: Date = Date.now
        var request: RecordsRequest?
        @Relationship(deleteRule: .nullify, inverse: \ExemptionClaim.appeal)
        var exemptions: [ExemptionClaim]?

        init() {}
    }

    @Model
    final class ExemptionClaim {
        var code: String = ""
        var name: String = ""
        var lawID: String = "us-nj-opra"
        var detail: String = ""
        var claimedOn: Date = Date.now
        var outcomeRaw: String = "pending"
        var createdAt: Date = Date.now
        var request: RecordsRequest?
        var appeal: Appeal?

        init() {}
    }

    @Model
    final class ImportBatch {
        var uid: UUID = UUID()
        var startedAt: Date = Date.now
        var finishedAt: Date?
        var sourceSummary: String = ""
        var kindRaw: String = "requests"
        var stateRaw: String = "running"
        var requestsAdded: Int = 0
        var requestsUpdated: Int = 0
        var documentsAdded: Int = 0
        var emailsAdded: Int = 0
        var skipped: Int = 0
        var needsReview: Int = 0
        var failures: Int = 0
        var failureLog: String = ""
        var changeLogData: Data?
        var resumeData: Data?
        var revertedAt: Date?

        init() {}
    }

    @Model
    final class ClockPause {
        var uid: UUID = UUID()
        var startedOn: Date = Date.now
        var endedOn: Date?
        var reason: String = ""
        var businessDaysAdded: Int = 0
        var createdAt: Date = Date.now

        var request: RecordsRequest?

        init() {}
    }

    @Model
    final class RequestLink {
        var uid: UUID = UUID()
        var kindRaw: String = "related"
        var note: String = ""
        var createdAt: Date = Date.now

        var source: RecordsRequest?
        var target: RecordsRequest?

        init() {}
    }

    @Model
    final class ReleaseEntry {
        var uid: UUID = UUID()
        var receivedOn: Date = Date.now
        var pagesReleasedInFull: Int = 0
        var pagesReleasedInPart: Int = 0
        var pagesWithheld: Int = 0
        var note: String = ""
        var createdAt: Date = Date.now
        var importBatchID: UUID?

        var request: RecordsRequest?

        init() {}
    }

    @Model
    final class RequestBatch {
        var uid: UUID = UUID()
        var name: String = ""
        var requestText: String = ""
        var note: String = ""
        var createdAt: Date = Date.now
        var importBatchID: UUID?

        @Relationship(deleteRule: .nullify, inverse: \RecordsRequest.batch)
        var requests: [RecordsRequest]?

        init() {}
    }
}
