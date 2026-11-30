//
//  MCPServer.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Model Context Protocol, spoken by the app. MCP is the open standard
//  AI apps (Claude, ChatGPT, Codex, …) use to call tools on your Mac: JSON-
//  RPC 2.0 messages for initialize, tools, resources and prompts. The
//  `custodian-mcp` helper only carries messages between an assistant and
//  this server, so all of the protocol, every check and every change
//  happen here, in the app, on the main context.
//
//  Written against the 2025-11-25 revision with Foundation alone (no SDK
//  package: the surface is small and the project takes no dependencies),
//  and still answering clients that ask for 2025-06-18, 2025-03-26 or
//  2024-11-05.
//

import Foundation

/// Who is calling: the name and version an assistant's app gives itself
/// when it connects (MCP's `clientInfo`). Shown in the Activity log.
nonisolated struct AssistantClientInfo: Sendable, Equatable {
    var name: String
    var version: String

    static let unknown = AssistantClientInfo(name: "Unknown assistant", version: "")
}

/// A tool's result: structured data for the assistant, a text rendering
/// of it, and whether it's an error the assistant should read and adapt to.
nonisolated struct AssistantToolResult: Sendable, Equatable {
    var structured: JSONValue
    var isError: Bool

    static func success(_ structured: JSONValue) -> AssistantToolResult {
        AssistantToolResult(structured: structured, isError: false)
    }

    static func failure(_ message: String, code: String, details: JSONValue = .null) -> AssistantToolResult {
        var error: [String: JSONValue] = ["code": .string(code), "message": .string(message)]
        if details != .null { error["details"] = details }
        return AssistantToolResult(structured: ["error": .object(error)], isError: true)
    }
}

/// What assistants can do, supplied by the Assistants feature: the tools,
/// resources and prompts, and how to run them.
@MainActor
protocol AssistantToolProvider: AnyObject {
    /// Tool definitions as MCP lists them (`name`, `title`,
    /// `description`, `inputSchema`, `annotations`).
    var toolDefinitions: [JSONValue] { get }
    func callTool(name: String, arguments: JSONValue, client: AssistantClientInfo) async -> AssistantToolResult

    var resourceTemplates: [JSONValue] { get }
    /// A page of resources, and the cursor for the next page.
    func listResources(cursor: String?) -> (resources: [JSONValue], nextCursor: String?)
    /// The `contents` array for a resource URI, or nil if it doesn't exist.
    func readResource(uri: String) -> [JSONValue]?

    var promptDefinitions: [JSONValue] { get }
    /// `description` and `messages` for a prompt, or nil if it doesn't exist.
    func prompt(name: String, arguments: [String: String]) -> JSONValue?

    /// A short paragraph telling the assistant what Custodian is and how to
    /// use it, sent with `initialize`.
    var instructions: String { get }
}

@MainActor
final class MCPServer {
    static let supportedProtocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]

    private struct Session {
        var client: AssistantClientInfo
        var protocolVersion: String
    }

    private weak var provider: (any AssistantToolProvider)?
    private let serverVersion: String
    private var sessions: [UUID: Session] = [:]

    init(provider: any AssistantToolProvider, serverVersion: String) {
        self.provider = provider
        self.serverVersion = serverVersion
    }

    /// The client a session introduced itself as.
    func client(for session: UUID) -> AssistantClientInfo {
        sessions[session]?.client ?? .unknown
    }

    /// Handles one JSON-RPC message (or batch) from a session. Returns the
    /// encoded reply, or nil when nothing is owed (notifications).
    func handle(_ data: Data, session: UUID) async -> Data? {
        let message: JSONValue
        do {
            message = try JSONValue.decode(data)
        } catch {
            return Self.errorResponse(id: .null, code: -32700, message: "Parse error: the message isn't JSON.").encoded()
        }
        if let batch = message.arrayValue {
            var replies: [JSONValue] = []
            for item in batch {
                if let reply = await handleMessage(item, session: session) { replies.append(reply) }
            }
            return replies.isEmpty ? nil : JSONValue.array(replies).encoded()
        }
        return await handleMessage(message, session: session)?.encoded()
    }

    private func handleMessage(_ message: JSONValue, session: UUID) async -> JSONValue? {
        guard message["jsonrpc"]?.stringValue == "2.0", let method = message["method"]?.stringValue else {
            // A response from the client (we send no requests) is ignored.
            if message["result"] != nil || message["error"] != nil { return nil }
            return Self.errorResponse(id: message["id"] ?? .null, code: -32600, message: "Invalid request.")
        }
        guard let id = message["id"], !id.isNull else {
            // Notifications (initialized, cancelled, …) need no reply.
            return nil
        }
        let params = message["params"] ?? [:]
        do {
            let result = try await dispatch(method: method, params: params, session: session)
            return ["jsonrpc": "2.0", "id": id, "result": result]
        } catch let error as RPCError {
            return Self.errorResponse(id: id, code: error.code, message: error.message)
        } catch {
            return Self.errorResponse(id: id, code: -32603, message: "Internal error: \(error.localizedDescription)")
        }
    }

    private struct RPCError: Error {
        var code: Int
        var message: String

        static func invalidParams(_ message: String) -> RPCError { RPCError(code: -32602, message: message) }
    }

    private func dispatch(method: String, params: JSONValue, session: UUID) async throws -> JSONValue {
        guard let provider else { throw RPCError(code: -32603, message: "Custodian is shutting down.") }
        switch method {
        case "initialize":
            return initialize(params: params, session: session, provider: provider)

        case "ping":
            return [:]

        case "tools/list":
            return ["tools": .array(provider.toolDefinitions)]

        case "tools/call":
            guard let name = params["name"]?.stringValue else {
                throw RPCError.invalidParams("tools/call needs a tool name.")
            }
            let arguments = params["arguments"] ?? [:]
            guard arguments.objectValue != nil || arguments.isNull else {
                throw RPCError.invalidParams("Tool arguments must be an object.")
            }
            let result = await provider.callTool(name: name, arguments: arguments.isNull ? [:] : arguments, client: client(for: session))
            return Self.toolCallResult(result)

        case "resources/list":
            let page = provider.listResources(cursor: params["cursor"]?.stringValue)
            var result: [String: JSONValue] = ["resources": .array(page.resources)]
            if let next = page.nextCursor { result["nextCursor"] = .string(next) }
            return .object(result)

        case "resources/templates/list":
            return ["resourceTemplates": .array(provider.resourceTemplates)]

        case "resources/read":
            guard let uri = params["uri"]?.stringValue else {
                throw RPCError.invalidParams("resources/read needs a uri.")
            }
            guard let contents = provider.readResource(uri: uri) else {
                // MCP's code for "resource not found".
                throw RPCError(code: -32002, message: "No resource at \(uri).")
            }
            return ["contents": .array(contents)]

        case "prompts/list":
            return ["prompts": .array(provider.promptDefinitions)]

        case "prompts/get":
            guard let name = params["name"]?.stringValue else {
                throw RPCError.invalidParams("prompts/get needs a prompt name.")
            }
            var arguments: [String: String] = [:]
            for (key, value) in params["arguments"]?.objectValue ?? [:] {
                arguments[key] = value.stringValue ?? value.text()
            }
            guard let prompt = provider.prompt(name: name, arguments: arguments) else {
                throw RPCError.invalidParams("No prompt named \(name).")
            }
            return prompt

        case "logging/setLevel", "completion/complete":
            return [:]

        default:
            throw RPCError(code: -32601, message: "Custodian doesn't support \(method).")
        }
    }

    private func initialize(params: JSONValue, session: UUID, provider: any AssistantToolProvider) -> JSONValue {
        let requested = params["protocolVersion"]?.stringValue ?? ""
        let version = Self.supportedProtocolVersions.contains(requested) ? requested : Self.supportedProtocolVersions[0]
        let info = params["clientInfo"]
        let name = info?["title"]?.stringValue ?? info?["name"]?.stringValue ?? ""
        sessions[session] = Session(
            client: AssistantClientInfo(
                name: name.isEmpty ? AssistantClientInfo.unknown.name : name,
                version: info?["version"]?.stringValue ?? ""
            ),
            protocolVersion: version
        )
        return [
            "protocolVersion": .string(version),
            "capabilities": [
                "tools": ["listChanged": false],
                "resources": ["listChanged": false, "subscribe": false],
                "prompts": ["listChanged": false],
            ],
            "serverInfo": [
                "name": "custodian",
                "title": "Custodian",
                "version": .string(serverVersion),
            ],
            "instructions": .string(provider.instructions),
        ]
    }

    /// MCP's shape for a tool result: the data as text (for clients that
    /// read only text) and as `structuredContent`.
    static func toolCallResult(_ result: AssistantToolResult) -> JSONValue {
        let structured: JSONValue = result.structured.objectValue != nil ? result.structured : ["result": result.structured]
        return [
            "content": [["type": "text", "text": .string(structured.text(pretty: true))]],
            "structuredContent": structured,
            "isError": .bool(result.isError),
        ]
    }

    static func errorResponse(id: JSONValue, code: Int, message: String) -> JSONValue {
        ["jsonrpc": "2.0", "id": id, "error": ["code": .int(code), "message": .string(message)]]
    }
}
