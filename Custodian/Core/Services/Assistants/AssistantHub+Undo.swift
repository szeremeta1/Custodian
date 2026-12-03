//
//  AssistantHub+Undo.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Taking back an assistant's change. Undo is precise rather than
//  all-or-nothing: it puts back the fields the change set, removes what
//  it added and brings back what it removed (files included), and leaves
//  everything else as it is now. So it still works after later,
//  unrelated changes, and is refused only when something since depends
//  on it:
//
//  - a field the change set holds a different value now (a later edit
//    would be overwritten);
//  - a record the change added was edited, used or removed since;
//  - a later change still in effect involved a record this one created.
//

import Foundation
import SwiftData

extension AssistantHub {
    /// Whether `entry` can still be undone, or why not.
    func undoBlocker(for entry: AssistantActivityEntry) -> String? {
        guard entry.isUndoable else { return "This entry made no change that can be undone." }
        if let batchID = entry.importBatchID {
            guard let toolbox else { return "Custodian is shutting down." }
            return toolbox.importUndoBlocker(batchID)
        }
        if let dependent = laterDependent(on: entry) {
            return "A later change depends on it: “\(dependent.summary)”. Undo that one first."
        }
        if let before = entry.before, let after = entry.after {
            guard let request = request(uid: after.uid) else { return "The request is gone." }
            let now = RequestSnapshot(request)
            if !entry.createdRequest {
                for field in before.fieldsDiffering(from: after).sorted() where !now.holds(field, as: after) {
                    let name = AssistantChange(field: field, before: "", after: "").displayField
                    return "\(name) has changed since; undoing would overwrite that later change."
                }
            }
            let present = now.childIDs
            if !before.childIDsAdded(in: after).isSubset(of: present) {
                return "Something this change added has been removed since."
            }
        }
        if let effects = entry.effects {
            let restorer = AssistantRowRestorer(context: context)
            for edit in effects.edits {
                guard let row = restorer.find(id: edit.id) else {
                    return "The \(edit.kind) it changed is gone."
                }
                guard row.rowFields[edit.field] == edit.after else {
                    return "The \(edit.kind)'s \(edit.field.replacingOccurrences(of: "_", with: " ")) has changed since; undoing would overwrite that."
                }
            }
            for id in effects.created where restorer.find(id: id) == nil {
                return "The \(AssistantRowRestorer.kind(ofID: id)) it added is gone."
            }
            for removed in effects.removed {
                if let held = removed.heldPath, !workflow.attachmentStore.isHeld(held) {
                    return "The file it removed is no longer kept (removed files are kept for 90 days)."
                }
            }
            for setting in effects.settings where toolbox?.settingValue(setting.id) != setting.after {
                return "The setting \(setting.id.replacingOccurrences(of: "_", with: " ")) has changed since."
            }
        }
        return nil
    }

    /// The newest change made after `entry`, still in effect, that
    /// involves a record `entry` created, or nil.
    func laterDependent(on entry: AssistantActivityEntry) -> AssistantActivityEntry? {
        let created = entry.createdIDs
        guard !created.isEmpty else { return nil }
        for later in log.entries {
            guard later.id != entry.id else { break }
            guard later.isWrite, later.outcome == .succeeded, later.undoneAt == nil else { continue }
            if !later.involvedIDs.isDisjoint(with: created) { return later }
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

    func performUndo(of entry: AssistantActivityEntry) async throws {
        if let batchID = entry.importBatchID {
            guard let toolbox else { throw AssistantToolError(code: "failed", message: "Custodian is shutting down.") }
            try await toolbox.revertImport(batchID)
            return
        }
        if let after = entry.after {
            guard let request = request(uid: after.uid) else {
                throw AssistantToolError.notFound("The request is gone.")
            }
            if entry.createdRequest {
                await workflow.delete(request, context: context)
            } else if let before = entry.before {
                await workflow.restore(request, to: before, removingRowsAddedBy: after, context: context)
            }
        }
        guard let effects = entry.effects else { return }
        let restorer = AssistantRowRestorer(context: context)
        for edit in effects.edits.reversed() {
            restorer.find(id: edit.id)?.apply(.single(edit.field, edit.before))
        }
        for id in effects.created.reversed() {
            guard let row = restorer.find(id: id) else { continue }
            context.delete(row)
        }
        for removed in effects.removed.reversed() {
            guard let row = restorer.recreate(removed) else { continue }
            if let held = removed.heldPath {
                let path = removed.fields.string("relative_path")
                _ = await workflow.attachmentStore.bringBack(heldPath: held, to: path)
            }
            if let request = removed.requestUID.flatMap(restorer.request(uid:)) {
                request.updatedAt = .now
            }
            _ = row
        }
        for setting in effects.settings.reversed() {
            try toolbox?.restoreSetting(setting.id, to: setting.before ?? "")
        }
        try? context.save()
        context.undoManager?.removeAllActions()
        workflow.statusCatalog.load(from: context)
        workflow.rescheduleNotifications(context: context)
    }

    func prepareUndo(arguments: JSONValue, policy: AssistantAccessPolicy) throws -> AssistantPreparedChange {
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
        // Undoing a creation removes the request: assistants never delete
        // requests, so only the user can, from the Activity window.
        // Archiving it (archive_request) is the assistant's way to set it
        // aside.
        if entry.createdRequest {
            throw AssistantToolError(
                code: "cannot_undo",
                message: "Assistants can't remove a request. Ask the user to undo it in Custodian → Window → Assistant Activity, or archive it with archive_request."
            )
        }
        let request = entry.after.flatMap { request(uid: $0.uid) }
        if let request, !policy.allowsWorkspace(id: request.workspace?.assistantID) {
            throw AssistantToolError.outOfScope("That request is outside the workspaces assistants may use.")
        }
        if entry.after != nil, request == nil {
            throw AssistantToolError.notFound("The request is gone.")
        }
        // Changes to the library outside requests (agencies, statuses,
        // settings) need access to every workspace, as they did to make.
        if entry.after == nil, policy.allowedWorkspaceIDs != nil {
            throw AssistantToolError.outOfScope("Undoing this needs access to every workspace.")
        }
        let preview = entry.changes.map { AssistantChange(field: $0.field, before: $0.after, after: $0.before) }
        let uid = entry.after?.uid
        return AssistantPreparedChange(
            request: request,
            summary: "Undo: \(entry.summary)",
            preview: preview,
            perform: { [weak self] in
                guard let self else { throw AssistantToolError(code: "failed", message: "Custodian is shutting down.") }
                try await self.undo(id)
                return (["undone": .string(id.uuidString)], uid.flatMap { self.request(uid: $0) })
            }
        )
    }

    func request(uid: UUID) -> RecordsRequest? {
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}

extension RequestSnapshot {
    /// Assistant ids of every child row.
    var childIDs: Set<String> {
        var ids: Set<String> = []
        for (kind, rows) in children {
            let prefix = Self.childPrefixes[kind] ?? kind
            ids.formUnion(rows.map { AssistantModelID.id(prefix: prefix, for: $0) })
        }
        return ids
    }

    /// Whether `field` has the same value here as in `other`.
    func holds(_ field: String, as other: RequestSnapshot) -> Bool {
        switch field {
        case "workspace": workspace == other.workspace
        case "agency": agency == other.agency
        case "batch": batch == other.batch
        case "tags": tags == other.tags
        default: strings[field] == other.strings[field] && dates[field] == other.dates[field] && bools[field] == other.bools[field]
        }
    }
}
