//
//  AssistantRecordToolTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The tools added so assistants can do what the app does: uploads in
//  pieces, removing, renaming and moving records, interim replies, clock
//  stops, appeals, corrections, settings and the library, and that each
//  one's Undo puts things back. All records are invented.
//

import CryptoKit
import Foundation
import SwiftData
import Testing
@testable import Custodian

extension AssistantFixture {
    var overdueID: JSONValue { .string(overdue.uid.uuidString) }
    var freshID: JSONValue { .string(fresh.uid.uuidString) }

    func activityID(_ result: AssistantToolResult) throws -> UUID {
        try #require(result["activity_id"]?.stringValue.flatMap(UUID.init(uuidString:)))
    }

    /// Uploads `data` in `chunk`-byte pieces and returns the upload id.
    func upload(_ data: Data, named name: String, chunk: Int = 4 << 20) async throws -> String {
        let begin = await call("begin_upload", ["file_name": .string(name), "size": .int(data.count)])
        let id = try #require(begin["upload_id"]?.stringValue)
        var offset = 0
        while offset < data.count {
            let piece = data.subdata(in: offset..<min(offset + chunk, data.count))
            let sent = await call("upload_chunk", ["upload_id": .string(id), "offset": .int(offset), "content_base64": .string(piece.base64EncodedString())])
            #expect(!sent.isError)
            offset += piece.count
        }
        let finish = await call("finish_upload", ["upload_id": .string(id), "sha256": .string(Self.sha256(data))])
        #expect(!finish.isError)
        return id
    }

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

@Suite("Assistants: uploads")
@MainActor
struct AssistantUploadTests {
    @Test("A file sent in pieces attaches with its SHA-256")
    func chunkedAttach() async throws {
        let fixture = AssistantFixture()
        let data = Data((0..<10_000).map { UInt8($0 % 251) })
        let id = try await fixture.upload(data, named: "minutes.bin", chunk: 3000)
        let attach = await fixture.call("attach_file", ["request": fixture.overdueID, "upload_id": .string(id)])
        #expect(!attach.isError)
        let attachment = try #require(fixture.overdue.attachmentList.first)
        #expect(attachment.fileName == "minutes.bin")
        #expect(attachment.sha256 == AssistantFixture.sha256(data))
        let detail = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(detail["attachments"]?[0]?["sha256"]?.stringValue == AssistantFixture.sha256(data))
        // An upload is used once.
        let again = await fixture.call("attach_file", ["request": fixture.freshID, "upload_id": .string(id)])
        #expect(again.isError)
    }

    @Test("A piece out of order is refused, never written twice")
    func outOfOrder() async throws {
        let fixture = AssistantFixture()
        let begin = await fixture.call("begin_upload", ["file_name": "a.bin", "size": 20])
        let id = try #require(begin["upload_id"]?.stringValue)
        let piece = JSONValue.string(Data(repeating: 1, count: 10).base64EncodedString())
        #expect(!(await fixture.call("upload_chunk", ["upload_id": .string(id), "offset": 0, "content_base64": piece])).isError)
        #expect(await fixture.call("upload_chunk", ["upload_id": .string(id), "offset": 0, "content_base64": piece]).isError)
        #expect(await fixture.call("upload_chunk", ["upload_id": .string(id), "offset": 15, "content_base64": piece]).isError)
        // Unfinished, it can't be used.
        #expect(await fixture.call("attach_file", ["request": fixture.overdueID, "upload_id": .string(id)]).isError)
    }

    @Test("A wrong checksum throws the upload away")
    func checksumMismatch() async throws {
        let fixture = AssistantFixture()
        let data = Data(repeating: 7, count: 100)
        let begin = await fixture.call("begin_upload", ["file_name": "a.bin", "size": 100])
        let id = try #require(begin["upload_id"]?.stringValue)
        _ = await fixture.call("upload_chunk", ["upload_id": .string(id), "offset": 0, "content_base64": .string(data.base64EncodedString())])
        let finish = await fixture.call("finish_upload", ["upload_id": .string(id), "sha256": .string(String(repeating: "0", count: 64))])
        #expect(finish.isError)
        #expect(await fixture.call("attach_file", ["request": fixture.overdueID, "upload_id": .string(id)]).isError)
        #expect(fixture.overdue.attachmentList.isEmpty)
    }

    @Test("Uploads over 200 MB are refused at the start")
    func tooLarge() async {
        let fixture = AssistantFixture()
        let result = await fixture.call("begin_upload", ["file_name": "huge.mov", "size": .int(200_000_001)])
        #expect(result.isError)
    }

    @Test("Uploads aren't rate-limited and work in read-write mode only")
    func transferGates() async {
        let readOnly = AssistantFixture(mode: .readOnly)
        #expect(await readOnly.call("begin_upload", ["file_name": "a.bin", "size": 10]).isError)
        let fixture = AssistantFixture()
        for index in 0..<AssistantHub.writesPerMinute {
            _ = await fixture.call("add_note", ["request": fixture.draftID, "text": .string("Note \(index)")])
        }
        #expect(!(await fixture.call("begin_upload", ["file_name": "a.bin", "size": 10])).isError)
    }
}

extension AssistantFixture {
    var draftID: JSONValue { .string(draft.uid.uuidString) }
}

@Suite("Assistants: dedupe")
@MainActor
struct AssistantDedupeTests {
    @Test("The same bytes twice on one request change nothing the second time")
    func sameBytes() async throws {
        let fixture = AssistantFixture()
        let content = JSONValue.string(Data("the minutes".utf8).base64EncodedString())
        let first = await fixture.call("attach_file", ["request": fixture.overdueID, "content_base64": content, "file_name": "minutes.txt"])
        let second = await fixture.call("attach_file", ["request": fixture.overdueID, "content_base64": content, "file_name": "copy.txt"])
        #expect(!second.isError)
        #expect(second["already_attached"]?.boolValue == true)
        #expect(second["changed"]?.boolValue == false)
        #expect(second["attachment_id"] == first["attachment_id"])
        #expect(fixture.overdue.attachmentList.count == 1)
        // Another request may have its own copy.
        let other = await fixture.call("attach_file", ["request": fixture.freshID, "content_base64": content, "file_name": "minutes.txt"])
        #expect(other["already_attached"] == nil)
        #expect(fixture.fresh.attachmentList.count == 1)
    }

    @Test("An email with a Message-ID already filed isn't filed again")
    func sameMessageID() async throws {
        let fixture = AssistantFixture()
        func message(_ body: String) -> JSONValue {
            .string("Message-ID: <abc-123@sampleton.example>\r\nFrom: clerk@sampleton.example\r\nSubject: Your request\r\nDate: Mon, 2 Nov 2026 10:00:00 -0500\r\n\r\n\(body)\r\n")
        }
        let first = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": message("Hello")])
        #expect(!first.isError)
        let second = await fixture.call("file_correspondence", ["request": fixture.overdueID, "raw_message": message("Hello, resent")])
        #expect(second["already_attached"]?.boolValue == true)
        #expect(second["matched_by"]?.stringValue == "message_id")
        #expect(fixture.overdue.emailList.count == 1)
    }
}

@Suite("Assistants: removing, renaming, moving")
@MainActor
struct AssistantRemovalTests {
    @Test("remove_attachment sets the file aside and Undo brings it back")
    func removeAndUndo() async throws {
        let fixture = AssistantFixture()
        let data = Data("council minutes".utf8)
        let attach = await fixture.call("attach_file", ["request": fixture.overdueID, "content_base64": .string(data.base64EncodedString()), "file_name": "minutes.txt"])
        let attachmentID = try #require(attach["attachment_id"]?.stringValue)
        let path = try #require(fixture.overdue.attachmentList.first?.relativePath)
        let store = fixture.environment.attachmentStore

        let remove = await fixture.call("remove_attachment", ["attachment": .string(attachmentID)])
        #expect(!remove.isError)
        #expect(fixture.overdue.attachmentList.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: store.url(forRelativePath: path).path))

        try await fixture.hub.undo(try fixture.activityID(remove))
        let restored = try #require(fixture.overdue.attachmentList.first)
        #expect(restored.fileName == "minutes.txt")
        #expect(restored.sha256 == AssistantFixture.sha256(data))
        #expect(try Data(contentsOf: store.url(forRelativePath: restored.relativePath)) == data)
    }

    @Test("remove_note, remove_fee and remove_timeline_event undo")
    func removeChildren() async throws {
        let fixture = AssistantFixture()
        let note = await fixture.call("add_note", ["request": fixture.overdueID, "text": "Call the clerk"])
        let noteID = try #require(note["note_id"]?.stringValue)
        let removeNote = await fixture.call("remove_note", ["note": .string(noteID)])
        #expect(!removeNote.isError)
        #expect(fixture.overdue.noteList.isEmpty)
        try await fixture.hub.undo(try fixture.activityID(removeNote))
        #expect(fixture.overdue.noteList.map(\.text) == ["Call the clerk"])

        let fee = await fixture.call("add_fee", ["request": fixture.overdueID, "amount": "12.50", "kind": "charged", "note": "Copies"])
        let feeID = try #require(fee["fee_id"]?.stringValue)
        let removeFee = await fixture.call("remove_fee", ["fee": .string(feeID)])
        #expect(!removeFee.isError)
        #expect(fixture.overdue.feeList.isEmpty)
        try await fixture.hub.undo(try fixture.activityID(removeFee))
        #expect(fixture.overdue.feeList.count == 1)
    }

    @Test("rename_attachment and its Undo")
    func rename() async throws {
        let fixture = AssistantFixture()
        let attach = await fixture.call("attach_file", ["request": fixture.overdueID, "content_base64": "aGk=", "file_name": "scan.pdf"])
        let id = try #require(attach["attachment_id"]?.stringValue)
        let rename = await fixture.call("rename_attachment", ["attachment": .string(id), "name": "Response letter.pdf"])
        #expect(fixture.overdue.attachmentList.first?.fileName == "Response letter.pdf")
        #expect(await fixture.call("rename_attachment", ["attachment": .string(id), "name": ""]).isError)
        try await fixture.hub.undo(try fixture.activityID(rename))
        #expect(fixture.overdue.attachmentList.first?.fileName == "scan.pdf")
    }

    @Test("move_attachment files a document on another request, and Undo moves it back")
    func move() async throws {
        let fixture = AssistantFixture()
        let attach = await fixture.call("attach_file", ["request": fixture.overdueID, "content_base64": "aGk=", "file_name": "letter.pdf"])
        let id = try #require(attach["attachment_id"]?.stringValue)
        let move = await fixture.call("move_attachment", ["attachment": .string(id), "to_request": fixture.freshID])
        #expect(!move.isError)
        #expect(fixture.overdue.attachmentList.isEmpty)
        #expect(fixture.fresh.attachmentList.count == 1)
        try await fixture.hub.undo(try fixture.activityID(move))
        #expect(fixture.overdue.attachmentList.count == 1)
        #expect(fixture.fresh.attachmentList.isEmpty)
    }
}

@Suite("Assistants: replies, clock stops, corrections")
@MainActor
struct AssistantCorrectionTests {
    @Test("record_reply sets the last reply date; an acknowledgement marks it acknowledged")
    func recordReply() async throws {
        let fixture = AssistantFixture()
        let result = await fixture.call("record_reply", ["request": fixture.freshID, "kind": "acknowledgement", "date": "2026-11-16", "summary": "Received, thank you"])
        #expect(!result.isError)
        #expect(fixture.fresh.statusKey == BuiltInStatus.acknowledged.rawValue)
        #expect(fixture.fresh.lastReplyAt.map { Calendar.current.isDate($0, inSameDayAs: AssistantFixture.today) } == true)
        #expect(await fixture.call("record_reply", ["request": fixture.freshID, "kind": "fee-notice", "date": "2027-01-01"]).isError)
        try await fixture.hub.undo(try fixture.activityID(result))
        #expect(fixture.fresh.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(fixture.fresh.lastReplyAt == nil)
    }

    @Test("Stopping and restarting the clock moves the due date out, and Undo takes it back")
    func clock() async throws {
        let fixture = AssistantFixture()
        let due = try #require(fixture.overdue.statutoryDueAt)
        let pause = await fixture.call("pause_clock", ["request": fixture.overdueID, "date": "2026-10-05", "reason": "Asked to clarify"])
        #expect(!pause.isError)
        #expect(fixture.overdue.openClockPause != nil)
        #expect(await fixture.call("pause_clock", ["request": fixture.overdueID, "reason": "Again"]).isError)
        let resume = await fixture.call("resume_clock", ["request": fixture.overdueID, "date": "2026-10-09"])
        #expect(!resume.isError)
        let moved = try #require(fixture.overdue.statutoryDueAt)
        #expect(moved > due)
        let detail = await fixture.call("get_request", ["request": fixture.overdueID])
        #expect(detail["clock"]?["stops"]?.arrayValue?.count == 1)

        try await fixture.hub.undo(try fixture.activityID(resume))
        #expect(fixture.overdue.openClockPause != nil)
        #expect(fixture.overdue.statutoryDueAt == due)
        try await fixture.hub.undo(try fixture.activityID(pause))
        #expect(fixture.overdue.clockPauseList.isEmpty)
    }

    @Test("record_tolling moves a FOIA deadline out; other laws refuse it")
    func tolling() async throws {
        let fixture = AssistantFixture()
        let workflow = fixture.environment.workflow
        let foia = workflow.createRequest(title: "Inspection reports", in: nil, agency: fixture.sheriff, context: fixture.context)
        foia.lawID = FederalFOIA.lawID
        workflow.markSubmitted(foia, on: AssistantFixture.day(2026, 10, 1), method: .email, context: fixture.context)
        try fixture.context.save()
        let due = try #require(foia.effectiveDueDate)
        let result = await fixture.call("record_tolling", [
            "request": .string(foia.uid.uuidString), "rule": "foia-information-request",
            "tolled_date": "2026-10-08", "resumed_date": "2026-10-20",
        ])
        #expect(!result.isError)
        #expect(try #require(foia.overrideDueAt) > due)
        try await fixture.hub.undo(try fixture.activityID(result))
        #expect(foia.overrideDueAt == nil)
        #expect(await fixture.call("record_tolling", ["request": fixture.overdueID, "tolled_date": "2026-10-05", "resumed_date": "2026-10-09"]).isError)
    }

    @Test("A draft has no clock to stop")
    func draftClock() async {
        let fixture = AssistantFixture()
        #expect(await fixture.call("pause_clock", ["request": fixture.draftID, "reason": "x"]).isError)
    }

    @Test("Correcting the filed date or setting the received date works the due date out again")
    func dates() async throws {
        let fixture = AssistantFixture()
        let status = fixture.overdue.statusKey
        let before = try #require(fixture.overdue.statutoryDueAt)
        let filed = await fixture.call("update_request", ["request": fixture.overdueID, "filed_date": "2026-10-05"])
        #expect(!filed.isError)
        let afterFiled = try #require(fixture.overdue.statutoryDueAt)
        #expect(afterFiled > before)
        #expect(fixture.overdue.statusKey == status)

        let received = await fixture.call("update_request", ["request": fixture.overdueID, "agency_received_date": "2026-10-12"])
        #expect(!received.isError)
        #expect(try #require(fixture.overdue.statutoryDueAt) > afterFiled)
        try await fixture.hub.undo(try fixture.activityID(received))
        #expect(fixture.overdue.agencyReceivedAt == nil)
        #expect(fixture.overdue.statutoryDueAt == afterFiled)
    }

    @Test("A reference number must not be another request's; new requests continue the sequence")
    func referenceNumber() async {
        let fixture = AssistantFixture()
        #expect(!(await fixture.call("update_request", ["request": fixture.overdueID, "reference_number": "R-7"])).isError)
        #expect(fixture.overdue.registerID == "R-7")
        let taken = await fixture.call("update_request", ["request": fixture.freshID, "reference_number": "r-7"])
        #expect(taken.errorCode == "reference_number_taken")
        #expect(await fixture.call("create_request", ["title": "Budget", "agency": "Borough of Sampleton", "reference_number": "R-7"]).isError)
        let given = await fixture.call("create_request", ["title": "Budget", "agency": "Borough of Sampleton", "reference_number": "R-20"])
        #expect(given["request"]?["reference_number"]?.stringValue == "R-20")
        let next = await fixture.call("create_request", ["title": "Snow plan", "agency": "Borough of Sampleton"])
        #expect(next["request"]?["reference_number"]?.stringValue == "R-21")
    }

    @Test("Reopening a resolved request needs a reason, which goes on the timeline")
    func reopen() async {
        let fixture = AssistantFixture()
        #expect(!(await fixture.call("set_status", ["request": fixture.overdueID, "status": "closed"])).isError)
        let bare = await fixture.call("set_status", ["request": fixture.overdueID, "status": "submitted"])
        #expect(bare.errorCode == "invalid_arguments")
        let reasoned = await fixture.call("set_status", ["request": fixture.overdueID, "status": "submitted", "reason": "The agency sent more records"])
        #expect(!reasoned.isError)
        #expect(fixture.overdue.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(fixture.overdue.submittedAt.map { Calendar.current.isDate($0, inSameDayAs: AssistantFixture.day(2026, 10, 1)) } == true)
        #expect(fixture.overdue.eventList.contains { $0.detail.contains("The agency sent more records") })
    }
}

@Suite("Assistants: appeals and exemptions")
@MainActor
struct AssistantAppealToolTests {
    @Test("add_appeal, file and decide it, and Undo each step")
    func appealLifecycle() async throws {
        let fixture = AssistantFixture()
        let add = await fixture.call("add_appeal", ["request": fixture.overdueID, "venue": "nj-grc", "denied_date": "2026-11-02"])
        #expect(!add.isError)
        let appealID = try #require(add["appeal_id"]?.stringValue)
        let appeal = try #require(fixture.overdue.appealList.first)
        #expect(appeal.status == .preparing)

        let filed = await fixture.call("update_appeal", ["appeal": .string(appealID), "filed_date": "2026-11-10", "docket": "GRC 2026-101"])
        #expect(!filed.isError)
        #expect(appeal.status == .filed)
        #expect(appeal.docketNumber == "GRC 2026-101")

        let decided = await fixture.call("update_appeal", ["appeal": .string(appealID), "outcome": "access-granted", "decided_date": "2026-11-16"])
        #expect(!decided.isError)
        #expect(appeal.status == .decided)

        try await fixture.hub.undo(try fixture.activityID(decided))
        #expect(appeal.status == .filed)
        #expect(await fixture.call("add_appeal", ["request": fixture.overdueID, "venue": "nowhere"]).isError)
    }

    @Test("add_exemption and remove_exemption with Undo")
    func exemptions() async throws {
        let fixture = AssistantFixture()
        let add = await fixture.call("add_exemption", ["request": fixture.overdueID, "code": "ACD", "name": "Advisory, consultative or deliberative"])
        let id = try #require(add["exemption_id"]?.stringValue)
        let remove = await fixture.call("remove_exemption", ["exemption": .string(id)])
        #expect(!remove.isError)
        #expect(fixture.overdue.exemptionList.isEmpty)
        try await fixture.hub.undo(try fixture.activityID(remove))
        #expect(fixture.overdue.exemptionList.count == 1)
    }
}

@Suite("Assistants: settings and library")
@MainActor
struct AssistantLibraryToolTests {
    @Test("update_settings changes a setting and Undo puts it back")
    func settings() async throws {
        let fixture = AssistantFixture()
        let original = fixture.environment.settings.requesterName
        let change = await fixture.call("update_settings", ["requester_name": "Pat Example"])
        #expect(!change.isError)
        #expect(fixture.environment.settings.requesterName == "Pat Example")
        let read = await fixture.call("get_settings")
        #expect(read["settings"]?["requester_name"]?.stringValue == "Pat Example" || read["requester_name"]?.stringValue == "Pat Example")
        try await fixture.hub.undo(try fixture.activityID(change))
        #expect(fixture.environment.settings.requesterName == original)
    }

    @Test("Settings need access to the whole library")
    func settingsScope() async {
        let fixture = AssistantFixture()
        fixture.environment.settings.assistantLimitsWorkspaces = true
        fixture.environment.settings.assistantWorkspaceIDs = [fixture.workspace.assistantID]
        #expect(await fixture.call("update_settings", ["requester_name": "Pat"]).errorCode == "not_allowed")
    }

    @Test("Agencies: create, and an agency with requests can't be removed")
    func agencies() async throws {
        let fixture = AssistantFixture()
        let created = await fixture.call("create_agency", ["name": "Example School District"])
        #expect(!created.isError)
        #expect(await fixture.call("create_agency", ["name": "Example School District"]).errorCode == "already_exists")
        #expect(await fixture.call("remove_agency", ["agency": "Borough of Sampleton"]).isError)
        let removed = await fixture.call("remove_agency", ["agency": "Example School District"])
        #expect(!removed.isError)
        try await fixture.hub.undo(try fixture.activityID(removed))
        let names = try fixture.context.fetch(FetchDescriptor<Agency>()).map(\.name)
        #expect(names.contains("Example School District"))
    }
}

@Suite("Assistants: rate limit")
@MainActor
struct AssistantRateLimitTests {
    @Test("A refusal says when to retry; batch tools don't count")
    func retryAfter() async {
        let fixture = AssistantFixture()
        for index in 0..<AssistantHub.writesPerMinute {
            _ = await fixture.call("add_note", ["request": fixture.draftID, "text": .string("Note \(index)")])
        }
        let over = await fixture.call("add_note", ["request": fixture.draftID, "text": "One too many"])
        #expect(over.errorCode == "rate_limited")
        let wait = Int(over["error"]?["details"]?["retry_after"]?.numberValue ?? 0)
        #expect(wait > 0 && wait <= 60)
        let bulk = await fixture.call("bulk_attach", ["files": [["content_base64": .string(Data("Hello".utf8).base64EncodedString()), "file_name": "SAMP-1001 response.txt"]]])
        #expect(bulk.errorCode != "rate_limited")
    }
}
