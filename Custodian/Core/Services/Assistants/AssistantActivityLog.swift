//
//  AssistantActivityLog.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The audit trail of everything assistants did: every call, who made it
//  (the name the assistant's app gives itself), what it asked for, what
//  changed (before → after) and how it ended. Changes keep the request's
//  before and after snapshots, which is what makes one-click Undo
//  possible. Kept as a JSON file in Custodian's own container, outside
//  the library: it records the library's history rather than being part
//  of it, so backups and the schema are untouched.
//

import Foundation
import OSLog

struct AssistantActivityEntry: Codable, Identifiable, Equatable {
    enum Outcome: String, Codable, Sendable {
        case succeeded
        /// Not allowed: access mode, workspace scope, rate limit, or locked.
        case refused
        /// The arguments didn't hold up, or the work failed.
        case failed
        /// The user said no, or didn't answer in time.
        case declined
        /// `expected_version` no longer matched.
        case conflict

        var displayName: String {
            switch self {
            case .succeeded: "Done"
            case .refused: "Not Allowed"
            case .failed: "Failed"
            case .declined: "Declined"
            case .conflict: "Out of Date"
            }
        }
    }

    var id = UUID()
    var date = Date.now
    var clientName: String
    var clientVersion: String
    var tool: String
    var isWrite: Bool
    /// The arguments as JSON (file contents left out).
    var arguments: String
    /// One sentence for people: "Recorded a response on “Dispatch logs”".
    var summary: String
    var requestUID: UUID?
    var requestTitle: String?
    var changes: [AssistantChange] = []
    var outcome: Outcome
    var message: String = ""
    var idempotencyKey: String?
    /// The result sent back, kept for changes so a retry with the same
    /// idempotency key gets the same answer without changing anything.
    var result: String?
    /// The request before and after the change: what Undo needs.
    var before: RequestSnapshot?
    var after: RequestSnapshot?
    var createdRequest = false
    /// For an import: its batch, which Undo reverts as a whole.
    var importBatchID: UUID?
    var undoneAt: Date?
    /// What the change did beyond the request's own fields: records
    /// edited, added or removed elsewhere (with what Undo needs to bring
    /// removed ones back) and settings changed. Absent in older logs.
    var effects: AssistantChangeEffects?

    /// Whether Undo applies: a change that went through, not undone yet.
    var isUndoable: Bool {
        isWrite && outcome == .succeeded && undoneAt == nil
            && (after != nil || importBatchID != nil || !(effects?.isEmpty ?? true))
    }

    /// Ids of the records this change brought into being: rows it added
    /// to the request, records it created elsewhere, and the request
    /// itself when it created one.
    var createdIDs: Set<String> {
        var ids = Set(effects?.created ?? [])
        if let before, let after { ids.formUnion(before.childIDsAdded(in: after)) }
        if createdRequest, let uid = after?.uid { ids.insert(uid.uuidString) }
        return ids
    }

    /// Ids of every record this change involved, including the request.
    var involvedIDs: Set<String> {
        var ids = effects?.involvedIDs ?? []
        ids.formUnion(createdIDs)
        if let uid = requestUID { ids.insert(uid.uuidString) }
        if let before, let after { ids.formUnion(after.childIDsAdded(in: before)) }
        return ids
    }
}

@MainActor
@Observable
final class AssistantActivityLog {
    /// Newest first.
    private(set) var entries: [AssistantActivityEntry] = []

    /// The most entries kept; older ones fall off the end.
    static let capacity = 2000

    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Assistants")

    /// Pass nil to keep the log in memory only (tests, previews).
    init(fileURL: URL?) {
        self.fileURL = fileURL
        guard let fileURL, let data = try? Data(contentsOf: fileURL) else { return }
        do {
            entries = try JSONDecoder().decode([AssistantActivityEntry].self, from: data)
        } catch {
            logger.error("Assistant activity log unreadable; starting a new one: \(error)")
        }
    }

    /// `Application Support/Assistants/Activity.json` in the app container.
    static func defaultFileURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appending(path: "Assistants", directoryHint: .isDirectory)
            .appending(path: "Activity.json")
    }

    func append(_ entry: AssistantActivityEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity {
            entries.removeLast(entries.count - Self.capacity)
        }
        scheduleSave()
    }

    func update(_ entry: AssistantActivityEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index] = entry
        scheduleSave()
    }

    func entry(id: UUID) -> AssistantActivityEntry? {
        entries.first { $0.id == id }
    }

    /// The change already made under this idempotency key, if any.
    func completedChange(idempotencyKey: String, tool: String) -> AssistantActivityEntry? {
        entries.first {
            $0.idempotencyKey == idempotencyKey && $0.tool == tool && $0.isWrite && $0.outcome == .succeeded
        }
    }

    /// Changes made in the last `interval`, for the rate limit.
    func writeCount(since date: Date) -> Int {
        writes(since: date, excluding: []).count
    }

    /// Changes made since `date` that count toward the rate limit.
    func writes(since date: Date, excluding tools: Set<String>) -> [AssistantActivityEntry] {
        entries.prefix { $0.date >= date }.filter { $0.isWrite && $0.outcome != .refused && !tools.contains($0.tool) }
    }

    func removeAll() {
        entries.removeAll()
        scheduleSave()
    }

    /// The whole log as readable JSON, for File → Export.
    func exportData() -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let readable = entries.map(ExportedEntry.init)
        return (try? encoder.encode(readable)) ?? Data("[]".utf8)
    }

    /// Writes now rather than on the next turn; for quitting and tests.
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        write()
    }

    // MARK: Persistence

    private func scheduleSave() {
        guard fileURL != nil else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            self?.write()
        }
    }

    private func write() {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: fileURL, options: .atomic)
        } catch {
            logger.error("Couldn't save the assistant activity log: \(error)")
        }
    }
}

/// An entry as exported: what happened, without the snapshots' internals.
private nonisolated struct ExportedEntry: Encodable {
    var id: UUID
    var date: Date
    var assistant: String
    var tool: String
    var isChange: Bool
    var arguments: String
    var summary: String
    var request: String?
    var requestID: String?
    var changes: [AssistantChange]
    var outcome: String
    var message: String
    var undoneAt: Date?

    @MainActor
    init(_ entry: AssistantActivityEntry) {
        id = entry.id
        date = entry.date
        assistant = [entry.clientName, entry.clientVersion].filter { !$0.isEmpty }.joined(separator: " ")
        tool = entry.tool
        isChange = entry.isWrite
        arguments = entry.arguments
        summary = entry.summary
        request = entry.requestTitle
        requestID = entry.requestUID?.uuidString
        changes = entry.changes
        outcome = entry.outcome.rawValue
        message = entry.message
        undoneAt = entry.undoneAt
    }
}
