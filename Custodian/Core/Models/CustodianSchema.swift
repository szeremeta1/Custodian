//
//  CustodianSchema.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Versioned schema and migration plan. Each schema version is a frozen
//  snapshot (see CustodianSchemaV1…V8.swift); the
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

import Foundation
import os
import SwiftData

nonisolated enum CustodianSchemaV9: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(9, 0, 0) }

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
        ]
    }
}

nonisolated enum CustodianMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            CustodianSchemaV1.self, CustodianSchemaV2.self, CustodianSchemaV3.self,
            CustodianSchemaV4.self, CustodianSchemaV5.self, CustodianSchemaV6.self,
            CustodianSchemaV7.self, CustodianSchemaV8.self, CustodianSchemaV9.self,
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
        ]
    }

    /// Related reference numbers read from the V8 store, waiting for the
    /// V9 store they become links in. Held only while one migration runs.
    private static let pendingLinks = OSAllocatedUnfairLock<[RegisterFieldRetirement.PendingLink]>(initialState: [])

    /// V8 → V9. The schema change itself is inferred, as in a lightweight
    /// stage; the two steps around it keep what the dropped register
    /// fields held. A store is migrated by the thread that opens it, and
    /// the app and its tests open stores on the main thread, which is what
    /// lets the steps use the main-actor models.
    private static var retireRegisterFields: MigrationStage {
        .custom(
            fromVersion: CustodianSchemaV8.self,
            toVersion: CustodianSchemaV9.self,
            willMigrate: { context in
                // Only this step uses the context while it runs.
                nonisolated(unsafe) let store = context
                let links = try MainActor.assumeIsolated {
                    try RegisterFieldRetirement.moveLeftoversIntoNotes(in: store)
                }
                pendingLinks.withLock { $0 = links }
            },
            didMigrate: { context in
                nonisolated(unsafe) let store = context
                let links = pendingLinks.withLock { pending in
                    let links = pending
                    pending = []
                    return links
                }
                try MainActor.assumeIsolated {
                    try RegisterFieldRetirement.linkRelatedRequests(links, in: store)
                }
            }
        )
    }
}

/// Convenience alias for the current schema version.
typealias CurrentSchema = CustodianSchemaV9
