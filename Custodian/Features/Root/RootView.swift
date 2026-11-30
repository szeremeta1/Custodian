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
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager

    /// Where the window was, restored on relaunch like Mail and Finder.
    @SceneStorage("sidebarSelection") private var storedSidebarSelection: String?
    @SceneStorage("selectedRequestUID") private var storedRequestUID: String?

    /// File → Apply Corrections File…: the chosen file awaiting confirmation,
    /// then the outcome.
    @State private var pendingCorrections: PendingCorrections?
    @State private var correctionsOutcome: CorrectionsOutcome?

    /// The library on disk couldn't be opened and this window is an empty
    /// stand-in. Shown at launch, before anything else.
    @State private var isShowingOpenFailure = PersistenceController.openFailure != nil
    @Environment(\.openSettings) private var openSettings

    private var openFailureMessage: String {
        var lines = ["Your requests are still on disk, untouched. This window is a temporary, empty library, and nothing you add to it will be saved."]
        if let copy = PersistenceController.unopenedCopy {
            lines.append("A copy of the library as it was is kept in “\(copy.lastPathComponent)” beside it.")
        }
        lines.append("Restore a backup from Settings → Storage & Sync, or quit and install the latest Custodian.")
        if let failure = PersistenceController.openFailure { lines.append(failure) }
        return lines.joined(separator: "\n\n")
    }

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
        .sheet(isPresented: $appState.isImportPresented, onDismiss: {
            appState.pendingImportURLs = []
            appState.importToResume = nil
        }) {
            ImportSheet(initialURLs: appState.pendingImportURLs, resuming: appState.importToResume)
        }
        .sheet(isPresented: $appState.isSetupAssistantPresented) {
            SetupAssistantView()
        }
        .alert("Custodian Couldn’t Open Your Library", isPresented: $isShowingOpenFailure) {
            Button("Restore from Backup…") { openSettings() }
            Button("Quit Custodian") { NSApplication.shared.terminate(nil) }
            Button("Continue Anyway", role: .cancel) {}
        } message: {
            Text(openFailureMessage)
        }
        .alert(
            "Finish the Interrupted Import?",
            isPresented: Binding(get: { appState.interruptedImport != nil }, set: { if !$0 { appState.interruptedImport = nil } }),
            presenting: appState.interruptedImport
        ) { batch in
            Button("Finish Import") { appState.resumeImport(batch) }
            Button("Not Now", role: .cancel) {}
        } message: { batch in
            Text("Custodian quit while importing “\(batch.sourceSummary)”. Documents already filed are kept; finishing files the rest. You can also revert it from Import History.")
        }
        // Files dropped anywhere on the window that no section takes start an import.
        .dropDestination(for: URL.self) { urls, _ in
            guard !environment.appLock.isLocked, !urls.isEmpty else { return false }
            appState.startImport(urls)
            return true
        }
        .sheet(isPresented: $appState.isExportPresented) {
            ExportView()
        }
        .fileImporter(isPresented: $appState.isApplyCorrectionsPresented, allowedContentTypes: [.json]) { result in
            guard environment.settings.vesperPlumbing else { return }
            chooseCorrectionsFile(result)
        }
        .alert(
            "Apply Corrections?",
            isPresented: Binding(get: { pendingCorrections != nil }, set: { if !$0 { pendingCorrections = nil } }),
            presenting: pendingCorrections
        ) { pending in
            Button("Apply") { applyCorrections(pending) }
            Button("Cancel", role: .cancel) {}
        } message: { pending in
            Text("\(pending.fileName): \(pending.edits) edit(s) on \(pending.requests) request(s). Each edit is logged to a report, edits already in place are skipped, and nothing is changed if any request in the file can't be found. This can't be undone with Edit → Undo.")
        }
        .alert(
            "Corrections",
            isPresented: Binding(get: { correctionsOutcome != nil }, set: { if !$0 { correctionsOutcome = nil } }),
            presenting: correctionsOutcome
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { outcome in
            Text(outcome.message)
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
            checkImportsAndSetup()
            await environment.notifications.refreshAuthorizationStatus()
            // The author's own register sync and corrections pick-up;
            // nothing runs unless the hidden VesperPlumbing flag is set.
            if let report = environment.runLaunchPlumbingIfEnabled() {
                correctionsOutcome = CorrectionsOutcome(report: report)
            }
            environment.workflow.rescheduleNotifications(context: modelContext)
            // Finish any text recognition interrupted by the last quit.
            environment.ocr.resumePendingWork(context: modelContext)
        }
    }

    // MARK: Corrections files

    private func chooseCorrectionsFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            correctionsOutcome = CorrectionsOutcome(message: "The file couldn't be opened: \(error.localizedDescription)")
        case .success(let url):
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else {
                correctionsOutcome = CorrectionsOutcome(message: "The file couldn't be read.")
                return
            }
            guard let counts = CorrectionsService.counts(in: data) else {
                correctionsOutcome = CorrectionsOutcome(message: "\(url.lastPathComponent) isn't a Custodian corrections file.")
                return
            }
            pendingCorrections = PendingCorrections(
                data: data, fileName: url.lastPathComponent, requests: counts.requests, edits: counts.edits
            )
        }
    }

    private func applyCorrections(_ pending: PendingCorrections) {
        let report = environment.applyCorrectionsFile(data: pending.data, fileName: pending.fileName)
        appState.dropDeletedSelections()
        correctionsOutcome = CorrectionsOutcome(report: report)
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
    /// At launch: offer to finish an import a quit interrupted, and open
    /// the Setup Assistant for an empty library that hasn't been set up.
    private func checkImportsAndSetup() {
        guard !AppEnvironment.isHostingTests, PersistenceController.openFailure == nil else { return }
        let engine = environment.importEngine
        engine.closeAbandonedImports(context: modelContext)
        appState.interruptedImport = engine.interruptedImports(context: modelContext).first
        let isEmpty = ((try? modelContext.fetchCount(FetchDescriptor<RecordsRequest>())) ?? 0) == 0
        if isEmpty, !environment.settings.setupCompleted, appState.interruptedImport == nil {
            appState.isSetupAssistantPresented = true
        }
    }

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

// MARK: - Corrections prompts

private struct PendingCorrections {
    var data: Data
    var fileName: String
    var requests: Int
    var edits: Int
}

private struct CorrectionsOutcome {
    var message: String

    init(message: String) {
        self.message = message
    }

    init(report: CorrectionsReport) {
        var text = "\(report.fileName): \(report.summary)"
        let problems = report.entries.filter { $0.result == .refused }.prefix(5)
        for problem in problems { text += "\n• \(problem.request): \(problem.detail)" }
        text += "\nA report was saved in the app's Documents folder (apply-corrections-report-….txt)."
        message = text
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
