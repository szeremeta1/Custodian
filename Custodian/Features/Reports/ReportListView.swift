//
//  ReportListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Reports content column: Statistics first, then the user's saved
//  reports, then the library by category, as Music lists its smart
//  playlists. Searchable by name and description.
//

import SwiftUI

/// What the Reports detail shows.
nonisolated enum ReportSelection: Hashable, Sendable {
    case statistics
    case report(String)
}

struct ReportListView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @State private var searchText = ""
    @State private var reportToDelete: ReportDefinition?

    private var savedReports: [ReportDefinition] {
        // Read through the settings so the list updates when one is saved.
        _ = environment.settings.savedReportsJSON
        return environment.reporting.savedReports
    }

    private func matches(_ definition: ReportDefinition) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return true }
        return definition.name.localizedCaseInsensitiveContains(query)
            || definition.summary.localizedCaseInsensitiveContains(query)
    }

    var body: some View {
        @Bindable var appState = appState
        let saved = savedReports.filter(matches)

        List(selection: $appState.selectedReport) {
            if searchText.isEmpty || "Statistics".localizedCaseInsensitiveContains(searchText) {
                Label("Statistics", systemImage: "chart.xyaxis.line")
                    .tag(ReportSelection.statistics)
            }

            if !saved.isEmpty {
                Section(ReportCategory.custom.displayName) {
                    ForEach(saved) { definition in
                        ReportListRow(definition: definition)
                            .tag(ReportSelection.report(definition.id))
                            .contextMenu {
                                Button("Duplicate Report") { duplicate(definition) }
                                Divider()
                                Button("Delete Report…", role: .destructive) { reportToDelete = definition }
                            }
                    }
                }
            }

            ForEach(ReportLibrary.categories) { category in
                let reports = ReportLibrary.reports(in: category).filter(matches)
                if !reports.isEmpty {
                    Section(category.displayName) {
                        ForEach(reports) { definition in
                            ReportListRow(definition: definition)
                                .tag(ReportSelection.report(definition.id))
                                .contextMenu {
                                    Button("Duplicate Report") { duplicate(definition) }
                                }
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $searchText, placement: .sidebar, prompt: "Find a Report")
        .navigationTitle("Reports")
        .toolbar {
            ToolbarItem {
                Button("New Report", systemImage: "plus") { newReport() }
                    .help("Build a report of your own")
            }
        }
        .onDeleteCommand {
            if case .report(let id) = appState.selectedReport, let definition = savedReports.first(where: { $0.id == id }) {
                reportToDelete = definition
            }
        }
        .confirmationDialog(
            "Delete “\(reportToDelete?.name ?? "")”?",
            isPresented: Binding(get: { reportToDelete != nil }, set: { if !$0 { reportToDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete Report", role: .destructive) {
                if let definition = reportToDelete { delete(definition) }
            }
        } message: {
            Text("This removes the saved report. Your requests aren't changed.")
        }
    }

    private func newReport() {
        let saved = environment.reporting.save(.blank())
        appState.selectedReport = .report(saved.id)
        appState.isReportBuilderPresented = true
    }

    private func duplicate(_ definition: ReportDefinition) {
        let copy = environment.reporting.save(definition.savedCopy(named: "\(definition.name) Copy"))
        appState.selectedReport = .report(copy.id)
    }

    private func delete(_ definition: ReportDefinition) {
        environment.reporting.deleteSavedReport(id: definition.id)
        if appState.selectedReport == .report(definition.id) {
            appState.selectedReport = .statistics
        }
        reportToDelete = nil
    }
}

private struct ReportListRow: View {
    let definition: ReportDefinition

    var body: some View {
        Label {
            Text(definition.name)
                .lineLimit(1)
        } icon: {
            Image(systemName: definition.systemImage)
        }
        .help(definition.summary.isEmpty ? definition.name : definition.summary)
    }
}
