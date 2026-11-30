//
//  AssistantLargeFileTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  End to end over MCP (JSON-RPC through AssistantHub.handle, as the
//  custodian-mcp helper sends it): a 200 MB file is uploaded in pieces,
//  attached, sent again and recognised as already attached, removed, and
//  brought back by undo_change, byte for byte, and each upload is shown
//  to land on disk as it arrives. It also reports the process's memory;
//  the memory bound is asserted only in an isolated run (CUSTODIAN_PERF=1),
//  since in the full suite other tests share the process.
//

import CryptoKit
import Darwin
import Foundation
import Testing
@testable import Custodian

@Suite("Assistants: a 200 MB file over MCP")
@MainActor
struct AssistantLargeFileTests {
    static let fileBytes = 200_000_000
    static let chunkBytes = 4 << 20

    let fixture = AssistantFixture()
    let session = UUID()

    /// The process's physical footprint now, and the most it has been.
    static func memory() -> (now: UInt64, peak: UInt64) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, 0) }
        return (info.phys_footprint, UInt64(max(0, info.ledger_phys_footprint_peak)))
    }

    /// Piece `index` of the test file: varied bytes, the same every run.
    static func piece(_ index: Int) -> Data {
        let start = index * chunkBytes
        let count = min(chunkBytes, fileBytes - start)
        var data = Data(count: count)
        data.withUnsafeMutableBytes { buffer in
            let bytes = buffer.bindMemory(to: UInt8.self)
            var value = UInt32(truncatingIfNeeded: index &* 2_654_435_761 | 1)
            for offset in 0..<count {
                value ^= value << 13; value ^= value >> 17; value ^= value << 5
                bytes[offset] = UInt8(truncatingIfNeeded: value)
            }
        }
        return data
    }

    static let measuresMemory = ProcessInfo.processInfo.environment["CUSTODIAN_PERF"] == "1"

    static var pieceCount: Int { (fileBytes + chunkBytes - 1) / chunkBytes }

    func call(_ name: String, _ arguments: JSONValue, id: Int) async throws -> JSONValue {
        let message: JSONValue = ["jsonrpc": "2.0", "id": .int(id), "method": "tools/call", "params": ["name": .string(name), "arguments": arguments]]
        let reply = try #require(await fixture.hub.handle(message.encoded(), session: session))
        let decoded = try JSONValue.decode(reply)
        return try #require(decoded["result"]?["structuredContent"])
    }

    /// Uploads the test file and returns its upload id, with the most
    /// memory seen between pieces.
    func uploadFile(sha256: String, startID: Int) async throws -> (id: String, highest: UInt64) {
        let begin = try await call("begin_upload", ["file_name": "bodycam.mov", "size": .int(Self.fileBytes)], id: startID)
        let uploadID = try #require(begin["upload_id"]?.stringValue)
        var highest: UInt64 = 0
        for index in 0..<Self.pieceCount {
            let piece = Self.piece(index)
            let sent = try await call("upload_chunk", [
                "upload_id": .string(uploadID), "offset": .int(index * Self.chunkBytes),
                "content_base64": .string(piece.base64EncodedString()),
            ], id: startID + 1 + index)
            #expect(sent["error"] == nil)
            highest = max(highest, Self.memory().now)
        }
        let finish = try await call("finish_upload", ["upload_id": .string(uploadID), "sha256": .string(sha256)], id: startID + 1000)
        #expect(finish["sha256"]?.stringValue == sha256)
        // The pieces went to a file on disk as they arrived, not memory.
        // (Holds however many other tests run alongside.)
        let staged = try #require(try fixture.environment.assistantToolbox?.uploads.finished(uploadID))
        let onDisk = try FileManager.default.attributesOfItem(atPath: staged.url.path)[.size] as? Int
        #expect(onDisk == Self.fileBytes)
        return (uploadID, highest)
    }

    @Test("Upload, attach, dedupe, remove and undo a 200 MB file")
    func largeFile() async throws {
        let initialize: JSONValue = [
            "jsonrpc": "2.0", "id": 0, "method": "initialize",
            "params": ["protocolVersion": "2025-11-25", "capabilities": [:], "clientInfo": ["name": "Large File Test", "version": "1"]],
        ]
        _ = try #require(await fixture.hub.handle(initialize.encoded(), session: session))

        var hasher = SHA256()
        for index in 0..<Self.pieceCount { hasher.update(data: Self.piece(index)) }
        let sha256 = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        let start = Self.memory()

        // Upload and attach.
        let first = try await uploadFile(sha256: sha256, startID: 1)
        let attach = try await call("attach_file", ["request": .string(fixture.overdue.uid.uuidString), "upload_id": .string(first.id)], id: 2000)
        #expect(attach["error"] == nil)
        let attachmentID = try #require(attach["attachment_id"]?.stringValue)
        let attachment = try #require(fixture.overdue.attachmentList.first)
        #expect(attachment.byteCount == Int64(Self.fileBytes))
        #expect(attachment.sha256 == sha256)
        let afterAttach = Self.memory().now

        // The same file again: recognised, nothing added.
        let second = try await uploadFile(sha256: sha256, startID: 3000)
        let again = try await call("attach_file", ["request": .string(fixture.overdue.uid.uuidString), "upload_id": .string(second.id)], id: 5000)
        #expect(again["already_attached"]?.boolValue == true)
        #expect(again["attachment_id"]?.stringValue == attachmentID)
        #expect(fixture.overdue.attachmentList.count == 1)
        let afterDedupe = Self.memory().now

        // Remove, then undo the removal.
        let remove = try await call("remove_attachment", ["attachment": .string(attachmentID)], id: 5001)
        #expect(remove["error"] == nil)
        #expect(fixture.overdue.attachmentList.isEmpty)
        let undo = try await call("undo_change", ["activity_id": remove["activity_id"] ?? .null], id: 5002)
        #expect(undo["error"] == nil)
        let restored = try #require(fixture.overdue.attachmentList.first)
        #expect(restored.sha256 == sha256)
        let afterUndo = Self.memory().now

        // The file on disk is the file sent, byte for byte.
        let url = fixture.environment.attachmentStore.url(forRelativePath: restored.relativePath)
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var check = SHA256()
        while true {
            let more = try autoreleasepool { () -> Bool in
                guard let data = try handle.read(upToCount: 8 << 20), !data.isEmpty else { return false }
                check.update(data: data)
                return true
            }
            if !more { break }
        }
        #expect(check.finalize().map { String(format: "%02x", $0) }.joined() == sha256)

        let end = Self.memory()
        let highest = max(first.highest, second.highest)
        let megabyte = 1_048_576.0
        print(String(
            format: "LARGE-FILE-MEMORY start=%.1fMB highest-between-pieces=%.1fMB (+%.1fMB) after-attach=%.1fMB after-dedupe=%.1fMB after-undo=%.1fMB end=%.1fMB process-peak=%.1fMB",
            Double(start.now) / megabyte, Double(highest) / megabyte,
            (Double(highest) - Double(start.now)) / megabyte,
            Double(afterAttach) / megabyte, Double(afterDedupe) / megabyte, Double(afterUndo) / megabyte,
            Double(end.now) / megabyte, Double(end.peak) / megabyte
        ))
        // Never anywhere near the file's size held at once. The footprint
        // is the whole process's, so other tests running in parallel
        // inflate it; the bound is checked only when this test runs on its
        // own (CUSTODIAN_PERF=1; from xcodebuild,
        // TEST_RUNNER_CUSTODIAN_PERF=1 with
        // -only-testing:CustodianTests/AssistantLargeFileTests).
        if Self.measuresMemory {
            #expect(highest < start.now + 100 * 1_048_576)
            #expect(end.now < start.now + 100 * 1_048_576)
        }
    }
}
