//
//  CustodianSchema.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Versioned schema and migration plan. Each schema version is a frozen
//  snapshot (see CustodianSchemaV1/V2/V3.swift); the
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
//  Every stage is lightweight.
//

import Foundation
import SwiftData

nonisolated enum CustodianSchemaV4: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(4, 0, 0) }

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
        ]
    }
}

nonisolated enum CustodianMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [CustodianSchemaV1.self, CustodianSchemaV2.self, CustodianSchemaV3.self, CustodianSchemaV4.self]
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
        ]
    }
}

/// Convenience alias for the current schema version.
typealias CurrentSchema = CustodianSchemaV4
