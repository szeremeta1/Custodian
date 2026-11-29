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
            try? save()
            return
        }
        undoManager.disableUndoRegistration()
        defer { undoManager.enableUndoRegistration() }
        changes()
        try? save()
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
