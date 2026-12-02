//
//  ModelContext+Undo.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Edit → Undo covers what the user did, and only that. Work the app does
//  on its own (text recognition, bookmark refreshes) is saved without an
//  undo entry, and steps whose effects live outside the store (copying or
//  deleting files, bulk imports, register syncs) end the undo history so
//  ⌘Z can never bring back a request whose files are gone.
//

import Foundation
import SwiftData

extension ModelContext {
    /// Makes and saves changes that never appear on the Undo menu.
    func saveWithoutUndo(_ changes: () -> Void = {}) {
        guard let undoManager else {
            changes()
            TimelineSealer.sealPending(in: self)
            try? save()
            return
        }
        undoManager.disableUndoRegistration()
        defer { undoManager.enableUndoRegistration() }
        changes()
        TimelineSealer.sealPending(in: self)
        try? save()
    }

    /// Saves a step the user can undo, so that undoing it takes back only
    /// what the step changed.
    ///
    /// SwiftData restores a record's to-many lists on Undo from its own
    /// copy of them. A row that joins a list from the other side
    /// (`event.request = request`, how the workflow adds timeline entries,
    /// notes, fees and the rest), followed by a save inside the open undo
    /// group, leaves that copy stale, and so does any fetch of the record
    /// later in the step. Undo then writes the stale list back as empty and
    /// detaches every earlier row: undoing one status change wiped the
    /// request's whole timeline. Reading each list brings the copy up to
    /// date, but only a read right before Undo is sure to come after every
    /// fetch, so the records this step touched are re-read when the undo
    /// manager announces an Undo or Redo.
    func saveForUndo() throws {
        // New timeline entries are sealed inside the step that wrote them,
        // so undoing the step takes the seal back with the entry.
        TimelineSealer.sealPending(in: self)
        guard let undoManager, undoManager.isUndoRegistrationEnabled else {
            try save()
            return
        }
        // Collected before saving, while deletions are still marked.
        let owners = listOwners(among: insertedModelsArray + changedModelsArray)
        try save()
        UndoListRefresher.track(owners, in: self, undoManager: undoManager)
    }

    /// The records among `models` that own to-many lists. A row joining a
    /// list marks the list's owner as changed too, so the owners are here.
    private func listOwners(among models: [any PersistentModel]) -> [any PersistentModel] {
        let entities = container.schema.entitiesByName
        return models.filter { model in
            !model.isDeleted
                && entities[model.persistentModelID.entityName]?.relationships
                    .contains { !$0.isToOneRelationship } == true
        }
    }

    /// Reads every to-many list of the given records, using the schema's
    /// key paths. Records deleted since are skipped.
    fileprivate func readLists(of owners: [any PersistentModel]) {
        let entities = container.schema.entitiesByName
        for owner in owners where owner.modelContext === self && !owner.isDeleted {
            for relationship in entities[owner.persistentModelID.entityName]?.relationships ?? []
            where !relationship.isToOneRelationship {
                if let keyPath = relationship.keypath {
                    _ = owner[keyPath: keyPath]
                }
            }
        }
    }

    /// Ends the undo history after a step that can't be reversed in the
    /// store alone. The step's own changes register first, so nothing from
    /// it is left behind to undo afterwards.
    func clearUndoHistory() {
        guard let undoManager else { return }
        processPendingChanges()
        undoManager.removeAllActions()
    }
}

/// Re-reads the lists of records touched by undoable saves just before
/// their undo manager replays a step (see `saveForUndo`). The undo stack
/// itself is left alone: SwiftData keeps its own bookkeeping there, and an
/// extra action in a step's group trips it when a later save deletes.
@MainActor
private final class UndoListRefresher {
    private static var refreshers: [ObjectIdentifier: UndoListRefresher] = [:]

    private weak var context: ModelContext?
    private weak var undoManager: UndoManager?
    private var owners: [PersistentIdentifier: any PersistentModel] = [:]
    private var observers: [any NSObjectProtocol] = []

    private init(context: ModelContext, undoManager: UndoManager) {
        self.context = context
        self.undoManager = undoManager
        for name in [Notification.Name.NSUndoManagerWillUndoChange, .NSUndoManagerWillRedoChange] {
            observers.append(NotificationCenter.default.addObserver(
                forName: name, object: undoManager, queue: nil
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        }
    }

    isolated deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    static func track(_ models: [any PersistentModel], in context: ModelContext, undoManager: UndoManager) {
        let key = ObjectIdentifier(undoManager)
        let refresher: UndoListRefresher
        if let existing = refreshers[key], existing.undoManager === undoManager, existing.context === context {
            refresher = existing
        } else {
            refresher = UndoListRefresher(context: context, undoManager: undoManager)
            refreshers[key] = refresher
            // Drop refreshers whose undo manager or context has gone away.
            refreshers = refreshers.filter { $0.value.undoManager != nil && $0.value.context != nil }
        }
        // With nothing left to undo or redo, earlier records can't be
        // replayed any more.
        if !undoManager.canUndo, !undoManager.canRedo {
            refresher.owners.removeAll()
        }
        for model in models {
            refresher.owners[model.persistentModelID] = model
        }
    }

    private func refresh() {
        guard let context else { return }
        context.readLists(of: Array(owners.values))
    }
}
