//
//  RequestListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The content-column list of requests, scoped to the selected workspace,
//  all requests, or the archive, with quick filters, search, multi-select,
//  and context menus that act on the whole selection.
//

import SwiftData
import SwiftUI

struct RequestListView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query private var allRequests: [RecordsRequest]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    @State private var searchText = ""
    @State private var requestsPendingDelete: [RecordsRequest] = []

    /// Filtered, then sorted by the remembered sort order (default: date
    /// submitted, newest first).
    private var filtered: [RecordsRequest] {
        let catalog = environment.statusCatalog
        let engine = environment.deadlineEngine
        let statusOrder = Dictionary(
            catalog.definitions.enumerated().map { ($0.element.key, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )

        let scope = appState.sidebarSelection ?? .allRequests
        let matches = allRequests.filter { request in
            guard scope.listIncludes(request) else { return false }
            switch appState.requestListFilter {
            case .all:
                break
            case .open:
                guard catalog.isOpen(request.statusKey) else { return false }
            case .drafts:
                guard request.statusKey == BuiltInStatus.draft.rawValue
                    || request.statusKey == BuiltInStatus.readyToSubmit.rawValue else { return false }
            case .closed:
                guard !catalog.isOpen(request.statusKey) else { return false }
            case .dueSoon:
                guard environment.agenda.isDueThisWeek(request) else { return false }
            case .overdue:
                guard environment.agenda.assessment(for: request).isOverdue else { return false }
            case .followUpDue:
                guard engine.isFollowUpDue(for: request, statusCatalog: catalog) else { return false }
            }
            if !searchText.isEmpty {
                return request.searchableText.localizedCaseInsensitiveContains(searchText)
            }
            return true
        }
        return environment.settings.requestSorter.sorted(matches) { request in
            let assessment = environment.agenda.assessment(for: request)
            var daysOverdue: Int?
            if case .overdue(let days) = assessment.phase { daysOverdue = days }
            return RequestSortValues(
                submittedAt: request.submittedAt,
                dueDate: environment.deadlineEngine.deadlineRuns(for: request, statusCatalog: catalog) ? request.effectiveDueDate : nil,
                daysOverdue: daysOverdue,
                agencyName: request.agency?.displayName ?? request.municipality,
                statusOrder: statusOrder[request.statusKey] ?? Int.max,
                registerID: request.registerID,
                title: request.displayTitle
            )
        }
    }

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedRequests) {
            ForEach(filtered) { request in
                RequestRowView(request: request)
                    .tag(request)
                    // Drag onto a sidebar workspace to move; dragging a
                    // selected row carries the whole selection.
                    .draggable(RequestDragPayload.encode(dragged(from: request).map(\.uid)))
            }
        }
        .listStyle(.inset)
        // Right-click acts on the whole selection, or on the clicked row
        // when it isn't selected, as in Mail and Finder.
        .contextMenu(forSelectionType: RecordsRequest.self) { requests in
            if !requests.isEmpty {
                RequestActionsMenuContent(requests: ordered(requests), pendingDelete: $requestsPendingDelete)
            }
        }
        .onDeleteCommand {
            // ⌫ asks the same question as the context menu's Delete.
            requestsPendingDelete = ordered(appState.selectedRequests)
        }
        .requestDeleteConfirmation($requestsPendingDelete)
        .searchable(text: $searchText, placement: .sidebar, prompt: "Filter requests")
        .navigationTitle(listTitle)
        .navigationSubtitle("\(filtered.count) request\(filtered.count == 1 ? "" : "s")")
        .overlay {
            if filtered.isEmpty {
                if isShowingArchive, searchText.isEmpty {
                    ContentUnavailableView {
                        Label("No Archived Requests", systemImage: "archivebox")
                    } description: {
                        Text("Requests you archive appear here. They stay out of the dashboard, reports and reminders until you unarchive them.")
                    }
                } else {
                    ContentUnavailableView {
                        Label("No Requests", systemImage: "tray")
                    } description: {
                        Text(searchText.isEmpty
                             ? "Press ⌘N to start a new \(lawNoun), or bring in the requests you already track."
                             : "No requests match “\(searchText)”.")
                    } actions: {
                        if searchText.isEmpty, appState.requestListFilter == .all {
                            Button("Import…") { appState.startImport() }
                            Button("Setup Assistant…") { appState.isSetupAssistantPresented = true }
                        }
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem {
                Button {
                    appState.startImport()
                } label: {
                    Label("Import", systemImage: "square.and.arrow.down")
                }
                .help("Import requests from a spreadsheet, or documents and email")
            }
            ToolbarItem {
                workspaceMenu
            }
            ToolbarItem {
                sortMenu
            }
            ToolbarItem {
                Menu {
                    Picker("Filter", selection: $appState.requestListFilter) {
                        ForEach(RequestListFilter.allCases) { filter in
                            Label(filter.displayName, systemImage: filter.systemImage)
                                .tag(filter)
                        }
                    }
                    .pickerStyle(.inline)
                } label: {
                    Label("Filter", systemImage: appState.requestListFilter == .all
                          ? "line.3.horizontal.decrease.circle"
                          : "line.3.horizontal.decrease.circle.fill")
                }
                .help("Filter requests")
            }
        }
    }

    private var isShowingArchive: Bool { appState.sidebarSelection == .archive }

    private var listTitle: String {
        if isShowingArchive { return SidebarItem.archive.title }
        return appState.selectedWorkspace?.displayName ?? "All Requests"
    }

    private func dragged(from request: RecordsRequest) -> [RecordsRequest] {
        appState.selectedRequests.contains(request) ? ordered(appState.selectedRequests) : [request]
    }

    /// A selection in the list's current order.
    private func ordered(_ selection: Set<RecordsRequest>) -> [RecordsRequest] {
        filtered.filter(selection.contains)
    }

    /// Scopes the list to one workspace. It moves the sidebar selection,
    /// so the toolbar and the sidebar always show the same scope.
    private var workspaceMenu: some View {
        @Bindable var appState = appState
        return Menu {
            Picker("Workspace", selection: $appState.sidebarSelection) {
                Label("All Requests", systemImage: "tray.full")
                    .tag(SidebarItem?.some(.allRequests))
                Divider()
                ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                    Text(workspace.displayName)
                        .tag(SidebarItem?.some(.workspace(workspace)))
                }
            }
            .pickerStyle(.inline)
        } label: {
            Label("Workspace", systemImage: appState.selectedWorkspace == nil
                  ? "square.stack.3d.up"
                  : "square.stack.3d.up.fill")
        }
        .help("Show one workspace or all requests")
    }

    /// Finder-style sort menu: a key, then a direction. Remembered in
    /// AppSettings across launches.
    private var sortMenu: some View {
        @Bindable var settings = environment.settings
        let keyBinding = Binding<RequestSortKey>(
            get: { settings.requestSorter.key },
            set: { settings.requestSorter = RequestSorter(key: $0, ascending: $0.defaultAscending) }
        )
        return Menu {
            Picker("Sort By", selection: keyBinding) {
                ForEach(RequestSortKey.allCases.filter { $0 != .registerNumber || settings.vesperPlumbing }) { key in
                    Text(key.displayName).tag(key)
                }
            }
            .pickerStyle(.inline)
            Picker("Order", selection: $settings.requestSortAscending) {
                Text("Ascending").tag(true)
                Text("Descending").tag(false)
            }
            .pickerStyle(.inline)
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
        }
        .help("Sort by \(settings.requestSorter.key.displayName)")
    }

    private var lawNoun: String {
        environment.lawRegistry.law(id: appState.selectedWorkspace?.defaultLawID ?? NewJerseyOPRA.lawID)?
            .terminology.requestNoun ?? "request"
    }
}

// MARK: - Row

struct RequestRowView: View {
    @Environment(AppEnvironment.self) private var environment

    let request: RecordsRequest

    var body: some View {
        let assessment = environment.agenda.assessment(for: request)

        VStack(alignment: .leading, spacing: 5) {
            Text(request.displayTitle)
                .font(.body.weight(.medium))
                .lineLimit(2)

            HStack(spacing: 6) {
                if environment.settings.vesperPlumbing, !request.registerID.isEmpty {
                    RegisterIDChip(registerID: request.registerID)
                }
                if let agency = request.agency {
                    Text(agency.displayName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let submitted = request.submittedAt {
                    Text(submitted.custodianDateText)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }

            HStack(alignment: .top, spacing: 6) {
                // Badges keep their full width and wrap as whole badges
                // onto a second line when the column is narrow.
                BadgeFlowLayout {
                    StatusBadgeView(statusKey: request.statusKey)
                    DeadlineBadgeView(assessment: assessment)
                    if let appeal = request.currentAppeal, appeal.status == .preparing {
                        AppealFilingBadge(appeal: appeal)
                    }
                    if environment.deadlineEngine.isFollowUpDue(for: request, statusCatalog: environment.statusCatalog),
                       let followUp = environment.deadlineEngine.followUpDate(for: request, statusCatalog: environment.statusCatalog) {
                        FollowUpBadge(
                            date: followUp,
                            businessDays: environment.deadlineEngine.businessDaysUntilFollowUp(followUp, lawID: request.lawID),
                            compact: true
                        )
                    }
                }
                Spacer(minLength: 4)
                if !request.attachmentList.isEmpty {
                    Label("\(request.attachmentList.count)", systemImage: "paperclip")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .labelStyle(.titleAndIcon)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
