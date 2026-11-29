//
//  UndoTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Edit → Undo takes back the user's own changes, names them on the menu,
//  and never covers the app's background work or steps that deleted files.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
@Suite("Undo and redo")
struct UndoTests {
    private let environment: AppEnvironment
    private var context: ModelContext { environment.modelContainer.mainContext }
    /// Groups by event, as a window's undo manager does: a step's group
    /// opens with its first change and closes when the run loop turns.
    private let undoManager = UndoManager()

    init() {
        let store = UserDefaults(suiteName: "CustodianUndoTests-\(UUID().uuidString)") ?? .standard
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: store
        )
        environment.modelContainer.mainContext.undoManager = undoManager
    }

    /// Turns the run loop, which closes the current undo group as the end
    /// of a click does in the app.
    private func finishEvent() async {
        turnRunLoop()
        try? await Task.sleep(for: .milliseconds(20))
        turnRunLoop()
    }

    private nonisolated func turnRunLoop() {
        RunLoop.main.run(until: .now + 0.05)
    }

    private func makeRequest() async -> RecordsRequest {
        let request = environment.workflow.createRequest(title: "Body cameras", in: nil, agency: nil, context: context)
        await finishEvent()
        undoManager.removeAllActions()
        return request
    }

    @Test("Undo restores the previous status and drops its timeline entry; redo reapplies it")
    func undoStatusChange() async {
        let request = await makeRequest()
        let eventsBefore = request.eventList.count

        environment.workflow.changeStatus(request, to: BuiltInStatus.acknowledged.rawValue, context: context)
        await finishEvent()
        #expect(request.statusKey == BuiltInStatus.acknowledged.rawValue)
        #expect(undoManager.undoActionName == "Change Status")

        undoManager.undo()
        context.processPendingChanges()
        #expect(request.statusKey == BuiltInStatus.draft.rawValue)
        try? context.save()
        #expect(request.eventList.count == eventsBefore)

        undoManager.redo()
        context.processPendingChanges()
        #expect(request.statusKey == BuiltInStatus.acknowledged.rawValue)
    }

    @Test("Undoing a step leaves the request's earlier notes and timeline attached")
    func undoKeepsEarlierRows() async throws {
        let request = await makeRequest()
        environment.workflow.addNote("Asked for the retention schedule", to: request, context: context)
        await finishEvent()
        undoManager.removeAllActions()
        let eventsBefore = request.eventList.count

        environment.workflow.changeStatus(request, to: BuiltInStatus.acknowledged.rawValue, context: context)
        await finishEvent()
        undoManager.undo()
        context.processPendingChanges()
        try context.save()

        #expect(request.statusKey == BuiltInStatus.draft.rawValue)
        #expect(request.eventList.count == eventsBefore)
        #expect(request.noteList.count == 1)
        let detached = try context.fetch(FetchDescriptor<TimelineEvent>()).filter { $0.request == nil }
        #expect(detached.isEmpty)
        let detachedNotes = try context.fetch(FetchDescriptor<Note>()).filter { $0.request == nil }
        #expect(detachedNotes.isEmpty)
    }

    @Test("Background saves never land on the Undo menu")
    func backgroundWorkIsNotUndoable() async {
        let request = await makeRequest()
        context.saveWithoutUndo { request.recordsReceivedSummary = "OCR found a letter" }
        await finishEvent()
        #expect(!undoManager.canUndo)
    }

    @Test("Deleting a request ends the undo history, so its files can't be half-restored")
    func deleteClearsHistory() async {
        let request = await makeRequest()
        environment.workflow.changeStatus(request, to: BuiltInStatus.acknowledged.rawValue, context: context)
        await finishEvent()
        #expect(undoManager.canUndo)

        await environment.workflow.delete(request, context: context)
        await finishEvent()
        #expect(!undoManager.canUndo)
    }

    @Test("Undoing a new request leaves no selection pointing at it")
    func undoClearsDeadSelection() async throws {
        let state = AppState()
        let request = environment.workflow.createRequest(title: "Payroll", in: nil, agency: nil, context: context)
        await finishEvent()
        state.selectedRequest = request

        undoManager.undo()
        context.processPendingChanges()
        try context.save()
        state.dropDeletedSelections()
        #expect(state.selectedRequests.isEmpty)
    }
}
