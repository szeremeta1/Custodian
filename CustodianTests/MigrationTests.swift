//
//  MigrationTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Proves the schema migrations against real on-disk stores: data written
//  under the frozen snapshots survives reopening through the migration
//  plan, and every newer field lands with its default.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Schema migrations")
@MainActor
struct MigrationTests {
    @Test("A populated V1 store migrates through the full chain with data intact")
    func migratesV1StoreToCurrent() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")

        // 1. Write data under the frozen V1 schema, exactly as the shipped
        //    app would have.
        do {
            let schemaV1 = Schema(versionedSchema: CustodianSchemaV1.self)
            let configuration = ModelConfiguration(schema: schemaV1, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV1, configurations: [configuration])
            let context = container.mainContext

            let agency = CustodianSchemaV1.Agency()
            agency.name = "Borough of Harbor Point"
            agency.fax = "(732) 555-0100"
            context.insert(agency)

            let request = CustodianSchemaV1.RecordsRequest()
            request.title = "CAD reports — March 12 incident"
            request.statusKey = "completed"
            request.agency = agency
            context.insert(request)

            let appeal = CustodianSchemaV1.Appeal()
            appeal.venueName = "Government Records Council"
            appeal.request = request
            context.insert(appeal)

            try context.save()
        }

        // 2. Reopen through the migration plan under the current schema.
        let schemaV2 = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schemaV2, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schemaV2,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext

        // Existing data survives…
        let agencies = try context.fetch(FetchDescriptor<Agency>())
        #expect(agencies.count == 1)
        #expect(agencies.first?.name == "Borough of Harbor Point")
        #expect(agencies.first?.fax == "(732) 555-0100")

        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 1)
        #expect(requests.first?.title == "CAD reports — March 12 incident")
        #expect(requests.first?.statusKey == "completed")
        #expect(requests.first?.agency?.name == "Borough of Harbor Point")
        #expect(requests.first?.appealList.count == 1)

        // …and every V2 addition arrives with its default.
        #expect(agencies.first?.parentOrganization == "")
        #expect(agencies.first?.portalURL == "")
        #expect(agencies.first?.appealOfficeContact == "")
        #expect(agencies.first?.defaultLawID == "")
        #expect(requests.first?.feeCategoryRaw == "")
        #expect(requests.first?.expeditedRequested == false)

        // …as does every V3 addition.
        #expect(requests.first?.extensionTierID == "")
        #expect(requests.first?.extensionNoticeOn == nil)
        #expect(requests.first?.exemptionList.isEmpty == true)
    }

    @Test("A populated V2 store (FOIA fields set) migrates lightweight to V3")
    func migratesV2StoreToV3() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")

        do {
            let schemaV2 = Schema(versionedSchema: CustodianSchemaV2.self)
            let configuration = ModelConfiguration(schema: schemaV2, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV2, configurations: [configuration])
            let context = container.mainContext

            let request = CustodianSchemaV2.RecordsRequest()
            request.title = "Processing notes"
            request.lawID = "us-foia"
            request.feeCategoryRaw = "news-media"
            request.expeditedRequested = true
            context.insert(request)
            try context.save()
        }

        let schemaV3 = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schemaV3, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schemaV3,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext

        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 1)
        #expect(requests.first?.feeCategoryRaw == "news-media")
        #expect(requests.first?.expeditedRequested == true)
        #expect(requests.first?.extensionTierID == "")
        #expect(requests.first?.extensionNoticeOn == nil)
        #expect(requests.first?.exemptionList.isEmpty == true)

        let claims = try context.fetch(FetchDescriptor<ExemptionClaim>())
        #expect(claims.isEmpty)
    }

    @Test("A populated V3 store (exemption claims) migrates lightweight to V4 with register fields defaulted")
    func migratesV3StoreToV4() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")

        do {
            let schemaV3 = Schema(versionedSchema: CustodianSchemaV3.self)
            let configuration = ModelConfiguration(schema: schemaV3, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV3, configurations: [configuration])
            let context = container.mainContext

            let request = CustodianSchemaV3.RecordsRequest()
            request.title = "ALPR Camera Records"
            request.confirmationNumber = "OPR-2026-00457"
            request.extensionTierID = "nj-redaction"
            context.insert(request)
            let claim = CustodianSchemaV3.ExemptionClaim()
            claim.code = "opra-acd"
            claim.request = request
            context.insert(claim)
            try context.save()
        }

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext

        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.confirmationNumber == "OPR-2026-00457")
        #expect(request.extensionTierID == "nj-redaction")
        #expect(request.exemptionList.map(\.code) == ["opra-acd"])
        #expect(request.registerID == "")
        #expect(request.recipient == "")
        #expect(request.fileReferences == "")
        #expect(request.lastReplyAt == nil)
        #expect(request.followUpOverrideAt == nil)
        #expect(request.registerSyncedStatusKey == "")
    }

    @Test("A populated V4 store (register fields set) migrates lightweight to V5 with nothing archived")
    func migratesV4StoreToV5() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_750_000_000)
        let uid = UUID()

        do {
            let schemaV4 = Schema(versionedSchema: CustodianSchemaV4.self)
            let configuration = ModelConfiguration(schema: schemaV4, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV4, configurations: [configuration])
            let context = container.mainContext

            let workspace = CustodianSchemaV4.Workspace()
            workspace.name = "Harbor Dredging"
            context.insert(workspace)

            let request = CustodianSchemaV4.RecordsRequest()
            request.uid = uid
            request.title = "Dredging permits, 2019–2024"
            request.statusKey = "submitted"
            request.submittedAt = submitted
            request.registerID = "R-204"
            request.topic = "Harbor Dredging"
            request.workspace = workspace
            context.insert(request)

            let event = CustodianSchemaV4.TimelineEvent()
            event.request = request
            context.insert(event)

            let fee = CustodianSchemaV4.FeeRecord()
            fee.amount = 12.5
            fee.request = request
            context.insert(fee)
            try context.save()
        }

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext

        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.uid == uid)
        #expect(request.title == "Dredging permits, 2019–2024")
        #expect(request.statusKey == "submitted")
        #expect(request.submittedAt == submitted)
        #expect(request.registerID == "R-204")
        #expect(request.topic == "Harbor Dredging")
        #expect(request.workspace?.name == "Harbor Dredging")
        #expect(request.eventList.count == 1)
        #expect(request.feeList.map(\.amount) == [12.5])
        // The V5 addition: nothing arrives archived.
        #expect(request.archivedAt == nil)
        #expect(request.isArchived == false)
    }

    @Test("A populated V5 store (archived request, files, mail) migrates lightweight to V6 with nothing tied to an import")
    func migratesV5StoreToV6() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_760_000_000)
        let archived = Date(timeIntervalSince1970: 1_770_000_000)
        let uid = UUID()

        do {
            let schemaV5 = Schema(versionedSchema: CustodianSchemaV5.self)
            let configuration = ModelConfiguration(schema: schemaV5, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV5, configurations: [configuration])
            let context = container.mainContext

            let workspace = CustodianSchemaV5.Workspace()
            workspace.name = "Example County Roads"
            context.insert(workspace)

            let agency = CustodianSchemaV5.Agency()
            agency.name = "Township of Example"
            context.insert(agency)

            let tag = CustodianSchemaV5.Tag()
            tag.name = "paving"
            context.insert(tag)

            let request = CustodianSchemaV5.RecordsRequest()
            request.uid = uid
            request.title = "Road resurfacing contracts, 2025"
            request.statusKey = "completed"
            request.submittedAt = submitted
            request.confirmationNumber = "W123456"
            request.archivedAt = archived
            request.workspace = workspace
            request.agency = agency
            request.tags = [tag]
            context.insert(request)

            let attachment = CustodianSchemaV5.Attachment()
            attachment.fileName = "Response.pdf"
            attachment.relativePath = "ABC/Response.pdf"
            attachment.byteCount = 2048
            attachment.ocrText = "Enclosed please find the records."
            attachment.request = request
            context.insert(attachment)

            let email = CustodianSchemaV5.EmailMessage()
            email.subject = "RE: OPRA request W123456"
            email.sender = "clerk@township.example"
            email.storedFileRelativePath = "DEF/message.eml"
            email.request = request
            context.insert(email)

            let event = CustodianSchemaV5.TimelineEvent()
            event.request = request
            context.insert(event)

            let fee = CustodianSchemaV5.FeeRecord()
            fee.amount = 7.25
            fee.request = request
            context.insert(fee)
            try context.save()
        }

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext

        // Everything written under V5 survives…
        let request = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
        #expect(request.uid == uid)
        #expect(request.title == "Road resurfacing contracts, 2025")
        #expect(request.statusKey == "completed")
        #expect(request.submittedAt == submitted)
        #expect(request.confirmationNumber == "W123456")
        #expect(request.archivedAt == archived)
        #expect(request.workspace?.name == "Example County Roads")
        #expect(request.agency?.name == "Township of Example")
        #expect(request.tagList.map(\.name) == ["paving"])

        let attachment = try #require(request.attachmentList.first)
        #expect(attachment.fileName == "Response.pdf")
        #expect(attachment.relativePath == "ABC/Response.pdf")
        #expect(attachment.byteCount == 2048)
        #expect(attachment.ocrText == "Enclosed please find the records.")

        let email = try #require(request.emailList.first)
        #expect(email.subject == "RE: OPRA request W123456")
        #expect(email.storedFileRelativePath == "DEF/message.eml")

        // …and every V6 addition arrives empty, tied to no import.
        #expect(request.importBatchID == nil)
        #expect(request.importedDueDateSource == nil)
        #expect(attachment.sha256 == "")
        #expect(attachment.originalFileName == "")
        #expect(attachment.documentKind == nil)
        #expect(attachment.importBatchID == nil)
        #expect(attachment.originalModifiedAt == nil)
        #expect(attachment.needsReview == false)
        #expect(attachment.matchNote == "")
        #expect(email.messageID == "")
        #expect(email.inReplyTo == "")
        #expect(email.references == "")
        #expect(email.sha256 == "")
        #expect(email.importBatchID == nil)
        #expect(request.agency?.importBatchID == nil)
        #expect(request.workspace?.importBatchID == nil)
        #expect(request.tagList.first?.importBatchID == nil)
        #expect(request.eventList.count == 1 && request.eventList.first?.importBatchID == nil)
        #expect(request.feeList.map(\.amount) == [7.25] && request.feeList.first?.importBatchID == nil)
        #expect(try context.fetch(FetchDescriptor<ImportBatch>()).isEmpty)
    }

    @Test("A populated 1.3 (V6) store migrates lightweight to V7 with no clock pauses and no received dates")
    func migratesV6StoreToV7() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_760_000_000)
        let due = Date(timeIntervalSince1970: 1_760_600_000)
        let reply = Date(timeIntervalSince1970: 1_761_000_000)
        let uid = UUID()
        let batch = UUID()

        do {
            let schemaV6 = Schema(versionedSchema: CustodianSchemaV6.self)
            let configuration = ModelConfiguration(schema: schemaV6, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV6, configurations: [configuration])
            let context = container.mainContext

            let workspace = CustodianSchemaV6.Workspace()
            workspace.name = "Example County Roads"
            context.insert(workspace)

            let agency = CustodianSchemaV6.Agency()
            agency.name = "Township of Example"
            context.insert(agency)

            let request = CustodianSchemaV6.RecordsRequest()
            request.uid = uid
            request.title = "Road resurfacing contracts, 2025"
            request.statusKey = "acknowledged"
            request.submittedAt = submitted
            request.statutoryDueAt = due
            request.lastReplyAt = reply
            request.registerID = "R-007"
            request.importBatchID = batch
            request.workspace = workspace
            request.agency = agency
            context.insert(request)

            let attachment = CustodianSchemaV6.Attachment()
            attachment.fileName = "Response.pdf"
            attachment.relativePath = "ABC/Response.pdf"
            attachment.byteCount = 2048
            attachment.sha256 = String(repeating: "a", count: 64)
            attachment.request = request
            context.insert(attachment)

            let email = CustodianSchemaV6.EmailMessage()
            email.subject = "RE: OPRA request W123456"
            email.messageID = "<abc@township.example>"
            email.request = request
            context.insert(email)

            let appeal = CustodianSchemaV6.Appeal()
            appeal.venueName = "Government Records Council"
            appeal.docketNumber = "GRC 2026-001"
            appeal.request = request
            context.insert(appeal)

            let note = CustodianSchemaV6.Note()
            note.text = "Called the clerk."
            note.request = request
            context.insert(note)

            let importBatch = CustodianSchemaV6.ImportBatch()
            importBatch.uid = batch
            importBatch.requestsAdded = 1
            context.insert(importBatch)
            try context.save()
        }

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let context = container.mainContext

        // Everything written under V6 survives…
        let request = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
        #expect(request.uid == uid)
        #expect(request.statusKey == "acknowledged")
        #expect(request.submittedAt == submitted)
        #expect(request.statutoryDueAt == due)
        #expect(request.effectiveDueDate == due)
        #expect(request.lastReplyAt == reply)
        #expect(request.registerID == "R-007")
        #expect(request.importBatchID == batch)
        #expect(request.workspace?.name == "Example County Roads")
        #expect(request.agency?.name == "Township of Example")
        #expect(request.attachmentList.first?.sha256 == String(repeating: "a", count: 64))
        #expect(request.emailList.first?.messageID == "<abc@township.example>")
        #expect(request.appealList.first?.docketNumber == "GRC 2026-001")
        #expect(request.noteList.first?.text == "Called the clerk.")
        #expect(try context.fetch(FetchDescriptor<ImportBatch>()).first?.requestsAdded == 1)

        // …and the V7 additions arrive empty: the clock runs as before.
        #expect(request.agencyReceivedAt == nil)
        #expect(request.clockPauseList.isEmpty)
        #expect(request.openClockPause == nil)
        #expect(request.clockStartDate == submitted)
        #expect(try context.fetch(FetchDescriptor<ClockPause>()).isEmpty)
    }
}
