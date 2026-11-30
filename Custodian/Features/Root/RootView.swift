//
//  RootView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Three-column shell in the tradition of Mail and Notes: sidebar of
//  destinations and workspaces, a contextual content column, and the
//  detail canvas. Global overlays (command palette, app lock) live here.
//

import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager

    /// Where the window was, restored on relaunch like Mail and Finder.
    @SceneStorage("sidebarSelection") private var storedSidebarSelection: String?
    @SceneStorage("selectedRequestUID") private var storedRequestUID: String?

    var body: some View {
        @Bindable var appState = appState

        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 300)
        } content: {
            ContentColumnView()
                .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 420)
        } detail: {
            DetailColumnView()
        }
        .sheet(isPresented: $appState.isNewRequestPresented) {
            RequestEditorView(workspace: appState.selectedWorkspace)
        }
        .sheet(isPresented: $appState.isCreatingWorkspace) {
            WorkspaceEditorView(workspace: nil)
        }
        .sheet(item: $appState.workspaceBeingEdited) { workspace in
            WorkspaceEditorView(workspace: workspace)
        }
        .sheet(isPresented: $appState.isImportPresented) {
            ImportView()
        }
        .sheet(isPresented: $appState.isExportPresented) {
            ExportView()
        }
        .overlay {
            // The palette is shown from AppCommands and dismissed from within
            // the palette itself, so no withAnimation wraps those toggles;
            // animate here so its opacity transition actually runs.
            ZStack {
                if appState.isCommandPalettePresented {
                    CommandPaletteView()
                }
            }
            .animation(.easeInOut(duration: 0.15), value: appState.isCommandPalettePresented)
        }
        .overlay {
            if environment.appLock.isLocked {
                LockScreenView()
            }
        }
        // Edit → Undo/Redo: the library's changes register with this
        // window's undo manager, alongside text editing.
        .onChange(of: undoManager, initial: true) { _, manager in
            modelContext.undoManager = manager
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidUndoChange)) { _ in
            libraryDidUndoOrRedo()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidRedoChange)) { _ in
            libraryDidUndoOrRedo()
        }
        .onChange(of: appState.sidebarSelection) { _, selection in
            storedSidebarSelection = selection.map(NavigationRestoration.key(for:))
        }
        .onChange(of: appState.selectedRequest) { _, request in
            storedRequestUID = request?.uid.uuidString
        }
        .task {
            restoreNavigation()
            await environment.notifications.refreshAuthorizationStatus()
            // Pick up register rows filed since the last launch (no-op
            // until a register is chosen in Settings → Register).
            environment.autoSyncRecordsRegisterIfNeeded()
            environment.workflow.rescheduleNotifications(context: modelContext)
            // Finish any text recognition interrupted by the last quit.
            environment.ocr.resumePendingWork(context: modelContext)
        }
    }

    /// An undo or redo changed the library: keep it on disk, and refresh
    /// what is derived from it (custom statuses, scheduled reminders).
    private func libraryDidUndoOrRedo() {
        try? modelContext.save()
        appState.dropDeletedSelections()
        environment.statusCatalog.load(from: modelContext)
        environment.workflow.rescheduleNotifications(context: modelContext)
    }

    /// Puts the window back where it was at the last quit. Anything deleted
    /// since then is skipped, leaving the default selection.
    private func restoreNavigation() {
        if let key = storedSidebarSelection,
           let item = NavigationRestoration.sidebarItem(forKey: key, context: modelContext) {
            appState.sidebarSelection = item
        }
        if let uid = storedRequestUID,
           let request = NavigationRestoration.request(uid: uid, context: modelContext) {
            appState.selectedRequest = request
        }
    }
}

// MARK: - Content column

private struct ContentColumnView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        switch appState.sidebarSelection {
        case .dashboard:
            UpNextColumnView()
        case .allRequests, .archive, .workspace, .none:
            RequestListView()
        case .documents:
            DocumentFiltersColumnView()
        case .agencies:
            AgencyListView()
        case .contacts:
            ContactListView()
        case .templates:
            TemplateListView()
        case .forms:
            FormListView()
        case .generator:
            GeneratorTemplatePickerView()
        case .search:
            SearchFiltersColumnView()
        case .reports:
            ReportKindListView()
        }
    }
}

// MARK: - Detail column

private struct DetailColumnView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        switch appState.sidebarSelection {
        case .dashboard:
            DashboardView()
        case .allRequests, .archive, .workspace, .none:
            if let request = appState.selectedRequest {
                RequestDetailView(request: request)
            } else if appState.selectedRequests.count > 1 {
                MultipleRequestsSelectedView(requests: Array(appState.selectedRequests).sorted { $0.displayTitle < $1.displayTitle })
            } else {
                ContentUnavailableView(
                    "No Request Selected",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("Select a request, or press ⌘N to create one.")
                )
            }
        case .documents:
            DocumentGridView()
        case .agencies:
            if let agency = appState.selectedAgency {
                AgencyDetailView(agency: agency)
            } else {
                ContentUnavailableView(
                    "No Agency Selected",
                    systemImage: "building.2",
                    description: Text("Select an agency to view its custodian details and history.")
                )
            }
        case .contacts:
            if let contact = appState.selectedContact {
                ContactDetailView(contact: contact)
            } else {
                ContentUnavailableView("No Contact Selected", systemImage: "person")
            }
        case .templates:
            if let template = appState.selectedTemplate {
                TemplateDetailView(template: template)
            } else {
                ContentUnavailableView(
                    "No Template Selected",
                    systemImage: "doc.on.doc",
                    description: Text("Templates turn into finished letters in the Generator.")
                )
            }
        case .forms:
            if let form = appState.selectedForm {
                FormDetailView(form: form)
            } else {
                ContentUnavailableView(
                    "Form Library",
                    systemImage: "doc.badge.plus",
                    description: Text("Keep municipal OPRA forms here for quick reuse.")
                )
            }
        case .generator:
            GeneratorView()
        case .search:
            SearchResultsView()
        case .reports:
            ReportsView()
        }
    }
}
