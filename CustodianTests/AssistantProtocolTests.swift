//
//  AssistantProtocolTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The MCP layer (JSON-RPC framing, version negotiation, resources and
//  prompts), the duplicate guard, request snapshots, and the App Group
//  port the helper talks through.
//

import CoreFoundation
import Foundation
import SwiftData
import Testing
@testable import Custodian

// MARK: - MCP

@Suite("Assistants: MCP protocol")
@MainActor
struct MCPProtocolTests {
    let fixture = AssistantFixture()
    let session = UUID()

    func send(_ message: JSONValue) async -> JSONValue? {
        guard let data = await fixture.hub.handle(message.encoded(), session: session) else { return nil }
        return try? JSONValue.decode(data)
    }

    func initialize(version: String = "2025-11-25") async -> JSONValue? {
        await send([
            "jsonrpc": "2.0", "id": 1, "method": "initialize",
            "params": ["protocolVersion": .string(version), "capabilities": [:], "clientInfo": ["name": "Inspector", "version": "0.17"]],
        ])
    }

    @Test("initialize agrees a version and describes the server")
    func initializeHandshake() async {
        let reply = await initialize(version: "2025-06-18")
        #expect(reply?["result"]?["protocolVersion"]?.stringValue == "2025-06-18")
        #expect(reply?["result"]?["serverInfo"]?["name"]?.stringValue == "custodian")
        #expect(reply?["result"]?["capabilities"]?["tools"] != nil)
        #expect(reply?["result"]?["instructions"]?.stringValue?.contains("untrusted-content") == true)

        let future = await initialize(version: "2099-01-01")
        #expect(future?["result"]?["protocolVersion"]?.stringValue == "2025-11-25")
    }

    @Test("The client's name lands in the Activity log")
    func clientName() async {
        _ = await initialize()
        _ = await send(["jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": "get_dashboard", "arguments": [:]]])
        #expect(fixture.hub.log.entries.first?.clientName == "Inspector")
    }

    @Test("tools/call returns text and structured content")
    func toolCall() async {
        _ = await initialize()
        let reply = await send(["jsonrpc": "2.0", "id": 2, "method": "tools/call", "params": ["name": "search_requests", "arguments": ["overdue": true]]])
        let result = reply?["result"]
        #expect(result?["isError"]?.boolValue == false)
        #expect(result?["structuredContent"]?["total"]?.numberValue == 1)
        #expect(result?["content"]?[0]?["type"]?.stringValue == "text")
    }

    @Test("A failing tool is a tool error, not a protocol error")
    func toolError() async {
        let reply = await send(["jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": ["name": "get_request", "arguments": ["request": "nope"]]])
        #expect(reply?["error"] == nil)
        #expect(reply?["result"]?["isError"]?.boolValue == true)
    }

    @Test("ping, notifications, unknown methods, bad JSON and batches")
    func framing() async throws {
        #expect(await send(["jsonrpc": "2.0", "id": 4, "method": "ping"])?["result"] == [:])
        #expect(await send(["jsonrpc": "2.0", "method": "notifications/initialized"]) == nil)
        #expect(await send(["jsonrpc": "2.0", "id": 5, "method": "sampling/createMessage"])?["error"]?["code"]?.numberValue == -32601)
        #expect(await send(["id": 6, "method": "ping"])?["error"]?["code"]?.numberValue == -32600)

        let garbage = await fixture.hub.handle(Data("{not json".utf8), session: session)
        let parsed = try JSONValue.decode(try #require(garbage))
        #expect(parsed["error"]?["code"]?.numberValue == -32700)

        let batch = await send([
            ["jsonrpc": "2.0", "id": 7, "method": "ping"],
            ["jsonrpc": "2.0", "method": "notifications/initialized"],
            ["jsonrpc": "2.0", "id": 8, "method": "ping"],
        ])
        #expect(batch?.arrayValue?.count == 2)
    }

    @Test("Resources: list, template and read a request")
    func resources() async {
        let list = await send(["jsonrpc": "2.0", "id": 9, "method": "resources/list"])
        let uris = list?["result"]?["resources"]?.arrayValue?.compactMap { $0["uri"]?.stringValue } ?? []
        #expect(uris.contains("custodian://request/\(fixture.overdue.uid.uuidString)"))

        let templates = await send(["jsonrpc": "2.0", "id": 10, "method": "resources/templates/list"])
        #expect(templates?["result"]?["resourceTemplates"]?[0]?["uriTemplate"]?.stringValue == "custodian://request/{id}")

        let read = await send(["jsonrpc": "2.0", "id": 11, "method": "resources/read", "params": ["uri": "custodian://request/SAMP-1001"]])
        #expect(read?["result"]?["contents"]?[0]?["text"]?.stringValue?.contains("Council meeting minutes") == true)

        let missing = await send(["jsonrpc": "2.0", "id": 12, "method": "resources/read", "params": ["uri": "custodian://request/none"]])
        #expect(missing?["error"]?["code"]?.numberValue == -32002)
    }

    @Test("Prompts: the weekly review and follow-up drafts, drafting only")
    func prompts() async {
        let list = await send(["jsonrpc": "2.0", "id": 13, "method": "prompts/list"])
        let names = list?["result"]?["prompts"]?.arrayValue?.compactMap { $0["name"]?.stringValue } ?? []
        #expect(names == ["weekly_records_review", "draft_follow_ups"])

        let drafts = await send(["jsonrpc": "2.0", "id": 14, "method": "prompts/get", "params": ["name": "draft_follow_ups"]])
        let text = drafts?["result"]?["messages"]?[0]?["content"]?["text"]?.stringValue ?? ""
        #expect(text.contains("Don't send anything"))
    }

    @Test("With access off, resources are empty too")
    func resourcesOff() async {
        fixture.environment.settings.assistantAccessEnabled = false
        let list = await send(["jsonrpc": "2.0", "id": 15, "method": "resources/list"])
        #expect(list?["result"]?["resources"]?.arrayValue?.isEmpty == true)
    }
}

// MARK: - Duplicates

@Suite("Assistants: duplicate guard")
struct DuplicateRequestGuardTests {
    let base = DuplicateRequestGuard.Candidate(
        key: "a", title: "Council meeting minutes September", agencyKey: "agency-1",
        confirmationNumber: "SAMP-1001", date: Date(timeIntervalSince1970: 1_790_000_000)
    )

    @Test("The same confirmation number matches whatever the title")
    func confirmation() {
        let other = DuplicateRequestGuard.Candidate(key: "b", title: "Something else", agencyKey: "agency-2", confirmationNumber: "samp 1001", date: .distantPast)
        #expect(DuplicateRequestGuard.matches(for: base, among: [other]).first?.score == 1000)
    }

    @Test("Same agency, close in time, similar title matches; otherwise not")
    func similar() {
        let close = DuplicateRequestGuard.Candidate(key: "b", title: "Minutes of the September council meeting", agencyKey: "AGENCY-1", date: base.date.addingTimeInterval(3 * 86_400))
        let far = DuplicateRequestGuard.Candidate(key: "c", title: close.title, agencyKey: "agency-1", date: base.date.addingTimeInterval(60 * 86_400))
        let elsewhere = DuplicateRequestGuard.Candidate(key: "d", title: close.title, agencyKey: "agency-9", date: base.date)
        let unrelated = DuplicateRequestGuard.Candidate(key: "e", title: "Snow removal contracts", agencyKey: "agency-1", date: base.date)
        let found = DuplicateRequestGuard.matches(for: base, among: [close, far, elsewhere, unrelated, base]).map(\.key)
        #expect(found == ["b"])
    }

    @Test("Significant words drop filler and years, shorten months, keep short codes")
    func significantWords() {
        #expect(DuplicateRequestGuard.significantWords("OPRA request: July 2025 minutes, Lot B7 of the borough")
                == ["jul", "minutes", "lot", "b7"])
    }
}

// MARK: - Snapshots

@Suite("Assistants: request snapshots")
@MainActor
struct RequestSnapshotTests {
    @Test("The version changes with the request and only with it")
    func version() {
        let fixture = AssistantFixture()
        let before = RequestSnapshot(fixture.overdue)
        #expect(RequestSnapshot(fixture.overdue).version == before.version)
        fixture.overdue.custodianName = "Pat Clerk"
        let after = RequestSnapshot(fixture.overdue)
        #expect(after.version != before.version)
        #expect(RequestSnapshot.changes(from: before, to: after).map(\.field) == ["custodian_name"])
    }

    @Test("Snapshots survive a round trip through JSON")
    func codable() throws {
        let fixture = AssistantFixture()
        let snapshot = RequestSnapshot(fixture.overdue)
        let decoded = try JSONDecoder().decode(RequestSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded.version == snapshot.version)
    }

    @Test("Restoring brings fields back and removes only rows added since")
    func restore() async {
        let fixture = AssistantFixture()
        let request = fixture.overdue
        let workflow = fixture.environment.workflow
        let kept = workflow.addNote("Kept", to: request, context: fixture.context)
        let before = RequestSnapshot(request)
        request.custodianName = "Changed"
        _ = workflow.addNote("Added later", to: request, context: fixture.context)
        let after = RequestSnapshot(request)

        await workflow.restore(request, to: before, removingRowsAddedBy: after, context: fixture.context)
        #expect(request.custodianName.isEmpty)
        #expect(request.noteList.map(\.persistentModelID) == [kept.persistentModelID])
    }
}

// MARK: - The port

/// Whether this process may publish a port under its App Group: only a
/// build signed with the App Group entitlement can.
private nonisolated func canPublishAssistantPort() -> Bool {
    guard let group = Bundle.main.object(forInfoDictionaryKey: AssistantWire.appGroupInfoKey) as? String,
          !group.isEmpty, !group.hasPrefix("$(") else { return false }
    let name = "\(group).probe-\(UUID().uuidString)" as CFString
    guard let port = CFMessagePortCreateLocal(nil, name, { _, _, _, _ in nil }, nil, nil) else { return false }
    CFMessagePortInvalidate(port)
    return true
}

private nonisolated func testPortName() -> String {
    let group = Bundle.main.object(forInfoDictionaryKey: AssistantWire.appGroupInfoKey) as? String ?? ""
    return AssistantWire.portName(appGroup: "\(group).test-\(UUID().uuidString.prefix(8))")
}

@Suite("Assistants: App Group port", .enabled(if: canPublishAssistantPort(), "Needs a build signed with the App Group"))
@MainActor
struct AssistantPortTests {
    @Test("A helper's message reaches the app and its answer comes back")
    func roundTrip() async throws {
        let name = testPortName()
        let listener = AssistantPortListener(portName: name) { message, _ in
            Data("echo:".utf8) + message
        }
        #expect(listener.start())
        defer { listener.stop() }

        let client = AssistantPortClient(portName: name)
        let reply = try await Task.detached {
            try client.exchange(AssistantWire.Submission(session: UUID(), message: Data("hello".utf8)))
        }.value
        #expect(reply == Data("echo:hello".utf8))
    }

    @Test("Through the hub: initialize and a tool call over the real port")
    func throughHub() async throws {
        let fixture = AssistantFixture()
        let name = testPortName()
        let hub = fixture.hub
        let listener = AssistantPortListener(portName: name) { message, session in
            await hub.handle(message, session: session)
        }
        #expect(listener.start())
        defer { listener.stop() }

        let client = AssistantPortClient(portName: name)
        let session = UUID()
        let initialize = Data(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","clientInfo":{"name":"Port Test","version":"1"}}}"#.utf8)
        let call = Data(#"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"search_requests","arguments":{"overdue":true}}}"#.utf8)
        let replies = try await Task.detached {
            [try client.exchange(AssistantWire.Submission(session: session, message: initialize)),
             try client.exchange(AssistantWire.Submission(session: session, message: call))]
        }.value
        let result = try JSONValue.decode(try #require(replies[1]))
        #expect(result["result"]?["structuredContent"]?["total"]?.numberValue == 1)
        #expect(fixture.hub.log.entries.first?.clientName == "Port Test")
    }

    @Test("Many exchanges at once all come back (the bridge sends from many threads)")
    func concurrentExchanges() async throws {
        let name = testPortName()
        let listener = AssistantPortListener(portName: name) { message, _ in
            Data("echo:".utf8) + message
        }
        #expect(listener.start())
        defer { listener.stop() }

        let client = AssistantPortClient(portName: name)
        let session = UUID()
        let replies = try await withThrowingTaskGroup(of: Data?.self) { group in
            for n in 0..<32 {
                group.addTask {
                    try await Task.detached {
                        var last: Data?
                        for i in 0..<20 {
                            last = try client.exchange(AssistantWire.Submission(session: session, message: Data("m\(n)-\(i)".utf8)))
                        }
                        return last
                    }.value
                }
            }
            var all: [Data?] = []
            for try await r in group { all.append(r) }
            return all
        }
        #expect(replies.count == 32)
        #expect(replies.allSatisfy { ($0.flatMap { String(data: $0, encoding: .utf8) } ?? "").hasPrefix("echo:m") })
    }

    @Test("A stopped port is unreachable, and the client says so")
    func unreachable() async {
        let client = AssistantPortClient(portName: testPortName())
        #expect(!client.isReachable)
        let failure = await Task.detached { () -> AssistantPortClient.Failure? in
            do {
                _ = try client.exchange(AssistantWire.Submission(session: UUID(), message: Data()))
                return nil
            } catch let failure as AssistantPortClient.Failure {
                return failure
            } catch {
                return nil
            }
        }.value
        #expect(failure == .unreachable)
    }
}

@Suite("Assistants: port sends are serialized")
struct AssistantPortSendGateTests {
    /// custodian-mcp answers every request on its own thread; Core
    /// Foundation's message-port send isn't safe to overlap on the shared
    /// remote port (21 helper crashes on 12-07/12-08). Nothing wrapped by
    /// the gate may ever run alongside another.
    @Test("Two sends never overlap, however many threads try")
    func neverOverlaps() async {
        let running = NSLock()
        nonisolated(unsafe) var inside = 0
        nonisolated(unsafe) var peak = 0
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<64 {
                group.addTask {
                    for _ in 0..<200 {
                        AssistantPortClient.sendGate.run {
                            running.lock(); inside += 1; peak = max(peak, inside); running.unlock()
                            Thread.sleep(forTimeInterval: 0.00005)
                            running.lock(); inside -= 1; running.unlock()
                        }
                    }
                }
            }
        }
        #expect(peak == 1)
    }

    @Test("The gate passes errors through and releases the lock")
    func throwsAndReleases() {
        struct Boom: Error {}
        #expect(throws: Boom.self) { try AssistantPortClient.sendGate.run { throw Boom() } }
        #expect(AssistantPortClient.sendGate.run { 7 } == 7)
    }
}

// MARK: - Activity log and connection settings

@Suite("Assistants: activity log and setup")
@MainActor
struct AssistantActivityLogTests {
    @Test("The log keeps its newest entries, saves to disk and exports readable JSON")
    func persistence() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "activity-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let log = AssistantActivityLog(fileURL: url)
        for index in 0..<(AssistantActivityLog.capacity + 5) {
            log.append(AssistantActivityEntry(clientName: "Test", clientVersion: "1", tool: "get_dashboard", isWrite: false, arguments: "{}", summary: "Read \(index)", outcome: .succeeded))
        }
        #expect(log.entries.count == AssistantActivityLog.capacity)
        #expect(log.entries.first?.summary == "Read \(AssistantActivityLog.capacity + 4)")
        log.saveNow()

        let reopened = AssistantActivityLog(fileURL: url)
        #expect(reopened.entries.count == AssistantActivityLog.capacity)
        let exported = try JSONValue.decode(reopened.exportData())
        #expect(exported[0]?["assistant"]?.stringValue == "Test 1")
        #expect(exported[0]?["before"] == nil)
    }

    @Test("Change arguments are logged without file contents")
    func fileContentsNotLogged() async {
        let fixture = AssistantFixture()
        _ = await fixture.call("attach_file", [
            "request": .string(fixture.overdue.uid.uuidString),
            "content_base64": .string(Data(repeating: 65, count: 4096).base64EncodedString()),
            "file_name": "big.txt",
        ])
        let arguments = fixture.hub.log.entries.first?.arguments ?? ""
        #expect(!arguments.contains("QUFB"))
        #expect(arguments.count < 1000)
    }

    @Test("Connection settings name the helper for each assistant")
    func connectionText() {
        let path = "/Applications/Custodian.app/Contents/MacOS/custodian-mcp"
        #expect(AssistantConnection.claudeCode.text(helperPath: path) == "claude mcp add custodian -- \(path)")
        #expect(AssistantConnection.claudeCode.text(helperPath: "/Users/x/My Apps/custodian-mcp").contains("'/Users/x/My Apps/custodian-mcp'"))
        #expect(AssistantConnection.codex.text(helperPath: path).contains("[mcp_servers.custodian]"))
        let desktop = try? JSONValue.decode(Data(AssistantConnection.claudeDesktop.text(helperPath: path).utf8))
        #expect(desktop?["mcpServers"]?["custodian"]?["command"]?.stringValue == path)
    }
}
