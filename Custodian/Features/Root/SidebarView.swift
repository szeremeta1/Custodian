//
//  SidebarView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Destinations and workspaces. Workspace rows show a live open-request
//  count and support rename/archive/delete via context menu.
//

import SwiftData
import SwiftUI

struct SidebarView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.sidebarSelection) {
            Section {
                destinationRows(.library)
            }

            Section("Workspaces") {
                ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                    WorkspaceRow(workspace: workspace)
                        .tag(SidebarItem.workspace(workspace))
                }

                // Archived workspaces stay reachable, so they can be opened
                // and unarchived from their context menu.
                let archived = workspaces.filter(\.isArchived)
                if !archived.isEmpty {
                    DisclosureGroup {
                        ForEach(archived) { workspace in
                            WorkspaceRow(workspace: workspace)
                                .tag(SidebarItem.workspace(workspace))
                        }
                    } label: {
                        Label("Archived", systemImage: "archivebox")
                    }
                }

                Button {
                    appState.isCreatingWorkspace = true
                } label: {
                    Label("New Workspace…", systemImage: "plus.circle")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            Section("Directory") {
                destinationRows(.directory)
            }

            Section("Authoring") {
                destinationRows(.authoring)
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Custodian")
        .toolbar {
            ToolbarItem {
                Button {
                    appState.isNewRequestPresented = true
                } label: {
                    Label("New Request", systemImage: "square.and.pencil")
                }
                .help("New Request (⌘N)")
            }
        }
    }

    private func destinationRows(_ section: SidebarSection) -> some View {
        ForEach(SidebarItem.destinations(in: section), id: \.self) { destination in
            Label(destination.title, systemImage: destination.systemImage)
                .tag(destination)
        }
    }
}

private struct WorkspaceRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let workspace: Workspace
    @State private var isConfirmingDelete = false
    @State private var isDropTarget = false

    private var openCount: Int {
        workspace.requestList.count(where: { environment.statusCatalog.isOpen($0.statusKey) })
    }

    var body: some View {
        Label {
            Text(workspace.displayName)
        } icon: {
            Image(systemName: workspace.iconSystemName)
                .foregroundStyle(Color(hex: workspace.colorHex))
        }
        // The system sidebar count, as in Mail and Reminders.
        .badge(openCount)
        // Requests dragged from the list move here, as messages dragged
        // onto a Mail mailbox do.
        .dropDestination(for: String.self) { items, _ in
            moveDroppedRequests(items)
        } isTargeted: { isDropTarget = $0 }
        .listRowBackground(
            isDropTarget
                ? RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.tint.opacity(0.25))
                : nil
        )
        .contextMenu {
            Button("Edit Workspace…") {
                appState.workspaceBeingEdited = workspace
            }
            Button(workspace.isArchived ? "Unarchive" : "Archive") {
                workspace.isArchived.toggle()
                try? modelContext.save()
            }
            Divider()
            Button("Delete Workspace…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete “\(workspace.displayName)”?",
            isPresented: $isConfirmingDelete
        ) {
            Button("Delete Workspace and \(workspace.requestList.count) Requests", role: .destructive) {
                if appState.selectedWorkspace == workspace {
                    appState.sidebarSelection = .dashboard
                }
                // Clear any selection about to be cascade-deleted so no view
                // holds a reference to a dead model.
                appState.deselect { $0.workspace == workspace }
                let workflow = environment.workflow
                let context = modelContext
                Task {
                    await workflow.delete(workspace, context: context)
                }
            }
        } message: {
            Text("All requests, documents, and notes in this workspace will be deleted. This cannot be undone.")
        }
    }

    private func moveDroppedRequests(_ items: [String]) -> Bool {
        let requests = items.flatMap(RequestDragPayload.decode)
            .compactMap { NavigationRestoration.request(uid: $0.uuidString, context: modelContext) }
            .filter { $0.workspace != workspace }
        guard !requests.isEmpty else { return false }
        for request in requests {
            environment.workflow.move(request, to: workspace, context: modelContext)
        }
        return true
    }
}
