//
//  AssistantImportToolTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  plan_import, import_requests and bulk_attach through AssistantHub: the
//  dry run writes nothing, imports go through ImportEngine as one batch,
//  Undo reverts the batch, and an assistant can't take an import back
//  itself. All records are invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Assistants: imports")
@MainActor
struct AssistantImportToolTests {
    /// One row Custodian already has (same confirmation number at the same
    /// agency, nothing new to add) and two new ones.
    static let table = """
    Title,Agency,Date Sent,Confirmation #
    Council meeting minutes,Borough of Sampleton,10/1/2026,SAMP-1001
    Planning board escrow ledgers,Borough of Sampleton,11/2/2026,
    Jail commissary contract,Example County Sheriff's Office,11/9/2026,
    """

    private func requestCount(_ fixture: AssistantFixture) -> Int {
        (try? fixture.context.fetchCount(FetchDescriptor<RecordsRequest>())) ?? 0
    }

    private func file(_ name: String, _ text: String) -> JSONValue {
        ["file_name": .string(name), "content_base64": .string(Data(text.utf8).base64EncodedString())]
    }

    @Test("plan_import reports every row's action and writes nothing")
    func planTable() async {
        let fixture = AssistantFixture()
        let before = requestCount(fixture)
        let plan = await fixture.call("plan_import", ["table": .string(Self.table)])
        #expect(!plan.isError)
        #expect(plan["counts"]?["add"]?.numberValue == 2)
        #expect(plan["counts"]?["skip"]?.numberValue == 1)
        #expect(plan["rows"]?[0]?["action"]?.stringValue == "skip")
        #expect(requestCount(fixture) == before)
    }

    @Test("import_requests imports as one batch that Undo reverts")
    func importAndUndo() async throws {
        let fixture = AssistantFixture()
        let before = requestCount(fixture)
        let result = await fixture.call("import_requests", ["table": .string(Self.table), "workspace": .string(fixture.workspace.name)])
        #expect(!result.isError)
        #expect(requestCount(fixture) == before + 2)
        let imported = try fixture.context.fetch(FetchDescriptor<RecordsRequest>()).filter { $0.title == "Planning board escrow ledgers" }
        #expect(imported.first?.workspace?.persistentModelID == fixture.workspace.persistentModelID)

        let id = try #require(result["activity_id"]?.stringValue.flatMap(UUID.init(uuidString:)))
        let entry = try #require(fixture.hub.log.entry(id: id))
        #expect(entry.importBatchID?.uuidString == result["import_id"]?.stringValue)
        #expect(fixture.hub.undoBlocker(for: entry) == nil)

        // The assistant can't take it back; the user can.
        let viaTool = await fixture.call("undo_change", ["activity_id": .string(id.uuidString)])
        #expect(viaTool.errorCode == "cannot_undo")
        try await fixture.hub.undo(id)
        #expect(requestCount(fixture) == before)
        let undone = try #require(fixture.hub.log.entry(id: id))
        #expect(fixture.hub.undoBlocker(for: undone) != nil)
    }

    @Test("A table with nothing new is refused before anything is asked")
    func nothingToImport() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("import_requests", ["table": "Title,Agency,Confirmation #\nCouncil meeting minutes,Borough of Sampleton,SAMP-1001"])
        #expect(result.errorCode == "invalid_arguments")
    }

    @Test("bulk_attach files a document by the number in its name, and Undo removes it")
    func bulkAttach() async throws {
        let fixture = AssistantFixture()
        let files: JSONValue = [
            file("SAMP-1001 response.txt", "Enclosed are the minutes you asked for."),
            file("flyer.txt", "Bake sale on Saturday."),
        ]
        let plan = await fixture.call("plan_import", ["files": files])
        #expect(plan["counts"]?["filed"]?.numberValue == 1)
        #expect(plan["counts"]?["inbox"]?.numberValue == 1)
        #expect(fixture.overdue.attachmentList.isEmpty)

        let result = await fixture.call("bulk_attach", ["files": files])
        #expect(!result.isError)
        #expect(fixture.overdue.attachmentList.map(\.fileName) == ["SAMP-1001 response.txt"])

        let id = try #require(result["activity_id"]?.stringValue.flatMap(UUID.init(uuidString:)))
        try await fixture.hub.undo(id)
        #expect(fixture.overdue.attachmentList.isEmpty)
        let left = try fixture.context.fetch(FetchDescriptor<Custodian.Attachment>())
        #expect(left.isEmpty)
    }

    @Test("Imports need every workspace, since they match against the whole library")
    func scoped() async {
        let fixture = AssistantFixture()
        fixture.environment.settings.assistantLimitsWorkspaces = true
        fixture.environment.settings.assistantWorkspaceIDs = [fixture.workspace.assistantID]
        let result = await fixture.call("plan_import", ["table": .string(Self.table)])
        #expect(result.isError)
        let attach = await fixture.call("bulk_attach", ["files": [file("a.txt", "Hello")]])
        #expect(attach.isError)
    }

    @Test("Bad files are refused with a reason")
    func badFiles() async {
        let fixture = AssistantFixture()
        #expect(await fixture.call("bulk_attach", ["files": []]).errorCode == "invalid_arguments")
        let noName = await fixture.call("bulk_attach", ["files": [["content_base64": "aGVsbG8="]]])
        #expect(noName.errorCode == "invalid_arguments")
        let badTable = await fixture.call("plan_import", ["content_base64": "aGVsbG8=", "file_name": "notes.pdf"])
        #expect(badTable.errorCode == "invalid_arguments")
    }
}
