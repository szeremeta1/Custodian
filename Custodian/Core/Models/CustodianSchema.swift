//
//  CustodianSchema.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Versioned schema and migration plan. Each schema version is a frozen
//  snapshot (see CustodianSchemaV1…V10.swift); the
//  newest version lists the live model classes. The rest of the app only
//  ever sees `CurrentSchema`.
//
//  V1 → V2 (FOIA release): six additive, defaulted attributes —
//  Agency.parentOrganization / .portalURL / .appealOfficeContact /
//  .defaultLawID, RecordsRequest.feeCategoryRaw / .expeditedRequested.
//
//  V2 → V3 (OPRA 2024 release): additive again — the ExemptionClaim model,
//  RecordsRequest.extensionTierID / .extensionNoticeOn, and the exemption
//  relationships on RecordsRequest and Appeal.
//
//  V3 → V4 (records-register release): fifteen additive, defaulted
//  RecordsRequest attributes that carry a request end to end from the
//  Hub's records register (registerID, channelDetail, recipient,
//  requestTypeRaw, requestKindRaw, topic, identifiers, registerStatusNote,
//  fileReferences, relatedRegisterIDs, lastReplyAt, agencyStatedDueAt,
//  followUpOverrideAt, registerSyncedStatusKey, registerSyncedAt).
//
//  V4 → V5 (archive release): one additive, optional attribute,
//  RecordsRequest.archivedAt. Nil means not archived, so every existing
//  request arrives unarchived.
//
//  V5 → V6 (import release): additive again. The ImportBatch model, and
//  optional or defaulted attributes that tie imported rows to their
//  import and support file dedupe and email threading:
//  Attachment.sha256 / .originalFileName / .documentKindRaw /
//  .importBatchID / .originalModifiedAt / .needsReview / .matchNote,
//  EmailMessage.messageID / .inReplyTo / .references / .sha256 /
//  .importBatchID, RecordsRequest.importBatchID /
//  .importedDueDateSourceRaw, and importBatchID on Agency, Workspace,
//  Tag, TimelineEvent and FeeRecord. Existing rows arrive with empty
//  values and no batch.
//
//  V6 → V7 (assistant parity release): additive again. The ClockPause
//  model (with RecordsRequest.clockPauses) and the optional
//  RecordsRequest.agencyReceivedAt. Existing requests arrive with no
//  pauses and no received date, so every deadline stays where it was.
//
//  V7 → V8 (sealed timeline release): additive again. The seal on each
//  timeline entry (TimelineEvent.sealOrder / .seal / .previousSeal /
//  .sealedAt / .supersededSealOrders) and the running total and newest
//  seal on its request (RecordsRequest.timelineSealCount /
//  .timelineHeadSeal). Existing entries arrive unsealed and are sealed
//  the first time the library opens.
//
//  V8 → V9 (linked requests release): the RequestLink and ReleaseEntry
//  models with their lists on RecordsRequest (linksOut, linksIn,
//  releases), and the first removal: seven RecordsRequest attributes left
//  over from the register sync (requestTypeRaw, requestKindRaw,
//  registerStatusNote, fileReferences, relatedRegisterIDs,
//  registerSyncedStatusKey, registerSyncedAt). Nothing in them is lost:
//  before the columns go, the stage writes whatever they hold into a note
//  on the request, and afterwards it turns related reference numbers into
//  links (see RegisterFieldRetirement).
//  Every stage up to V8 is lightweight; V8 → V9 is a custom stage for
//  that reason alone.
//
//  V9 → V10 (batch requests release): additive again, and lightweight.
//  The RequestBatch model (one request sent to many agencies) and the
//  optional RecordsRequest.batch. Existing requests arrive in no batch,
//  and nothing else about them changes.
//
//  V10 → V11 (deadline correction release): additive and lightweight.
//  One defaulted attribute, Agency.closedDays: the days an agency's
//  offices are closed beyond its law's holiday calendar. Existing
//  agencies arrive with none, so no stored date changes in the migration.
//

import Foundation
import os
import SwiftData

nonisolated enum CustodianSchemaV11: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(11, 0, 0) }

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
}

nonisolated enum CustodianMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            CustodianSchemaV1.self, CustodianSchemaV2.self, CustodianSchemaV3.self,
            CustodianSchemaV4.self, CustodianSchemaV5.self, CustodianSchemaV6.self,
            CustodianSchemaV7.self, CustodianSchemaV8.self, CustodianSchemaV9.self,
            CustodianSchemaV10.self, CustodianSchemaV11.self,
        ]
    }

    static var stages: [MigrationStage] {
        [
            .lightweight(
                fromVersion: CustodianSchemaV1.self,
                toVersion: CustodianSchemaV2.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV2.self,
                toVersion: CustodianSchemaV3.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV3.self,
                toVersion: CustodianSchemaV4.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV4.self,
                toVersion: CustodianSchemaV5.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV5.self,
                toVersion: CustodianSchemaV6.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV6.self,
                toVersion: CustodianSchemaV7.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV7.self,
                toVersion: CustodianSchemaV8.self
            ),
            retireRegisterFields,
            .lightweight(
                fromVersion: CustodianSchemaV9.self,
                toVersion: CustodianSchemaV10.self
            ),
            .lightweight(
                fromVersion: CustodianSchemaV10.self,
                toVersion: CustodianSchemaV11.self
            ),
        ]
    }

    /// Related reference numbers read from the V8 store, waiting for the
    /// V9 store they become links in. Held only while one migration runs.
    private static let pendingLinks = OSAllocatedUnfairLock<[RegisterFieldRetirement.PendingLink]>(initialState: [])

    /// V8 → V9. The schema change itself is inferred, as in a lightweight
    /// stage; the two steps around it keep what the dropped register
    /// fields held.
    private static var retireRegisterFields: MigrationStage {
        .custom(
            fromVersion: CustodianSchemaV8.self,
            toVersion: CustodianSchemaV9.self,
            willMigrate: { context in
                let links = try RegisterFieldRetirement.moveLeftoversIntoNotes(in: context)
                pendingLinks.withLock { $0 = links }
            },
            didMigrate: { context in
                let links = pendingLinks.withLock { pending in
                    let links = pending
                    pending = []
                    return links
                }
                try RegisterFieldRetirement.linkRelatedRequests(links, in: context)
            }
        )
    }
}

/// Convenience alias for the current schema version.
typealias CurrentSchema = CustodianSchemaV11
