//
//  AssistantHub.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The one gate every assistant call passes. The Assistants feature
//  (`AssistantToolbox`) knows what each tool does; the hub decides whether
//  it may, and keeps the record:
//
//  - access: off → nothing; read only → no changes; locked → nothing;
//  - changes: idempotency keys (a retry never changes anything twice),
//    `expected_version` (a change made against stale data is refused), a
//    rate limit, the user's approval when they asked to approve changes,
//    then before/after snapshots for the Activity log and Undo;
//  - every call, allowed or not, lands in the Activity log.
//
//  It also owns the transport (the MCP server and the port the helper
//  talks to) and opens or withdraws the port as access is turned on or off.
//

import Foundation
import SwiftData

nonisolated enum AssistantToolKind: Sendable {
    case read
    case write
}

/// A failure a tool reports to the assistant: a stable code, and a
/// message written for the assistant to act on or relay.
nonisolated struct AssistantToolError: Error, Sendable {
    var code: String
    var message: String
    var details: JSONValue = .null

    static func invalid(_ message: String, details: JSONValue = .null) -> AssistantToolError {
        AssistantToolError(code: "invalid_arguments", message: message, details: details)
    }

    static func notFound(_ message: String) -> AssistantToolError {
        AssistantToolError(code: "not_found", message: message)
    }

    static func outOfScope(_ message: String) -> AssistantToolError {
        AssistantToolError(code: "not_allowed", message: message)
    }
}

/// What a read tool hands back.
struct AssistantReadOutcome {
    var result: JSONValue
    /// For the Activity log: "Searched requests for “bodycam” (12 found)".
    var summary: String
    var request: RecordsRequest?
}

/// A change, validated and described but not yet made.
struct AssistantPreparedChange {
    /// The request it changes; nil when it creates one.
    var request: RecordsRequest?
    /// "Record a response on “Dispatch logs”".
    var summary: String
    /// What will change, for the approval panel.
    var preview: [AssistantChange]
    /// True for an import: the result's `import_id` names the batch, and
    /// Undo reverts the whole batch rather than restoring one request.
    var importsBatch = false
    /// Makes the change through the services and returns the result for
    /// the assistant and the request it changed or created.
    var perform: @MainActor () async throws -> (result: JSONValue, request: RecordsRequest?)
}

/// What the user sees when an assistant asks to change something.
struct AssistantApprovalRequest: Identifiable {
    let id = UUID()
    var client: AssistantClientInfo
    var summary: String
    var requestTitle: String?
    var changes: [AssistantChange]
    /// Unanswered by then counts as no.
    var deadline: Date
}

@MainActor
protocol AssistantChangeApprover: AnyObject {
    /// Asks the user; true to allow. Must answer by `request.deadline`.
    func approve(_ request: AssistantApprovalRequest) async -> Bool
}

/// The Assistants feature's side: the tools themselves.
@MainActor
protocol AssistantToolbox: AnyObject {
    var toolDefinitions: [JSONValue] { get }
    func kind(ofTool name: String) -> AssistantToolKind?
    func read(_ name: String, arguments: JSONValue, policy: AssistantAccessPolicy) async throws -> AssistantReadOutcome
    func prepareChange(_ name: String, arguments: JSONValue, policy: AssistantAccessPolicy) throws -> AssistantPreparedChange
    /// Why an import can't be taken back (gone, already reverted), or nil.
    func importUndoBlocker(_ batchID: UUID) -> String?
    func revertImport(_ batchID: UUID) async throws

    var resourceTemplates: [JSONValue] { get }
    func listResources(cursor: String?, policy: AssistantAccessPolicy) -> (resources: [JSONValue], nextCursor: String?)
    func readResource(uri: String, policy: AssistantAccessPolicy) -> [JSONValue]?
    var promptDefinitions: [JSONValue] { get }
    func prompt(name: String, arguments: [String: String]) -> JSONValue?
    var instructions: String { get }
}

@MainActor
@Observable
final class AssistantHub {
    let log: AssistantActivityLog

    /// Asks the user about changes in "approve changes" mode. Installed by
    /// the app; with none, such changes are declined.
    @ObservationIgnored var approver: (any AssistantChangeApprover)?
    @ObservationIgnored private(set) weak var toolbox: (any AssistantToolbox)?

    /// Whether the port is open for assistants right now.
    private(set) var isListening = false
    /// Why the port couldn't open, when it couldn't.
    private(set) var listenerProblem: String?

    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let appLock: AppLockService
    @ObservationIgnored private let workflow: RequestWorkflowService
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private var server: MCPServer?
    @ObservationIgnored private var listener: AssistantPortListener?
    @ObservationIgnored private let portName: String?
    @ObservationIgnored private let serverVersion: String

    /// The most changes accepted per minute, from all assistants together.
    static let writesPerMinute = 60
    /// How long a change waits for the user's approval.
    static let approvalTimeout: TimeInterval = 120

    init(
        settings: AppSettings,
        appLock: AppLockService,
        workflow: RequestWorkflowService,
        context: ModelContext,
        log: AssistantActivityLog,
        portName: String?,
        serverVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    ) {
        self.settings = settings
        self.appLock = appLock
        self.workflow = workflow
        self.context = context
        self.log = log
        self.portName = portName
        self.serverVersion = serverVersion
    }

    /// The port name the app's App Group allows, from Info.plist.
    static func livePortName(bundle: Bundle = .main) -> String? {
        guard let group = bundle.object(forInfoDictionaryKey: AssistantWire.appGroupInfoKey) as? String,
              !group.isEmpty, !group.hasPrefix("$(") else { return nil }
        return AssistantWire.portName(appGroup: group)
    }

    /// Connects the tools. Called once, by the app, before anything listens.
    func install(toolbox: any AssistantToolbox) {
        self.toolbox = toolbox
        server = MCPServer(provider: self, serverVersion: serverVersion)
    }

    /// Answers one MCP message from a helper session.
    func handle(_ message: Data, session: UUID) async -> Data? {
        guard let server else { return nil }
        return await server.handle(message, session: session)
    }

    // MARK: Listening

    /// Opens the port while access is on and withdraws it when it's off.
    /// Call at launch and whenever the setting changes.
    func refreshListener() {
        let wanted = settings.assistantAccessEnabled && toolbox != nil
        if wanted, listener == nil, let portName {
            let listener = AssistantPortListener(portName: portName) { [weak self] message, session in
                await self?.handle(message, session: session)
            }
            if listener.start() {
                self.listener = listener
                listenerProblem = nil
            } else {
                listenerProblem = "Another copy of Custodian is already serving assistants, or this copy was built without its App Group."
            }
        } else if !wanted {
            listener?.stop()
            listener = nil
            listenerProblem = nil
        }
        isListening = listener?.isListening ?? false
    }

    // MARK: Calling tools

    func callTool(name: String, arguments: JSONValue, client: AssistantClientInfo) async -> AssistantToolResult {
        let policy = settings.assistantAccessPolicy
        let kind: AssistantToolKind? = name == Self.undoToolName ? .write : toolbox?.kind(ofTool: name)
        var entry = AssistantActivityEntry(
            clientName: client.name,
            clientVersion: client.version,
            tool: name,
            isWrite: kind == .write,
            arguments: Self.loggableArguments(arguments),
            // Until the tool describes what it did: its title, so a refusal
            // reads "Get a request", not "get_request".
            summary: toolDefinitions.first { $0["name"]?.stringValue == name }?["title"]?.stringValue ?? name,
            outcome: .failed,
            idempotencyKey: arguments["idempotency_key"]?.stringValue
        )

        func finish(_ result: AssistantToolResult, _ outcome: AssistantActivityEntry.Outcome, message: String = "") -> AssistantToolResult {
            entry.outcome = outcome
            entry.message = message
            log.append(entry)
            return result
        }
        func refuse(_ error: AssistantToolError, _ outcome: AssistantActivityEntry.Outcome = .refused) -> AssistantToolResult {
            finish(.failure(error.message, code: error.code, details: error.details), outcome, message: error.message)
        }

        guard let toolbox, let kind else {
            return refuse(.notFound("Custodian has no tool named \(name). Call tools/list to see what it offers."), .failed)
        }
        guard policy.isEnabled else {
            return refuse(AssistantToolError(code: "access_off", message: "Assistant access is turned off in Custodian. Ask the user to turn it on in Custodian → Settings → Assistants."))
        }
        guard !appLock.isLocked else {
            return refuse(AssistantToolError(code: "locked", message: "Custodian is locked. Ask the user to unlock it, then try again."))
        }

        guard kind == .write else {
            do {
                let outcome = try await toolbox.read(name, arguments: arguments, policy: policy)
                entry.summary = outcome.summary
                entry.requestUID = outcome.request?.uid
                entry.requestTitle = outcome.request?.displayTitle
                return finish(.success(outcome.result), .succeeded)
            } catch let error as AssistantToolError {
                return refuse(error, error.code == "not_allowed" ? .refused : .failed)
            } catch {
                return refuse(AssistantToolError(code: "failed", message: error.localizedDescription), .failed)
            }
        }

        // Changes from here on.
        guard policy.mode.allowsWrites else {
            return refuse(AssistantToolError(code: "read_only", message: "Custodian lets assistants read but not change anything. Ask the user to choose “Read and Make Changes” in Custodian → Settings → Assistants."))
        }
        if let key = entry.idempotencyKey, let done = log.completedChange(idempotencyKey: key, tool: name),
           let result = done.result, let replay = try? JSONValue.decode(Data(result.utf8)) {
            entry.summary = done.summary + " (repeat; nothing changed)"
            entry.requestUID = done.requestUID
            entry.requestTitle = done.requestTitle
            var replayed = replay.objectValue ?? [:]
            replayed["replayed"] = true
            return finish(.success(.object(replayed)), .succeeded)
        }
        if log.writeCount(since: .now.addingTimeInterval(-60)) >= Self.writesPerMinute {
            return refuse(AssistantToolError(code: "rate_limited", message: "Too many changes: Custodian accepts \(Self.writesPerMinute) a minute. Wait a minute and try again."))
        }

        let prepared: AssistantPreparedChange
        do {
            prepared = name == Self.undoToolName
                ? try prepareUndo(arguments: arguments, policy: policy)
                : try toolbox.prepareChange(name, arguments: arguments, policy: policy)
        } catch let error as AssistantToolError {
            return refuse(error, error.code == "not_allowed" ? .refused : (error.code == "version_conflict" ? .conflict : .failed))
        } catch {
            return refuse(AssistantToolError(code: "failed", message: error.localizedDescription), .failed)
        }
        entry.summary = prepared.summary
        entry.requestUID = prepared.request?.uid
        entry.requestTitle = prepared.request?.displayTitle

        if let conflict = versionConflict(prepared.request, arguments) {
            return refuse(conflict, .conflict)
        }

        if policy.mode == .confirmWrites {
            let approval = AssistantApprovalRequest(
                client: client,
                summary: prepared.summary,
                requestTitle: prepared.request?.displayTitle,
                changes: prepared.preview,
                deadline: .now.addingTimeInterval(Self.approvalTimeout)
            )
            let allowed = await approver?.approve(approval) ?? false
            guard allowed else {
                return refuse(AssistantToolError(code: "declined", message: "The user didn't allow this change (or didn't answer in time). Nothing was changed."), .declined)
            }
            // The user may have edited the request while deciding.
            if let request = prepared.request, request.isDeleted || request.modelContext == nil {
                return refuse(.notFound("The request was deleted while waiting for approval."), .failed)
            }
            if let conflict = versionConflict(prepared.request, arguments) {
                return refuse(conflict, .conflict)
            }
        }

        let before = prepared.request.map(RequestSnapshot.init)
        do {
            let (result, request) = try await prepared.perform()
            let after = request.map(RequestSnapshot.init)
            // An undo can't itself be undone: the rows it removed are gone.
            if name != Self.undoToolName {
                entry.before = before
                entry.after = after
                entry.createdRequest = before == nil && after != nil
                if prepared.importsBatch {
                    entry.importBatchID = result["import_id"]?.stringValue.flatMap(UUID.init(uuidString:))
                }
            }
            entry.changes = name == Self.undoToolName ? prepared.preview : RequestSnapshot.changes(from: before, to: after)
            entry.requestUID = request?.uid ?? entry.requestUID
            entry.requestTitle = request?.displayTitle ?? entry.requestTitle
            var object = result.objectValue ?? ["result": result]
            object["activity_id"] = .string(entry.id.uuidString)
            if let after { object["request_version"] = .string(after.version) }
            if name != Self.undoToolName {
                object["undo"] = "The user can undo this in Custodian's Assistant Activity window, or call undo_change with this activity_id."
            }
            let final = JSONValue.object(object)
            entry.result = String(decoding: final.encoded(), as: UTF8.self)
            return finish(.success(final), .succeeded)
        } catch let error as AssistantToolError {
            return refuse(error, .failed)
        } catch {
            return refuse(AssistantToolError(code: "failed", message: error.localizedDescription), .failed)
        }
    }

    private func versionConflict(_ request: RecordsRequest?, _ arguments: JSONValue) -> AssistantToolError? {
        guard let expected = arguments["expected_version"]?.stringValue, !expected.isEmpty, let request else { return nil }
        let current = RequestSnapshot(request).version
        guard current != expected else { return nil }
        return AssistantToolError(
            code: "version_conflict",
            message: "The request changed since you read it (expected \(expected), now \(current)). Read it again with get_request and retry if the change still makes sense.",
            details: ["current_version": .string(current)]
        )
    }

    /// Arguments as logged: inlined file contents are replaced by their size.
    private static func loggableArguments(_ arguments: JSONValue) -> String {
        guard var object = arguments.objectValue else { return arguments.text() }
        for key in ["content_base64", "raw_message"] {
            if let value = object[key]?.stringValue {
                object[key] = .string("(\(value.count) characters left out)")
            }
        }
        return JSONValue.object(object).text()
    }

    // MARK: Undo

    static let undoToolName = "undo_change"

    /// Whether `entry` can still be undone, or why not.
    func undoBlocker(for entry: AssistantActivityEntry) -> String? {
        if entry.isUndoable, let batchID = entry.importBatchID {
            guard let toolbox else { return "Custodian is shutting down." }
            return toolbox.importUndoBlocker(batchID)
        }
        guard entry.isUndoable, let after = entry.after else { return "This entry made no change that can be undone." }
        guard let request = request(uid: after.uid) else { return "The request is gone." }
        guard RequestSnapshot(request).version == after.version else {
            return "The request has changed since; undoing would overwrite those later changes."
        }
        return nil
    }

    /// Undoes an assistant's change, from the Activity log.
    func undo(_ entryID: UUID) async throws {
        guard let entry = log.entry(id: entryID) else { throw AssistantToolError.notFound("No such activity entry.") }
        if let blocker = undoBlocker(for: entry) {
            throw AssistantToolError(code: "cannot_undo", message: blocker)
        }
        try await performUndo(of: entry)
        var undone = entry
        undone.undoneAt = .now
        log.update(undone)
    }

    private func performUndo(of entry: AssistantActivityEntry) async throws {
        if let batchID = entry.importBatchID {
            guard let toolbox else { throw AssistantToolError(code: "failed", message: "Custodian is shutting down.") }
            try await toolbox.revertImport(batchID)
            return
        }
        guard let after = entry.after, let request = request(uid: after.uid) else {
            throw AssistantToolError.notFound("The request is gone.")
        }
        if entry.createdRequest {
            await workflow.delete(request, context: context)
        } else if let before = entry.before {
            await workflow.restore(request, to: before, removingRowsAddedBy: after, context: context)
        }
    }

    private func prepareUndo(arguments: JSONValue, policy: AssistantAccessPolicy) throws -> AssistantPreparedChange {
        guard let text = arguments["activity_id"]?.stringValue, let id = UUID(uuidString: text),
              let entry = log.entry(id: id) else {
            throw AssistantToolError.invalid("activity_id must be the activity_id a change returned.")
        }
        if let blocker = undoBlocker(for: entry) {
            throw AssistantToolError(code: "cannot_undo", message: blocker)
        }
        // Reverting an import removes what it added: only the user can.
        if entry.importBatchID != nil {
            throw AssistantToolError(
                code: "cannot_undo",
                message: "Assistants can't take back an import, because that removes requests and documents. Ask the user to undo it in Custodian → Window → Assistant Activity, or File → Import History."
            )
        }
        // Undoing a creation removes the request: assistants never delete,
        // so only the user can, from the Activity window. Archiving it
        // (archive_request) is the assistant's way to set it aside.
        if entry.createdRequest {
            throw AssistantToolError(
                code: "cannot_undo",
                message: "Assistants can't remove a request. Ask the user to undo it in Custodian → Window → Assistant Activity, or archive it with archive_request."
            )
        }
        guard let after = entry.after, let request = request(uid: after.uid),
              policy.allowsWorkspace(id: request.workspace?.assistantID) else {
            throw AssistantToolError.outOfScope("That request is outside the workspaces assistants may use.")
        }
        let preview = entry.changes.map { AssistantChange(field: $0.field, before: $0.after, after: $0.before) }
        return AssistantPreparedChange(
            request: request,
            summary: "Undo: \(entry.summary)",
            preview: preview,
            perform: { [weak self] in
                guard let self else { throw AssistantToolError(code: "failed", message: "Custodian is shutting down.") }
                try await self.undo(id)
                let remaining = self.request(uid: after.uid)
                return (["undone": .string(id.uuidString)], remaining)
            }
        )
    }

    private func request(uid: UUID) -> RecordsRequest? {
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    static var undoToolDefinition: JSONValue {
        [
            "name": .string(undoToolName),
            "title": "Undo a change",
            "description": "Takes back one change an assistant made, using the activity_id that change returned. Refused if the request has been changed since (undoing would overwrite that), or if it was already undone.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "activity_id": ["type": "string", "description": "The activity_id returned by the change to undo."],
                ],
                "required": ["activity_id"],
                "additionalProperties": false,
            ],
            "annotations": ["readOnlyHint": false, "destructiveHint": true, "idempotentHint": false, "openWorldHint": false],
        ]
    }
}

// MARK: - MCP provider

extension AssistantHub: AssistantToolProvider {
    var toolDefinitions: [JSONValue] {
        (toolbox?.toolDefinitions ?? []) + [Self.undoToolDefinition]
    }

    var resourceTemplates: [JSONValue] { toolbox?.resourceTemplates ?? [] }

    func listResources(cursor: String?) -> (resources: [JSONValue], nextCursor: String?) {
        let policy = settings.assistantAccessPolicy
        guard policy.isEnabled, !appLock.isLocked, let toolbox else { return ([], nil) }
        return toolbox.listResources(cursor: cursor, policy: policy)
    }

    func readResource(uri: String) -> [JSONValue]? {
        let policy = settings.assistantAccessPolicy
        guard policy.isEnabled, !appLock.isLocked, let toolbox else { return nil }
        return toolbox.readResource(uri: uri, policy: policy)
    }

    var promptDefinitions: [JSONValue] { toolbox?.promptDefinitions ?? [] }

    func prompt(name: String, arguments: [String: String]) -> JSONValue? {
        toolbox?.prompt(name: name, arguments: arguments)
    }

    var instructions: String { toolbox?.instructions ?? "" }
}
