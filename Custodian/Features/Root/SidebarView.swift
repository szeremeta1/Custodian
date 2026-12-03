//
//  SidebarView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The six fixed destinations, then smart lists, batches and workspaces. Workspace
//  rows show a live open-request count and support rename/archive/delete
//  via context menu.
//  Smart lists (saved filters) show how many requests match now. Archived
//  requests get their own row while there are any, like Notes' Recently
//  Deleted.
//

import SwiftData
import SwiftUI

struct SidebarView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query(sort: \RequestBatch.createdAt, order: .reverse) private var batches: [RequestBatch]
    @Query(filter: #Predicate<RecordsRequest> { $0.archivedAt != nil }) private var archivedRequests: [RecordsRequest]
    /// What smart lists count over: everything that isn't archived.
    @Query(filter: #Predicate<RecordsRequest> { $0.archivedAt == nil }) private var unarchivedRequests: [RecordsRequest]

    private var smartLists: [SmartList] {
        // Read so the sidebar follows saves, renames and deletions.
        _ = environment.settings.smartListsJSON
        return environment.requestFilters.smartLists
    }

    var body: some View {
        @Bindable var appState = appState
        let smartLists = smartLists

        List(selection: $appState.sidebarSelection) {
            Section {
                ForEach(SidebarItem.fixedDestinations, id: \.self) { destination in
                    Label(destination.title, systemImage: destination.systemImage)
                        .tag(destination)
                }
                // Stays while selected, so unarchiving the last request
                // doesn't pull the list out from under the window.
                if !archivedRequests.isEmpty || appState.sidebarSelection == .archive {
                    ArchiveRow(count: archivedRequests.count)
                        .tag(SidebarItem.archive)
                }
            }

            // Only once there is one, as Mail shows Smart Mailboxes.
            if !smartLists.isEmpty {
                Section("Smart Lists") {
                    ForEach(smartLists) { list in
                        SmartListRow(
                            list: list,
                            count: environment.requestFilters.requests(unarchivedRequests, matching: list.filter).count
                        )
                        .tag(SidebarItem.smartList(list.id))
                    }
                }
            }

            // Only once there is one, like Smart Lists.
            if !batches.isEmpty {
                Section("Batches") {
                    ForEach(batches) { batch in
                        BatchSidebarRow(batch: batch)
                            .tag(SidebarItem.batch(batch))
                    }
                }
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
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            if environment.importEngine.isShowingSampleData {
                SampleDataBanner()
            }
        }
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
}

/// Says the library holds sample records, with the way to remove them.
private struct SampleDataBanner: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var isRemoving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Showing sample data", systemImage: "testtube.2")
                .font(.callout.weight(.semibold))
            Text("The sample requests are invented. Removing them leaves anything you added.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(isRemoving ? "Removing…" : "Remove Sample Data") {
                isRemoving = true
                let engine = environment.importEngine
                let context = modelContext
                appState.selectedRequests = []
                Task {
                    await engine.removeSampleLibrary(context: context)
                    isRemoving = false
                }
            }
            .disabled(isRemoving)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .padding(8)
    }
}

private struct WorkspaceRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let workspace: Workspace
    @State private var isConfirmingDelete = false
    @State private var isDropTarget = false

    /// Open requests that aren't archived: what the workspace still has
    /// in play.
    private var openCount: Int {
        workspace.requestList.unarchived.count(where: { environment.statusCatalog.isOpen($0.statusKey) })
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

/// A smart list: a saved filter, with how many requests match it now.
/// Renaming and deleting change only the saved filter, never a request.
private struct SmartListRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    let list: SmartList
    let count: Int

    @State private var isRenaming = false
    @State private var newName = ""
    @State private var isConfirmingDelete = false

    var body: some View {
        Label(list.displayName, systemImage: SidebarItem.smartListSystemImage)
            .badge(count)
            .contextMenu {
                Button("Rename Smart List…") {
                    newName = list.displayName
                    isRenaming = true
                }
                Divider()
                Button("Delete Smart List…", role: .destructive) {
                    isConfirmingDelete = true
                }
            }
            .alert("Rename Smart List", isPresented: $isRenaming) {
                TextField("Name", text: $newName)
                Button("Rename") {
                    var renamed = list
                    renamed.name = newName
                    environment.requestFilters.save(renamed)
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Delete the smart list “\(list.displayName)”?", isPresented: $isConfirmingDelete) {
                Button("Delete Smart List", role: .destructive) {
                    if appState.selectedSmartListID == list.id {
                        appState.sidebarSelection = .allRequests
                    }
                    environment.requestFilters.deleteSmartList(id: list.id)
                }
            } message: {
                Text("Only the saved filter is deleted. Your requests are not changed.")
            }
    }
}

/// A batch: one request sent to many agencies, with how many of its
/// requests are still open. Removing it only ungroups them.
private struct BatchSidebarRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let batch: RequestBatch
    @State private var isConfirmingRemoval = false
    @State private var isEditing = false
    @State private var isDropTarget = false

    /// Requests still in play: open and not archived, as workspaces count.
    private var openCount: Int {
        batch.requestList.unarchived.count(where: { environment.statusCatalog.isOpen($0.statusKey) })
    }

    var body: some View {
        Label(batch.displayName, systemImage: SidebarItem.batchSystemImage)
            .badge(openCount)
            // Requests dragged from the list join the batch.
            .dropDestination(for: String.self) { items, _ in
                addDroppedRequests(items)
            } isTargeted: { isDropTarget = $0 }
            .listRowBackground(
                isDropTarget
                    ? RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.tint.opacity(0.25))
                    : nil
            )
            .contextMenu {
                Button("Edit Batch…") { isEditing = true }
                Divider()
                Button("Remove Batch…", role: .destructive) { isConfirmingRemoval = true }
            }
            .sheet(isPresented: $isEditing) { BatchEditSheet(batch: batch) }
            .confirmationDialog("Remove the batch “\(batch.displayName)”?", isPresented: $isConfirmingRemoval) {
                Button("Remove Batch", role: .destructive) {
                    if appState.selectedBatch == batch {
                        appState.sidebarSelection = .allRequests
                    }
                    environment.workflow.deleteBatch(batch, context: modelContext)
                }
            } message: {
                Text("Only the grouping is removed. Your requests are not changed.")
            }
    }

    private func addDroppedRequests(_ items: [String]) -> Bool {
        let requests = items.flatMap(RequestDragPayload.decode)
            .compactMap { NavigationRestoration.request(uid: $0.uuidString, context: modelContext) }
            .filter { $0.batch != batch }
        guard !requests.isEmpty else { return false }
        environment.workflow.addRequests(requests, to: batch, context: modelContext)
        return true
    }
}

/// The Archived row. Requests dragged onto it are archived, as messages
/// dragged onto Mail's Archive mailbox are.
private struct ArchiveRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let count: Int
    @State private var isDropTarget = false

    var body: some View {
        Label(SidebarItem.archive.title, systemImage: SidebarItem.archive.systemImage)
            .badge(count)
            .dropDestination(for: String.self) { items, _ in
                archiveDroppedRequests(items)
            } isTargeted: { isDropTarget = $0 }
            .listRowBackground(
                isDropTarget
                    ? RoundedRectangle(cornerRadius: 5, style: .continuous).fill(.tint.opacity(0.25))
                    : nil
            )
    }

    private func archiveDroppedRequests(_ items: [String]) -> Bool {
        let requests = items.flatMap(RequestDragPayload.decode)
            .compactMap { NavigationRestoration.request(uid: $0.uuidString, context: modelContext) }
            .filter { !$0.isArchived }
        guard !requests.isEmpty else { return false }
        let ids = Set(requests.map(\.persistentModelID))
        appState.deselect { ids.contains($0.persistentModelID) }
        environment.workflow.archive(requests, context: modelContext)
        return true
    }
}
