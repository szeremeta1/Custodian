//
//  Bridge.swift
//  custodian-mcp
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One assistant connection: carries its messages to the app and the
//  app's replies back, finds or opens the app, and answers for it when it
//  can't be reached.
//

import AppKit
import Foundation
import Synchronization

final class Bridge: Sendable {
    /// Identifies this connection to the app, which keeps the assistant's
    /// name (from `initialize`) under it for the Activity log.
    let session = UUID()
    let appURL: URL
    let bundleIdentifier: String?
    let client: AssistantPortClient?

    private struct State: Sendable {
        /// The assistant's `initialize`, replayed if the app restarts.
        var initializeMessage: Data?
        var appKnowsSession = false
        var lastLaunch: Date?
    }

    private let state = Mutex(State())
    private let output = DispatchQueue(label: "custodian-mcp.output")

    /// The largest file handed to the app (the app enforces the same).
    static let maximumFileBytes = 50 * 1024 * 1024

    init() {
        // …/Custodian.app/Contents/MacOS/custodian-mcp → …/Custodian.app
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let candidate = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        // Read the app's Info.plist directly: Bundle caches and, for a tool
        // inside Contents/MacOS, can answer for the tool instead.
        let info = NSDictionary(contentsOf: candidate.appending(path: "Contents/Info.plist")) as? [String: Any]
        appURL = candidate
        bundleIdentifier = info?["CFBundleIdentifier"] as? String
        let group = ProcessInfo.processInfo.environment["CUSTODIAN_APP_GROUP"]
            ?? info?[AssistantWire.appGroupInfoKey] as? String
        if let group, !group.isEmpty, !group.hasPrefix("$(") {
            client = AssistantPortClient(portName: AssistantWire.portName(appGroup: group))
        } else {
            client = nil
            log("custodian-mcp must run from inside Custodian.app (found no App Group at \(candidate.path)).")
        }
    }

    // MARK: Messages

    /// Whether the message is `initialize`, which must reach the app before
    /// anything that follows it.
    static func isInitialize(_ raw: Data) -> Bool {
        guard let object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else { return false }
        return object["method"] as? String == "initialize"
    }

    func handle(_ raw: Data) {
        guard let parsed = try? JSONSerialization.jsonObject(with: raw) else {
            write(response(id: NSNull(), error: (-32700, "Parse error: the message isn't JSON.")))
            return
        }
        let object = parsed as? [String: Any]
        let method = object?["method"] as? String
        let id = object?["id"]
        let isInitialize = method == "initialize"
        let message = inliningFiles(in: object) ?? raw
        if isInitialize {
            state.withLock { $0.initializeMessage = message }
        }

        switch forward(message, isInitialize: isInitialize) {
        case .success(let reply):
            if let reply { write(reply) }
        case .failure(let reason):
            // Notifications need no answer, even a local one.
            guard let id, !(id is NSNull) else { return }
            write(localAnswer(method: method ?? "", id: id, params: object?["params"] as? [String: Any], reason: reason))
        }
    }

    /// Why the app can't answer.
    enum Unavailable: Error {
        case notInstalled
        case notRunning
        case accessOff
        case failed(String)

        var explanation: String {
            switch self {
            case .notInstalled:
                "custodian-mcp isn't inside Custodian.app. Point your assistant at /Applications/Custodian.app/Contents/MacOS/custodian-mcp."
            case .notRunning:
                "Custodian isn't running and couldn't be opened. Ask the user to open Custodian."
            case .accessOff:
                "Custodian is running but assistant access is turned off. Ask the user to turn it on in Custodian → Settings → Assistants, then try again."
            case .failed(let detail):
                "Custodian didn't answer (\(detail)). Ask the user to check that Custodian is open, then try again."
            }
        }
    }

    private func forward(_ message: Data, isInitialize: Bool) -> Result<Data?, Unavailable> {
        guard let client else { return .failure(.notInstalled) }
        if let problem = ensureReachable(client) { return .failure(problem) }

        // A relaunched app doesn't know this connection: introduce it again.
        let replay: Data? = state.withLock { isInitialize || $0.appKnowsSession ? nil : $0.initializeMessage }
        if let replay {
            _ = try? client.exchange(AssistantWire.Submission(session: session, message: replay))
        }
        do {
            let reply = try client.exchange(AssistantWire.Submission(session: session, message: message))
            state.withLock { $0.appKnowsSession = true }
            return .success(reply)
        } catch AssistantPortClient.Failure.unreachable {
            state.withLock { $0.appKnowsSession = false }
            return .failure(isAppRunning ? .accessOff : .notRunning)
        } catch {
            return .failure(.failed("\(error)"))
        }
    }

    // MARK: Finding and opening the app

    private var isAppRunning: Bool {
        guard let bundleIdentifier else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    /// Nil once the port answers; otherwise why it doesn't.
    private func ensureReachable(_ client: AssistantPortClient) -> Unavailable? {
        if client.isReachable { return nil }
        if isAppRunning {
            // Starting up, or access is off: give it a moment.
            return waitForPort(client, seconds: 3) ? nil : .accessOff
        }
        let shouldLaunch = state.withLock { state -> Bool in
            if let last = state.lastLaunch, Date.now.timeIntervalSince(last) < 30 { return false }
            state.lastLaunch = .now
            return true
        }
        if shouldLaunch {
            log("Opening Custodian in the background…")
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            open.arguments = ["-g", appURL.path]
            try? open.run()
            open.waitUntilExit()
        }
        if waitForPort(client, seconds: 20) { return nil }
        return isAppRunning ? .accessOff : .notRunning
    }

    private func waitForPort(_ client: AssistantPortClient, seconds: TimeInterval) -> Bool {
        let deadline = Date.now.addingTimeInterval(seconds)
        while Date.now < deadline {
            if client.isReachable { return true }
            Thread.sleep(forTimeInterval: 0.25)
        }
        return client.isReachable
    }

    // MARK: Files

    /// A file `path` in attach_file, file_correspondence, plan_import or
    /// import_requests, and each `files[].path` in plan_import and
    /// bulk_attach: the file's contents instead, which the sandboxed app can
    /// accept. Nil leaves the message as it was (any problem is then
    /// reported by the app).
    private func inliningFiles(in object: [String: Any]?) -> Data? {
        guard var object, object["method"] as? String == "tools/call",
              var params = object["params"] as? [String: Any],
              let name = params["name"] as? String,
              var arguments = params["arguments"] as? [String: Any] else { return nil }
        var changed = false
        if let path = arguments["path"] as? String,
           ["attach_file", "file_correspondence", "plan_import", "import_requests"].contains(name),
           let file = contents(ofFileAt: path) {
            arguments["path"] = nil
            if name == "file_correspondence" {
                arguments["raw_message"] = String(data: file.data, encoding: .utf8) ?? String(decoding: file.data, as: UTF8.self)
            } else {
                arguments["content_base64"] = file.data.base64EncodedString()
                arguments["file_name"] = file.name
            }
            changed = true
        }
        if ["plan_import", "bulk_attach"].contains(name), let files = arguments["files"] as? [Any] {
            arguments["files"] = files.map { entry -> Any in
                guard let entry = entry as? [String: Any], let path = entry["path"] as? String,
                      let file = contents(ofFileAt: path) else { return entry }
                changed = true
                return ["content_base64": file.data.base64EncodedString(), "file_name": file.name]
            }
        }
        guard changed else { return nil }
        params["arguments"] = arguments
        object["params"] = params
        return try? JSONSerialization.data(withJSONObject: object)
    }

    private func contents(ofFileAt path: String) -> (data: Data, name: String)? {
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= Self.maximumFileBytes,
              let data = try? Data(contentsOf: url) else { return nil }
        return (data, url.lastPathComponent)
    }

    // MARK: Answering without the app

    /// What the assistant gets when Custodian can't answer: enough to
    /// connect, and every call explains what the user needs to do.
    private func localAnswer(method: String, id: Any, params: [String: Any]?, reason: Unavailable) -> Data {
        switch method {
        case "initialize":
            let requested = params?["protocolVersion"] as? String ?? ""
            let supported = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
            return response(id: id, result: [
                "protocolVersion": supported.contains(requested) ? requested : supported[0],
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "custodian", "title": "Custodian", "version": "unavailable"],
                "instructions": reason.explanation,
            ])
        case "ping":
            return response(id: id, result: [:])
        case "tools/list":
            return response(id: id, result: ["tools": []])
        case "resources/list":
            return response(id: id, result: ["resources": []])
        case "resources/templates/list":
            return response(id: id, result: ["resourceTemplates": []])
        case "prompts/list":
            return response(id: id, result: ["prompts": []])
        case "tools/call":
            return response(id: id, result: [
                "content": [["type": "text", "text": reason.explanation]],
                "isError": true,
            ])
        default:
            return response(id: id, error: (-32603, reason.explanation))
        }
    }

    private func response(id: Any, result: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, "result": result])) ?? Data()
    }

    private func response(id: Any, error: (code: Int, message: String)) -> Data {
        let body: [String: Any] = ["jsonrpc": "2.0", "id": id, "error": ["code": error.code, "message": error.message]]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    // MARK: Output

    private func write(_ message: Data) {
        guard !message.isEmpty else { return }
        output.sync {
            FileHandle.standardOutput.write(message)
            FileHandle.standardOutput.write(Data("\n".utf8))
        }
    }

    /// Waits for every reply to be written.
    func flush() {
        output.sync {}
    }

    private func log(_ text: String) {
        FileHandle.standardError.write(Data("custodian-mcp: \(text)\n".utf8))
    }
}
