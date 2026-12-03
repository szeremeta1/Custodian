//
//  RequestBulkActions.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Actions on one or many selected requests: the request list's context
//  menu, the detail column when several requests are selected, and the
//  confirmation every request deletion goes through. Lifecycle changes go
//  through RequestWorkflowService, one request at a time.
//

import SwiftData
import SwiftUI

// MARK: - Menu

/// Set Status, Move to Workspace, Add to Batch, Export, Duplicate, Archive and Delete
/// for the given requests. Single-request items appear only for one
/// request.
struct RequestActionsMenuContent: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query(sort: \RequestBatch.createdAt, order: .reverse) private var batches: [RequestBatch]

    let requests: [RecordsRequest]
    @Binding var pendingDelete: [RecordsRequest]

    private var single: RecordsRequest? { requests.count == 1 ? requests.first : nil }

    var body: some View {
        statusMenu
        moveMenu
        batchMenu
        SnoozeFollowUpMenu(requests: requests)
        exportMenu
        if let single {
            Divider()
            Button("Duplicate") {
                appState.selectedRequest = environment.workflow.duplicate(single, context: modelContext)
            }
            if let url = single.referenceURL {
                Link("Open Reference URL", destination: url)
            }
        }
        Divider()
        ArchiveMenuButton(requests: requests)
        Button(requests.count == 1 ? "Delete…" : "Delete \(requests.count) Requests…", role: .destructive) {
            pendingDelete = requests
        }
    }

    private var statusMenu: some View {
        Menu("Set Status") {
            ForEach(environment.statusCatalog.definitions, id: \.key) { definition in
                Button {
                    for request in requests where request.statusKey != definition.key {
                        environment.workflow.changeStatus(request, to: definition.key, context: modelContext)
                    }
                } label: {
                    if requests.allSatisfy({ $0.statusKey == definition.key }) {
                        Label(definition.name, systemImage: "checkmark")
                    } else {
                        Text(definition.name)
                    }
                }
            }
        }
    }

    private var moveMenu: some View {
        Menu("Move to Workspace") {
            ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                Button {
                    move(to: workspace)
                } label: {
                    if requests.allSatisfy({ $0.workspace == workspace }) {
                        Label(workspace.displayName, systemImage: "checkmark")
                    } else {
                        Text(workspace.displayName)
                    }
                }
                .disabled(requests.allSatisfy { $0.workspace == workspace })
            }
            if requests.contains(where: { $0.workspace != nil }) {
                Divider()
                Button("No Workspace") { move(to: nil) }
            }
        }
    }

    /// Groups requests already in the library: into a batch that exists,
    /// a new one, or back out of theirs.
    private var batchMenu: some View {
        Menu("Add to Batch") {
            ForEach(batches) { batch in
                Button {
                    environment.workflow.addRequests(requests, to: batch, context: modelContext)
                } label: {
                    if requests.allSatisfy({ $0.batch == batch }) {
                        Label(batch.displayName, systemImage: "checkmark")
                    } else {
                        Text(batch.displayName)
                    }
                }
                .disabled(requests.allSatisfy { $0.batch == batch })
            }
            if !batches.isEmpty {
                Divider()
            }
            Button("New Batch…") { appState.requestsForNewBatch = requests }
            if requests.contains(where: { $0.batch != nil }) {
                Divider()
                Button("Remove from Batch") {
                    environment.workflow.removeFromBatch(requests, context: modelContext)
                }
            }
        }
    }

    private var exportMenu: some View {
        Menu(requests.count == 1 ? "Export" : "Export \(requests.count) Requests") {
            ForEach(ExportFormat.allCases) { format in
                Button("\(format.displayName)…") { export(as: format) }
            }
        }
    }

    private func move(to workspace: Workspace?) {
        for request in requests where request.workspace != workspace {
            environment.workflow.move(request, to: workspace, context: modelContext)
        }
        // One request follows to its new home; a batch stays put.
        if let single {
            appState.open(single)
        }
    }

    private func export(as format: ExportFormat) {
        guard let data = try? ExportService.data(
            for: format,
            requests: requests,
            statusCatalog: environment.statusCatalog
        ) else { return }
        let name = single.map { $0.registerID.isEmpty ? "Request" : $0.registerID } ?? "\(requests.count)-Requests"
        ExportService.save(
            data: data,
            suggestedName: "Custodian-\(name).\(format.fileExtension)",
            contentType: format.contentType
        )
    }
}

// MARK: - Several selected

/// The detail column while several requests are selected.
struct MultipleRequestsSelectedView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var pendingDelete: [RecordsRequest] = []

    let requests: [RecordsRequest]

    var body: some View {
        ContentUnavailableView {
            Label("\(requests.count) Requests Selected", systemImage: "square.stack.3d.up")
        } description: {
            Text("Change their status, move them, export, archive or delete them together.")
        } actions: {
            Menu("Actions") {
                RequestActionsMenuContent(requests: requests, pendingDelete: $pendingDelete)
            }
            .fixedSize()
        }
        .requestDeleteConfirmation($pendingDelete)
        // ⌃⌘A archives (or unarchives) the whole selection.
        .focusedSceneValue(\.requestActions, commandActions)
    }

    private var commandActions: RequestCommandActions {
        let archiving = RequestArchiver(environment: environment, appState: appState, context: modelContext)
            .commandActions(for: requests)
        return RequestCommandActions(archive: archiving.archive, unarchive: archiving.unarchive)
    }
}

// MARK: - Delete confirmation

private struct RequestDeleteConfirmation: ViewModifier {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Binding var requests: [RecordsRequest]

    private var title: String {
        if requests.count == 1, let request = requests.first {
            return "Delete “\(request.displayTitle)”?"
        }
        return "Delete \(requests.count) Requests?"
    }

    func body(content: Content) -> some View {
        content.confirmationDialog(
            title,
            isPresented: Binding(get: { !requests.isEmpty }, set: { if !$0 { requests = [] } })
        ) {
            Button(requests.count == 1 ? "Delete Request" : "Delete \(requests.count) Requests", role: .destructive) {
                delete(requests)
            }
        } message: {
            Text("Attachments and correspondence stored with \(requests.count == 1 ? "this request" : "these requests") will also be deleted.")
        }
    }

    private func delete(_ doomed: [RecordsRequest]) {
        let ids = Set(doomed.map(\.persistentModelID))
        appState.deselect { ids.contains($0.persistentModelID) }
        // The dialog title reads this on the next render; it must not
        // point at deleted models.
        requests = []
        let workflow = environment.workflow
        let context = modelContext
        Task {
            for request in doomed {
                await workflow.delete(request, context: context)
            }
        }
    }
}

extension View {
    /// Asks before deleting the requests; the one delete path for the
    /// request list's ⌫ key, its context menu and the multi-selection view.
    func requestDeleteConfirmation(_ requests: Binding<[RecordsRequest]>) -> some View {
        modifier(RequestDeleteConfirmation(requests: requests))
    }
}
