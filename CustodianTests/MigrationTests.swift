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
        #expect(request.topic == "")
        #expect(request.lastReplyAt == nil)
        #expect(request.followUpOverrideAt == nil)
        // The seven register fields V9 retired were empty, so nothing was
        // written about them.
        #expect(request.noteList.isEmpty)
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

    @Test("A populated V7 store migrates lightweight to V8 with every timeline entry intact and unsealed, and seals cleanly")
    func migratesV7StoreToV8() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_760_000_000)
        let received = Date(timeIntervalSince1970: 1_760_090_000)
        let due = Date(timeIntervalSince1970: 1_760_600_000)
        let written = Date(timeIntervalSince1970: 1_760_000_500)
        let uid = UUID()

        do {
            let schemaV7 = Schema(versionedSchema: CustodianSchemaV7.self)
            let configuration = ModelConfiguration(schema: schemaV7, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV7, configurations: [configuration])
            let context = container.mainContext

            let agency = CustodianSchemaV7.Agency()
            agency.name = "Township of Example"
            context.insert(agency)

            let request = CustodianSchemaV7.RecordsRequest()
            request.uid = uid
            request.title = "Road resurfacing contracts, 2025"
            request.statusKey = "acknowledged"
            request.submittedAt = submitted
            request.agencyReceivedAt = received
            request.statutoryDueAt = due
            request.registerID = "R-007"
            request.agency = agency
            context.insert(request)

            for (index, title) in ["Created", "Submitted", "Acknowledged"].enumerated() {
                let event = CustodianSchemaV7.TimelineEvent()
                event.kindRaw = ["created", "submitted", "acknowledged"][index]
                event.title = title
                event.detail = "Detail \(index)"
                event.occurredAt = submitted.addingTimeInterval(Double(index) * 60)
                event.createdAt = written.addingTimeInterval(Double(index))
                event.request = request
                context.insert(event)
            }

            let pause = CustodianSchemaV7.ClockPause()
            pause.startedOn = received
            pause.reason = "Waiting on a certification"
            pause.businessDaysAdded = 2
            pause.request = request
            context.insert(pause)

            let attachment = CustodianSchemaV7.Attachment()
            attachment.fileName = "Response.pdf"
            attachment.sha256 = String(repeating: "a", count: 64)
            attachment.request = request
            context.insert(attachment)

            let note = CustodianSchemaV7.Note()
            note.text = "Called the clerk."
            note.request = request
            context.insert(note)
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

        // Everything written under V7 survives…
        let request = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
        #expect(request.uid == uid)
        #expect(request.title == "Road resurfacing contracts, 2025")
        #expect(request.statusKey == "acknowledged")
        #expect(request.submittedAt == submitted)
        #expect(request.agencyReceivedAt == received)
        #expect(request.statutoryDueAt == due)
        #expect(request.registerID == "R-007")
        #expect(request.agency?.name == "Township of Example")
        #expect(request.clockPauseList.first?.reason == "Waiting on a certification")
        #expect(request.clockPauseList.first?.businessDaysAdded == 2)
        #expect(request.attachmentList.first?.sha256 == String(repeating: "a", count: 64))
        #expect(request.noteList.first?.text == "Called the clerk.")
        let events = request.eventList.sorted { $0.createdAt < $1.createdAt }
        #expect(events.map(\.title) == ["Created", "Submitted", "Acknowledged"])
        #expect(events.map(\.kindRaw) == ["created", "submitted", "acknowledged"])
        #expect(events.map(\.detail) == ["Detail 0", "Detail 1", "Detail 2"])
        #expect(events.map(\.occurredAt) == [0, 60, 120].map { submitted.addingTimeInterval($0) })
        #expect(events.map(\.createdAt) == [0, 1, 2].map { written.addingTimeInterval($0) })

        // …and the V8 additions arrive empty: nothing is sealed yet.
        #expect(events.allSatisfy { $0.seal.isEmpty && $0.sealOrder == 0 && $0.previousSeal.isEmpty && $0.sealedAt == nil })
        #expect(events.allSatisfy { $0.supersededSealOrders.isEmpty })
        #expect(request.timelineSealCount == 0)
        #expect(request.timelineHeadSeal.isEmpty)

        // The first save seals the old history in the order it was written,
        // changing none of it, and says it was sealed after the fact.
        context.saveWithoutUndo()
        #expect(events.map(\.sealOrder) == [1, 2, 3])
        #expect(events.map(\.title) == ["Created", "Submitted", "Acknowledged"])
        #expect(events.map(\.occurredAt) == [0, 60, 120].map { submitted.addingTimeInterval($0) })
        let report = TimelineSealer.report(for: request)
        #expect(report.isIntact)
        #expect(report.sealedCount == 3)
        #expect(report.sealedLater == 3)
        #expect(report.removed.isEmpty)
    }

    // MARK: V8 → V9

    @Test("A populated V8 store migrates to V9: every row survives, the retired register fields become a note and links, and the seals still check")
    func migratesV8StoreToV9() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_760_000_000)
        let due = Date(timeIntervalSince1970: 1_760_600_000)
        let synced = Date(timeIntervalSince1970: 1_761_000_000)
        let created = Date(timeIntervalSince1970: 1_759_000_000)
        let updated = Date(timeIntervalSince1970: 1_761_500_000)
        let originalUID = UUID()
        let followUpUID = UUID()
        let plainUID = UUID()

        do {
            let schemaV8 = Schema(versionedSchema: CustodianSchemaV8.self)
            let configuration = ModelConfiguration(schema: schemaV8, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV8, configurations: [configuration])
            let context = container.mainContext

            let workspace = CustodianSchemaV8.Workspace()
            workspace.name = "Harbor Dredging"
            context.insert(workspace)

            let agency = CustodianSchemaV8.Agency()
            agency.name = "Township of Example"
            context.insert(agency)

            let tag = CustodianSchemaV8.Tag()
            tag.name = "dredging"
            context.insert(tag)

            let form = CustodianSchemaV8.FormTemplate()
            form.name = "Township OPRA form"
            form.fileName = "opra-form.pdf"
            form.relativePath = "FORM/opra-form.pdf"
            form.municipality = "Example"
            form.agency = agency
            context.insert(form)

            let contact = CustodianSchemaV8.Contact()
            contact.name = "Jane Clerk"
            contact.agency = agency
            context.insert(contact)

            // The original request: register fields that V9 keeps.
            let original = CustodianSchemaV8.RecordsRequest()
            original.uid = originalUID
            original.title = "Dredging permits, 2019–2024"
            original.statusKey = "denied"
            original.submittedAt = submitted
            original.registerID = "R-099"
            original.topic = "Harbor Dredging"
            original.identifiers = "Lot 14; Permit 2019-221"
            original.recipient = "clerk@township.example"
            original.channelDetail = "email+portal"
            original.createdAt = created
            original.updatedAt = updated
            original.workspace = workspace
            original.agency = agency
            original.tags = [tag]
            context.insert(original)

            // Its follow-up: every field V9 drops is filled in.
            let followUp = CustodianSchemaV8.RecordsRequest()
            followUp.uid = followUpUID
            followUp.title = "Dredging permits, narrowed to 2023"
            followUp.statusKey = "acknowledged"
            followUp.submittedAt = submitted.addingTimeInterval(86_400 * 30)
            followUp.statutoryDueAt = due
            followUp.registerID = "R-104"
            followUp.requestTypeRaw = "statutory"
            followUp.requestKindRaw = "follow-up"
            followUp.registerStatusNote = "Clerk promised a rolling release by the 15th"
            followUp.fileReferences = "requests/R-104/request.pdf\nmail/2026-11-02-clerk.eml"
            followUp.relatedRegisterIDs = "R-099\nR-555"
            followUp.registerSyncedStatusKey = "acknowledged"
            followUp.registerSyncedAt = synced
            followUp.createdAt = created
            followUp.updatedAt = updated
            followUp.workspace = workspace
            followUp.agency = agency
            context.insert(followUp)

            // A request made in the app: nothing in the register fields.
            let plain = CustodianSchemaV8.RecordsRequest()
            plain.uid = plainUID
            plain.title = "Council minutes"
            context.insert(plain)

            for (index, title) in ["Created", "Submitted", "Acknowledged"].enumerated() {
                let event = CustodianSchemaV8.TimelineEvent()
                event.kindRaw = ["created", "submitted", "acknowledged"][index]
                event.title = title
                event.detail = "Detail \(index)"
                event.occurredAt = submitted.addingTimeInterval(Double(index) * 60)
                event.createdAt = created.addingTimeInterval(Double(index))
                event.request = followUp
                context.insert(event)
            }

            let existingNote = CustodianSchemaV8.Note()
            existingNote.text = "Called the clerk."
            existingNote.request = followUp
            context.insert(existingNote)

            let fee = CustodianSchemaV8.FeeRecord()
            fee.amount = 12.5
            fee.request = followUp
            context.insert(fee)

            let attachment = CustodianSchemaV8.Attachment()
            attachment.fileName = "Response.pdf"
            attachment.sha256 = String(repeating: "a", count: 64)
            attachment.request = followUp
            context.insert(attachment)

            let email = CustodianSchemaV8.EmailMessage()
            email.subject = "RE: OPRA request"
            email.request = followUp
            context.insert(email)

            let appeal = CustodianSchemaV8.Appeal()
            appeal.docketNumber = "GRC 2026-001"
            appeal.request = original
            context.insert(appeal)

            let claim = CustodianSchemaV8.ExemptionClaim()
            claim.code = "opra-acd"
            claim.request = original
            context.insert(claim)

            let pause = CustodianSchemaV8.ClockPause()
            pause.reason = "Waiting on a certification"
            pause.request = followUp
            context.insert(pause)
            try context.save()
        }

        // Seal the timeline the way the shipped V8 app did, so the store
        // holds real seals for V9 to keep.
        do {
            let schemaV8 = Schema(versionedSchema: CustodianSchemaV8.self)
            let configuration = ModelConfiguration(schema: schemaV8, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV8, configurations: [configuration])
            let context = container.mainContext
            let stored = try context.fetch(FetchDescriptor<CustodianSchemaV8.RecordsRequest>())
            let request = try #require(stored.first { $0.uid == followUpUID })
            let events = (request.events ?? []).sorted { $0.createdAt < $1.createdAt }
            for event in events {
                event.sealOrder = request.timelineSealCount + 1
                event.previousSeal = request.timelineHeadSeal
                event.sealedAt = created
                event.seal = TimelineSeal.seal(requestID: request.uid, entry: TimelineSealEntry(
                    order: event.sealOrder, seal: "", previousSeal: event.previousSeal, supersededOrders: [],
                    kindRaw: event.kindRaw, title: event.title, detail: event.detail,
                    occurredAt: event.occurredAt, createdAt: event.createdAt, sealedAt: event.sealedAt
                ))
                request.timelineSealCount = event.sealOrder
                request.timelineHeadSeal = event.seal
            }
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

        // Every row is still there.
        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 3)
        let original = try #require(requests.first { $0.uid == originalUID })
        let followUp = try #require(requests.first { $0.uid == followUpUID })
        let plain = try #require(requests.first { $0.uid == plainUID })
        #expect(try context.fetch(FetchDescriptor<Workspace>()).map(\.name) == ["Harbor Dredging"])
        #expect(try context.fetch(FetchDescriptor<Agency>()).map(\.name) == ["Township of Example"])
        #expect(try context.fetch(FetchDescriptor<Contact>()).map(\.name) == ["Jane Clerk"])
        let forms = try context.fetch(FetchDescriptor<FormTemplate>())
        #expect(forms.map(\.name) == ["Township OPRA form"])
        #expect(forms.first?.relativePath == "FORM/opra-form.pdf")
        #expect(forms.first?.agency?.name == "Township of Example")

        // The register fields V9 keeps are untouched.
        #expect(original.title == "Dredging permits, 2019–2024")
        #expect(original.statusKey == "denied")
        #expect(original.submittedAt == submitted)
        #expect(original.registerID == "R-099")
        #expect(original.topic == "Harbor Dredging")
        #expect(original.identifiers == "Lot 14; Permit 2019-221")
        #expect(original.recipient == "clerk@township.example")
        #expect(original.channelDetail == "email+portal")
        #expect(original.createdAt == created)
        #expect(original.updatedAt == updated)
        #expect(original.workspace?.name == "Harbor Dredging")
        #expect(original.tagList.map(\.name) == ["dredging"])
        #expect(original.appealList.first?.docketNumber == "GRC 2026-001")
        #expect(original.exemptionList.map(\.code) == ["opra-acd"])

        #expect(followUp.statutoryDueAt == due)
        #expect(followUp.registerID == "R-104")
        #expect(followUp.updatedAt == updated)
        #expect(followUp.feeList.map(\.amount) == [12.5])
        #expect(followUp.attachmentList.first?.sha256 == String(repeating: "a", count: 64))
        #expect(followUp.emailList.first?.subject == "RE: OPRA request")
        #expect(followUp.clockPauseList.first?.reason == "Waiting on a certification")

        // Everything the seven dropped fields held is in one note on the
        // request, beside the note that was already there.
        #expect(followUp.noteList.count == 2)
        #expect(followUp.noteList.contains { $0.text == "Called the clerk." })
        let kept = try #require(followUp.noteList.first { $0.text.hasPrefix(RegisterFieldRetirement.noteHeading) })
        for value in [
            "Type: statutory", "Kind: follow-up",
            "Status note: Clerk promised a rolling release by the 15th",
            "Related reference numbers: R-099, R-555",
            "requests/R-104/request.pdf", "mail/2026-11-02-clerk.eml",
            "status then: acknowledged",
        ] {
            #expect(kept.text.contains(value), "the note is missing “\(value)”")
        }
        #expect(kept.createdAt == synced)
        // Requests with nothing in those fields get no note.
        #expect(original.noteList.isEmpty)
        #expect(plain.noteList.isEmpty)

        // The related number that names a request became a link of the
        // register row's kind; the one that names nothing stays in the note.
        let links = try context.fetch(FetchDescriptor<RequestLink>())
        #expect(links.count == 1)
        #expect(links.first?.kind == .followUp)
        #expect(links.first?.source === followUp)
        #expect(links.first?.target === original)
        #expect(followUp.linkedRequests.map(\.label) == ["Follow-up of"])
        #expect(original.linkedRequests.map(\.label) == ["Followed up by"])
        #expect(plain.linkedRequests.isEmpty)

        // The other V9 additions arrive empty.
        #expect(requests.allSatisfy { $0.releaseList.isEmpty })
        #expect(try context.fetch(FetchDescriptor<ReleaseEntry>()).isEmpty)

        // The timeline came through with its seals, and they still check.
        let events = followUp.eventList.sorted { $0.createdAt < $1.createdAt }
        #expect(events.map(\.title) == ["Created", "Submitted", "Acknowledged"])
        #expect(events.map(\.sealOrder) == [1, 2, 3])
        let report = TimelineSealer.report(for: followUp)
        #expect(report.isIntact)
        #expect(report.sealedCount == 3)
        #expect(report.removed.isEmpty)
        #expect(followUp.timelineSealCount == 3)
    }

    @Test("Opening a migrated V9 store again changes nothing: no second note, no second link")
    func reopeningAfterV9MigrationIsStable() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")

        do {
            let schemaV8 = Schema(versionedSchema: CustodianSchemaV8.self)
            let configuration = ModelConfiguration(schema: schemaV8, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV8, configurations: [configuration])
            let context = container.mainContext
            let first = CustodianSchemaV8.RecordsRequest()
            first.registerID = "R-001"
            context.insert(first)
            let second = CustodianSchemaV8.RecordsRequest()
            second.registerID = "R-002"
            second.requestKindRaw = "resubmission"
            second.relatedRegisterIDs = "r-001"
            context.insert(second)
            try context.save()
        }

        for _ in 0..<2 {
            let schema = Schema(versionedSchema: CurrentSchema.self)
            let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(
                for: schema,
                migrationPlan: CustodianMigrationPlan.self,
                configurations: [configuration]
            )
            let context = container.mainContext
            #expect(try context.fetch(FetchDescriptor<Note>()).count == 1)
            let links = try context.fetch(FetchDescriptor<RequestLink>())
            #expect(links.count == 1)
            #expect(links.first?.kind == .resubmission)
            #expect(links.first?.target?.registerID == "R-001")
        }
    }

    @Test("A populated V9 store migrates lightweight to V10: every row survives, nothing is in a batch, and a batch can then be made")
    func migratesV9StoreToV10() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_760_000_000)
        let due = Date(timeIntervalSince1970: 1_760_600_000)
        let created = Date(timeIntervalSince1970: 1_759_000_000)
        let updated = Date(timeIntervalSince1970: 1_761_500_000)
        let archivedOn = Date(timeIntervalSince1970: 1_762_000_000)
        let originalUID = UUID()
        let followUpUID = UUID()
        let importID = UUID()

        do {
            let schemaV9 = Schema(versionedSchema: CustodianSchemaV9.self)
            let configuration = ModelConfiguration(schema: schemaV9, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV9, configurations: [configuration])
            let context = container.mainContext

            let workspace = CustodianSchemaV9.Workspace()
            workspace.name = "Harbor Dredging"
            context.insert(workspace)

            let agency = CustodianSchemaV9.Agency()
            agency.name = "Township of Example"
            context.insert(agency)

            let contact = CustodianSchemaV9.Contact()
            contact.name = "Jane Clerk"
            contact.agency = agency
            context.insert(contact)

            let tag = CustodianSchemaV9.Tag()
            tag.name = "dredging"
            context.insert(tag)

            let form = CustodianSchemaV9.FormTemplate()
            form.name = "Township OPRA form"
            form.agency = agency
            context.insert(form)

            let template = CustodianSchemaV9.RequestTemplate()
            template.name = "My own letter"
            context.insert(template)

            let status = CustodianSchemaV9.StatusDefinition()
            status.key = "with-counsel"
            status.name = "With Counsel"
            context.insert(status)

            let importBatch = CustodianSchemaV9.ImportBatch()
            importBatch.uid = importID
            importBatch.sourceSummary = "register.csv"
            context.insert(importBatch)

            let original = CustodianSchemaV9.RecordsRequest()
            original.uid = originalUID
            original.title = "Dredging permits, 2019–2024"
            original.requestText = "All dredging permits."
            original.statusKey = "denied"
            original.submittedAt = submitted
            original.statutoryDueAt = due
            original.registerID = "R-099"
            original.confirmationNumber = "TWP-1"
            original.createdAt = created
            original.updatedAt = updated
            original.archivedAt = archivedOn
            original.importBatchID = importID
            original.workspace = workspace
            original.agency = agency
            original.tags = [tag]
            context.insert(original)

            let followUp = CustodianSchemaV9.RecordsRequest()
            followUp.uid = followUpUID
            followUp.title = "Dredging permits, narrowed to 2023"
            followUp.registerID = "R-104"
            followUp.workspace = workspace
            followUp.agency = agency
            context.insert(followUp)

            let link = CustodianSchemaV9.RequestLink()
            link.kindRaw = "narrowed"
            link.note = "Clerk asked for less"
            link.source = followUp
            link.target = original
            context.insert(link)

            let release = CustodianSchemaV9.ReleaseEntry()
            release.pagesReleasedInFull = 200
            release.pagesReleasedInPart = 100
            release.pagesWithheld = 12
            release.request = original
            context.insert(release)

            let event = CustodianSchemaV9.TimelineEvent()
            event.kindRaw = "submitted"
            event.title = "Submitted"
            event.occurredAt = submitted
            event.request = original
            context.insert(event)

            let note = CustodianSchemaV9.Note()
            note.text = "Called the clerk."
            note.request = original
            context.insert(note)

            let fee = CustodianSchemaV9.FeeRecord()
            fee.amount = 12.5
            fee.request = original
            context.insert(fee)

            let attachment = CustodianSchemaV9.Attachment()
            attachment.fileName = "Response.pdf"
            attachment.sha256 = String(repeating: "a", count: 64)
            attachment.request = original
            context.insert(attachment)

            let email = CustodianSchemaV9.EmailMessage()
            email.subject = "RE: OPRA request"
            email.request = original
            context.insert(email)

            let appeal = CustodianSchemaV9.Appeal()
            appeal.docketNumber = "GRC 2026-001"
            appeal.request = original
            context.insert(appeal)

            let claim = CustodianSchemaV9.ExemptionClaim()
            claim.code = "opra-acd"
            claim.request = original
            context.insert(claim)

            let pause = CustodianSchemaV9.ClockPause()
            pause.reason = "Waiting on a certification"
            pause.request = original
            context.insert(pause)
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

        // Every row is still there, with what it held.
        let requests = try context.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 2)
        let original = try #require(requests.first { $0.uid == originalUID })
        let followUp = try #require(requests.first { $0.uid == followUpUID })
        #expect(original.title == "Dredging permits, 2019–2024")
        #expect(original.requestText == "All dredging permits.")
        #expect(original.statusKey == "denied")
        #expect(original.submittedAt == submitted)
        #expect(original.statutoryDueAt == due)
        #expect(original.registerID == "R-099")
        #expect(original.confirmationNumber == "TWP-1")
        #expect(original.createdAt == created)
        #expect(original.updatedAt == updated)
        #expect(original.archivedAt == archivedOn)
        #expect(original.importBatchID == importID)
        #expect(original.workspace?.name == "Harbor Dredging")
        #expect(original.agency?.name == "Township of Example")
        #expect(original.tagList.map(\.name) == ["dredging"])
        #expect(original.eventList.map(\.title) == ["Submitted"])
        #expect(original.noteList.map(\.text) == ["Called the clerk."])
        #expect(original.feeList.map(\.amount) == [12.5])
        #expect(original.attachmentList.first?.sha256 == String(repeating: "a", count: 64))
        #expect(original.emailList.first?.subject == "RE: OPRA request")
        #expect(original.appealList.first?.docketNumber == "GRC 2026-001")
        #expect(original.exemptionList.map(\.code) == ["opra-acd"])
        #expect(original.clockPauseList.first?.reason == "Waiting on a certification")
        #expect(original.releaseTotals == ReleaseTotals(releasedInFull: 200, releasedInPart: 100, withheld: 12))
        #expect(followUp.registerID == "R-104")
        #expect(followUp.linkedRequests.map(\.label) == ["Narrowed version of"])
        #expect(followUp.linkedRequests.first?.other === original)
        #expect(followUp.linkedRequests.first?.link.note == "Clerk asked for less")

        #expect(try context.fetch(FetchDescriptor<Workspace>()).map(\.name) == ["Harbor Dredging"])
        #expect(try context.fetch(FetchDescriptor<Agency>()).map(\.name) == ["Township of Example"])
        #expect(try context.fetch(FetchDescriptor<Contact>()).map(\.name) == ["Jane Clerk"])
        #expect(try context.fetch(FetchDescriptor<Custodian.Tag>()).map(\.name) == ["dredging"])
        #expect(try context.fetch(FetchDescriptor<FormTemplate>()).first?.agency?.name == "Township of Example")
        #expect(try context.fetch(FetchDescriptor<RequestTemplate>()).map(\.name) == ["My own letter"])
        #expect(try context.fetch(FetchDescriptor<StatusDefinition>()).map(\.key) == ["with-counsel"])
        #expect(try context.fetch(FetchDescriptor<ImportBatch>()).map(\.sourceSummary) == ["register.csv"])
        #expect(try context.fetch(FetchDescriptor<RequestLink>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<ReleaseEntry>()).count == 1)

        // The V10 addition arrives empty.
        #expect(requests.allSatisfy { $0.batch == nil })
        #expect(try context.fetch(FetchDescriptor<RequestBatch>()).isEmpty)

        // And the migrated store takes a batch, which survives a reopen.
        let batch = RequestBatch(name: "Dredging, every town", requestText: "All dredging permits.")
        context.insert(batch)
        original.batch = batch
        followUp.batch = batch
        try context.save()
        let batchUID = batch.uid

        let reopened = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)]
        )
        let stored = try #require(reopened.mainContext.batch(withUID: batchUID))
        #expect(stored.name == "Dredging, every town")
        #expect(Set(stored.requestList.map(\.uid)) == [originalUID, followUpUID])
    }


    // MARK: V10 → V11

    @Test("A populated V10 store migrates lightweight to V11: every row survives, no date moves, and agencies arrive with no closed days")
    func migratesV10StoreToV11() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "CustodianMigration-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_760_000_000)
        let due = Date(timeIntervalSince1970: 1_760_600_000)
        let stated = Date(timeIntervalSince1970: 1_760_900_000)
        let override = Date(timeIntervalSince1970: 1_761_200_000)
        let lastReply = Date(timeIntervalSince1970: 1_760_300_000)
        let requestUID = UUID()
        let batchUID = UUID()

        do {
            let schemaV10 = Schema(versionedSchema: CustodianSchemaV10.self)
            let configuration = ModelConfiguration(schema: schemaV10, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schemaV10, configurations: [configuration])
            let context = container.mainContext

            let workspace = CustodianSchemaV10.Workspace()
            workspace.name = "Harbor Dredging"
            context.insert(workspace)

            let agency = CustodianSchemaV10.Agency()
            agency.name = "Township of Example"
            agency.email = "clerk@example-township.example"
            agency.notes = "Closed the day after Thanksgiving."
            agency.defaultLawID = "us-nj-opra"
            context.insert(agency)

            let batch = CustodianSchemaV10.RequestBatch()
            batch.uid = batchUID
            batch.name = "Dredging permits, three towns"
            context.insert(batch)

            let request = CustodianSchemaV10.RecordsRequest()
            request.uid = requestUID
            request.title = "Dredging permits, 2019–2024"
            request.lawID = "us-nj-opra"
            request.statusKey = "acknowledged"
            request.submittedAt = submitted
            request.statutoryDueAt = due
            request.agencyStatedDueAt = stated
            request.overrideDueAt = override
            request.lastReplyAt = lastReply
            request.confirmationNumber = "TWP-1"
            request.registerID = "R-099"
            request.workspace = workspace
            request.agency = agency
            request.batch = batch
            context.insert(request)

            let other = CustodianSchemaV10.RecordsRequest()
            other.title = "Parish registers"
            other.lawID = "other"
            other.statusKey = "submitted"
            other.submittedAt = submitted
            context.insert(other)

            let event = CustodianSchemaV10.TimelineEvent()
            event.title = "Submitted"
            event.request = request
            context.insert(event)

            let email = CustodianSchemaV10.EmailMessage()
            email.subject = "RE: OPRA request"
            email.request = request
            context.insert(email)

            let attachment = CustodianSchemaV10.Attachment()
            attachment.fileName = "Receipt.pdf"
            attachment.request = request
            context.insert(attachment)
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
        #expect(requests.count == 2)
        let request = try #require(requests.first { $0.uid == requestUID })
        #expect(request.title == "Dredging permits, 2019–2024")
        #expect(request.lawID == "us-nj-opra")
        #expect(request.statusKey == "acknowledged")
        // Not one stored date moved: the migration recounts nothing.
        #expect(request.submittedAt == submitted)
        #expect(request.statutoryDueAt == due)
        #expect(request.agencyStatedDueAt == stated)
        #expect(request.overrideDueAt == override)
        #expect(request.lastReplyAt == lastReply)
        #expect(request.confirmationNumber == "TWP-1")
        #expect(request.registerID == "R-099")
        #expect(request.workspace?.name == "Harbor Dredging")
        #expect(request.batch?.uid == batchUID)
        #expect(request.eventList.map(\.title) == ["Submitted"])
        #expect(request.emailList.map(\.subject) == ["RE: OPRA request"])
        #expect(request.attachmentList.map(\.fileName) == ["Receipt.pdf"])
        let other = try #require(requests.first { $0.uid != requestUID })
        #expect(other.lawID == "other")
        #expect(other.statutoryDueAt == nil)

        // The agency is as it was, with no closed days yet.
        let agencies = try context.fetch(FetchDescriptor<Agency>())
        #expect(agencies.count == 1)
        let agency = try #require(agencies.first)
        #expect(agency.name == "Township of Example")
        #expect(agency.email == "clerk@example-township.example")
        #expect(agency.notes == "Closed the day after Thanksgiving.")
        #expect(agency.closedDays == "")
        #expect(request.agencyClosures.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<RequestBatch>()) == 1)

        // The new field can be written and read back.
        agency.closedDays = "2026-11-27 Day after Thanksgiving"
        try context.save()
        #expect(request.agencyClosures.days.map(\.isoDay) == ["2026-11-27"])
    }
    @Test("The frozen V10 snapshot is the live schema minus exactly Agency.closedDays, and V9 is V10 minus the batch")
    func frozenV10MatchesLiveMinusV11() {
        /// entity → property name → its type, or its destination for a relationship
        func shape(_ schema: Schema) -> [String: [String: String]] {
            var shapes: [String: [String: String]] = [:]
            for entity in schema.entities {
                var properties: [String: String] = [:]
                for attribute in entity.attributes {
                    properties[attribute.name] = "\(String(describing: attribute.valueType)), optional \(attribute.isOptional)"
                }
                for relationship in entity.relationships {
                    properties[relationship.name] = "to \(relationship.destination)"
                }
                shapes[entity.name] = properties
            }
            return shapes
        }
        let frozenV10 = shape(Schema(versionedSchema: CustodianSchemaV10.self))
        var live = shape(Schema(versionedSchema: CurrentSchema.self))

        // V11 added one attribute and nothing else.
        #expect(live["Agency"]?.removeValue(forKey: "closedDays") != nil, "Agency.closedDays should be a live V11 attribute")
        #expect(frozenV10["Agency"]?["closedDays"] == nil, "Agency.closedDays must not be in the frozen V10 snapshot")
        #expect(Set(frozenV10.keys) == Set(live.keys))
        for (name, properties) in live {
            #expect(frozenV10[name] == properties, "\(name) differs between the frozen V10 snapshot and the live models")
        }

        // V10 added the batch and nothing else.
        let frozenV9 = shape(Schema(versionedSchema: CustodianSchemaV9.self))
        var v10 = frozenV10
        #expect(v10.removeValue(forKey: "RequestBatch") != nil, "RequestBatch should be a V10 model")
        #expect(frozenV9["RequestBatch"] == nil, "RequestBatch must not be in the frozen V9 snapshot")
        #expect(v10["RecordsRequest"]?.removeValue(forKey: "batch") != nil, "RecordsRequest.batch should be a V10 relationship")
        #expect(frozenV9["RecordsRequest"]?["batch"] == nil, "RecordsRequest.batch must not be in the frozen V9 snapshot")
        #expect(Set(frozenV9.keys) == Set(v10.keys))
        for (name, properties) in v10 {
            #expect(frozenV9[name] == properties, "\(name) differs between the frozen V9 and V10 snapshots")
        }
    }

    @Test("The frozen V8 snapshot is the V9 snapshot minus the V9 additions, plus the seven fields V9 dropped")
    func frozenV8MatchesLiveMinusV9() {
        /// entity → property name → its type, or its destination for a relationship
        func shape(_ schema: Schema) -> [String: [String: String]] {
            var shapes: [String: [String: String]] = [:]
            for entity in schema.entities {
                var properties: [String: String] = [:]
                for attribute in entity.attributes {
                    properties[attribute.name] = "\(String(describing: attribute.valueType)), optional \(attribute.isOptional)"
                }
                for relationship in entity.relationships {
                    properties[relationship.name] = "to \(relationship.destination)"
                }
                shapes[entity.name] = properties
            }
            return shapes
        }
        var frozen = shape(Schema(versionedSchema: CustodianSchemaV8.self))
        var live = shape(Schema(versionedSchema: CustodianSchemaV9.self))

        for entity in ["RequestLink", "ReleaseEntry"] {
            #expect(live.removeValue(forKey: entity) != nil, "\(entity) should be a V9 model")
            #expect(frozen[entity] == nil, "\(entity) must not be in the frozen V8 snapshot")
        }
        for name in ["linksOut", "linksIn", "releases"] {
            #expect(live["RecordsRequest"]?.removeValue(forKey: name) != nil, "RecordsRequest.\(name) should be a V9 list")
            #expect(frozen["RecordsRequest"]?[name] == nil, "RecordsRequest.\(name) must not be in the frozen V8 snapshot")
        }
        let dropped = [
            "requestTypeRaw", "requestKindRaw", "registerStatusNote", "fileReferences",
            "relatedRegisterIDs", "registerSyncedStatusKey", "registerSyncedAt",
        ]
        for name in dropped {
            #expect(frozen["RecordsRequest"]?.removeValue(forKey: name) != nil, "RecordsRequest.\(name) should be in the frozen V8 snapshot")
            #expect(live["RecordsRequest"]?[name] == nil, "RecordsRequest.\(name) must be gone from V9")
        }
        #expect(Set(frozen.keys) == Set(live.keys))
        for (name, properties) in live {
            #expect(frozen[name] == properties, "\(name) differs between the frozen V8 and V9 snapshots")
        }
    }

    @Test("The frozen V7 snapshot is the V8 snapshot minus exactly the V8 seal fields")
    func frozenV7MatchesLiveMinusV8() {
        /// entity → property name → its type, or its destination for a relationship
        func shape(_ schema: Schema) -> [String: [String: String]] {
            var shapes: [String: [String: String]] = [:]
            for entity in schema.entities {
                var properties: [String: String] = [:]
                for attribute in entity.attributes {
                    properties[attribute.name] = "\(String(describing: attribute.valueType)), optional \(attribute.isOptional)"
                }
                for relationship in entity.relationships {
                    properties[relationship.name] = "to \(relationship.destination)"
                }
                shapes[entity.name] = properties
            }
            return shapes
        }
        let frozen = shape(Schema(versionedSchema: CustodianSchemaV7.self))
        var live = shape(Schema(versionedSchema: CustodianSchemaV8.self))
        let added = [
            "TimelineEvent": ["sealOrder", "seal", "previousSeal", "sealedAt", "supersededSealOrders"],
            "RecordsRequest": ["timelineSealCount", "timelineHeadSeal"],
        ]
        for (entity, names) in added {
            for name in names {
                #expect(live[entity]?.removeValue(forKey: name) != nil, "\(entity).\(name) should be a V8 field")
                #expect(frozen[entity]?[name] == nil, "\(entity).\(name) must not be in the frozen V7 snapshot")
            }
        }
        #expect(Set(frozen.keys) == Set(live.keys))
        for (name, properties) in live {
            #expect(frozen[name] == properties, "\(name) differs between the frozen V7 and V8 snapshots")
        }
    }
}
