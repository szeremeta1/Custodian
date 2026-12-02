//
//  ReportsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Reports detail: Statistics, or one report with its chart, its
//  table and the builder in an inspector. Every report is run by the
//  report engine from the same facts, so what you see is exactly what
//  you export, print or save.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ReportsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    var body: some View {
        switch appState.selectedReport ?? .statistics {
        case .statistics:
            StatisticsView()
        case .report(let id):
            if let definition = environment.reporting.definition(id: id) {
                ReportDetailView(original: definition)
                    .id(id)
            } else {
                ContentUnavailableView(
                    "Report Not Found",
                    systemImage: "doc.questionmark",
                    description: Text("It may have been deleted. Choose another report.")
                )
            }
        }
    }
}

// MARK: - One report

/// The requests behind a grouped row, shown in a sheet.
struct ReportDrillDown: Identifiable {
    let id = UUID()
    let title: String
    let requestIDs: [UUID]
    let includeArchived: Bool
}

struct ReportDetailView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    @Query private var allRequests: [RecordsRequest]
    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    let original: ReportDefinition
    @State private var draft: ReportDefinition
    @State private var isSavingAs = false
    @State private var drillDown: ReportDrillDown?
    @State private var errorMessage: String?

    init(original: ReportDefinition) {
        self.original = original
        _draft = State(initialValue: original)
    }

    private var isDirty: Bool { draft != original }

    var body: some View {
        @Bindable var appState = appState
        let facts = environment.reporting.facts(for: allRequests)
        let result = ReportEngine.run(draft, facts: facts, asOf: .now, calendar: environment.reporting.calendar)

        GeometryReader { proxy in
            VStack(spacing: 0) {
                if result.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing to Report", systemImage: draft.systemImage)
                    } description: {
                        Text(draft.filter.activeCount > 0
                             ? "No requests match this report's filters. Change them in Edit Report."
                             : "There are no requests for this report yet.")
                    }
                } else {
                    if ReportChartLayout.hasMarks(result) {
                        ReportChartSection(result: result, availableHeight: proxy.size.height)
                        Divider()
                    }
                    ReportResultTable(result: result, definition: $draft, onOpen: open)
                    Divider()
                    ReportFooterView(result: result)
                }
            }
        }
        .navigationTitle(draft.name)
        .navigationSubtitle(subtitle(result))
        .inspector(isPresented: $appState.isReportBuilderPresented) {
            ReportBuilderView(
                definition: $draft,
                options: ReportOptions(facts: facts, workspaces: workspaces, statusCatalog: environment.statusCatalog)
            )
            .inspectorColumnWidth(min: 300, ideal: 340, max: 460)
        }
        .toolbar { toolbar(result) }
        .sheet(isPresented: $isSavingAs) {
            SaveReportSheet(initialName: original.isBuiltIn ? draft.name : "\(draft.name) Copy") { name in
                let saved = environment.reporting.save(draft.savedCopy(named: name))
                appState.selectedReport = .report(saved.id)
            }
        }
        .sheet(item: $drillDown) { drillDown in
            ReportDrillDownSheet(drillDown: drillDown)
        }
        .alert("Couldn't Export the Report", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private func toolbar(_ result: ReportResult) -> some ToolbarContent {
        ToolbarItem {
            ReportScopePicker(filter: $draft.filter, workspaces: workspaces)
        }
        ToolbarItem {
            ReportPeriodPicker(range: $draft.filter.dateRange)
        }
        ToolbarItem {
            Menu("Export", systemImage: "square.and.arrow.up") {
                Button("CSV…") { exportCSV(result, excel: false) }
                Button("CSV for Excel…") { exportCSV(result, excel: true) }
                Button("PDF…") { exportPDF(result) }
                Divider()
                Button("Print…") { print(result) }
            }
            .disabled(result.isEmpty)
            .help(result.isEmpty ? "Nothing to export" : "Export or print this report")
        }
        ToolbarItem {
            if original.isBuiltIn {
                Button("Save as My Report…", systemImage: "square.and.arrow.down") { isSavingAs = true }
                    .help("Keep this report, with your changes, under My Reports")
            } else {
                Menu("Save", systemImage: "square.and.arrow.down") {
                    Button("Save Changes") { environment.reporting.save(draft) }
                        .disabled(!isDirty)
                    Button("Save As New Report…") { isSavingAs = true }
                    Divider()
                    Button("Revert to Saved") { draft = original }
                        .disabled(!isDirty)
                } primaryAction: {
                    environment.reporting.save(draft)
                }
                .help(isDirty ? "Save your changes to this report" : "Saved")
            }
        }
        if original.isBuiltIn && isDirty {
            ToolbarItem {
                Button("Revert", systemImage: "arrow.uturn.backward") { draft = original }
                    .help("Go back to the report as it comes")
            }
        }
        ToolbarItem {
            Button("Edit Report", systemImage: "slider.horizontal.3") {
                appState.isReportBuilderPresented.toggle()
            }
            .help(appState.isReportBuilderPresented ? "Hide the report builder" : "Choose columns, grouping, figures, filters and chart")
        }
    }

    private func subtitle(_ result: ReportResult) -> String {
        var parts = ["\(result.matchedRequestCount) request\(result.matchedRequestCount == 1 ? "" : "s")"]
        parts.append(ReportScopePicker.scopeName(draft.filter, workspaces: workspaces))
        if draft.filter.dateRange != .allTime {
            parts.append("\(draft.filter.dateField.displayName) \(draft.filter.dateRange.displayName.lowercased())")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Opening rows

    private func open(_ row: ReportResultRow) {
        if row.requestIDs.count == 1, draft.layout != .grouped, let id = row.requestIDs.first,
           let request = allRequests.first(where: { $0.uid == id }) {
            appState.open(request)
        } else if !row.requestIDs.isEmpty {
            drillDown = ReportDrillDown(
                title: row.values.first?.displayText ?? draft.name,
                requestIDs: row.requestIDs,
                includeArchived: draft.filter.includeArchived
            )
        }
    }

    // MARK: Export

    private var fileName: String {
        let safe = draft.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        return "Custodian \(safe)"
    }

    private func exportCSV(_ result: ReportResult, excel: Bool) {
        var text = CSV.encode(result.csvRows(calendar: environment.reporting.calendar))
        if excel {
            // UTF-8 BOM so Excel reads accented names correctly.
            text = "\u{FEFF}" + text
        }
        let format: ExportFormat = excel ? .excelCSV : .csv
        ExportService.save(data: Data(text.utf8), suggestedName: "\(fileName).\(format.fileExtension)", contentType: format.contentType)
    }

    private func exportPDF(_ result: ReportResult) {
        guard let data = ReportPDF.render(result, subtitle: subtitle(result)) else {
            errorMessage = "The report could not be rendered as a PDF."
            return
        }
        ExportService.save(data: data, suggestedName: "\(fileName).pdf", contentType: .pdf)
    }

    private func print(_ result: ReportResult) {
        guard let data = ReportPDF.render(result, subtitle: subtitle(result)) else {
            errorMessage = "The report could not be prepared for printing."
            return
        }
        ReportPDF.print(data, jobTitle: draft.name)
    }
}

// MARK: - Chart

/// The chart above the table, at the height its bars need. In a short
/// window it takes at most half the space and scrolls, so the table
/// always keeps room.
private struct ReportChartSection: View {
    let result: ReportResult
    let availableHeight: CGFloat

    private static let verticalPadding: CGFloat = 14

    var body: some View {
        let chartHeight = ReportChartLayout.height(for: result)
        let fullHeight = chartHeight + Self.verticalPadding * 2
        ScrollView(.vertical) {
            ReportChartView(result: result)
                .frame(height: chartHeight)
                .padding(.horizontal, 20)
                .padding(.vertical, Self.verticalPadding)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(fullHeight, max(availableHeight * 0.5, 160)))
    }
}

// MARK: - Scope and period

struct ReportScopePicker: View {
    @Binding var filter: ReportFilter
    let workspaces: [Workspace]

    private static let all = "all"
    private static let several = "several"

    static func scopeName(_ filter: ReportFilter, workspaces: [Workspace]) -> String {
        switch filter.workspaceIDs.count {
        case 0: return "All Workspaces"
        case 1:
            let id = filter.workspaceIDs[0]
            if id == ReportFilter.noWorkspace { return "No Workspace" }
            return workspaces.first { $0.assistantID == id }?.displayName ?? "One Workspace"
        default: return "\(filter.workspaceIDs.count) Workspaces"
        }
    }

    private var selection: Binding<String> {
        Binding(
            get: {
                switch filter.workspaceIDs.count {
                case 0: Self.all
                case 1: filter.workspaceIDs[0]
                default: Self.several
                }
            },
            set: { value in
                guard value != Self.several else { return }
                filter.workspaceIDs = value == Self.all ? [] : [value]
            }
        )
    }

    var body: some View {
        Picker("Workspace", selection: selection) {
            Text("All Workspaces").tag(Self.all)
            if filter.workspaceIDs.count > 1 {
                Text("\(filter.workspaceIDs.count) Workspaces").tag(Self.several)
            }
            if !workspaces.isEmpty {
                Divider()
                ForEach(workspaces) { workspace in
                    Text(workspace.displayName).tag(workspace.assistantID)
                }
                Divider()
                Text("No Workspace").tag(ReportFilter.noWorkspace)
            }
        }
        .pickerStyle(.menu)
        .help("Which workspaces the report covers")
    }
}

struct ReportPeriodPicker: View {
    @Binding var range: ReportDateRange

    var body: some View {
        Picker("Period", selection: $range) {
            ForEach(ReportDateRange.presets, id: \.self) { preset in
                Text(preset.displayName).tag(preset)
            }
            if case .custom = range {
                Divider()
                Text(range.displayName).tag(range)
            }
        }
        .pickerStyle(.menu)
        .help("The period the report covers (set custom dates in Edit Report)")
    }
}

// MARK: - Save As

private struct SaveReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    let onSave: (String) -> Void

    init(initialName: String, onSave: @escaping (String) -> Void) {
        _name = State(initialValue: initialName)
        self.onSave = onSave
    }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: $name)
            } footer: {
                Text("Saved reports appear under My Reports and keep their columns, grouping, filters and chart.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save Report") {
                    onSave(name)
                    dismiss()
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }
}

// MARK: - Drill-down

private struct ReportDrillDownSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @Query private var allRequests: [RecordsRequest]

    let drillDown: ReportDrillDown
    @State private var definition: ReportDefinition

    init(drillDown: ReportDrillDown) {
        self.drillDown = drillDown
        var filter = ReportFilter()
        filter.requestIDs = drillDown.requestIDs
        filter.includeArchived = drillDown.includeArchived
        _definition = State(initialValue: ReportDefinition(
            id: "drill-down", name: drillDown.title, layout: .requests,
            fields: [.reference, .title, .agency, .status, .submitted, .due, .deadline], filter: filter
        ))
    }

    var body: some View {
        let result = environment.reporting.run(definition, requests: allRequests)
        VStack(spacing: 0) {
            ReportResultTable(result: result, definition: $definition) { row in
                guard let id = row.requestIDs.first, let request = allRequests.first(where: { $0.uid == id }) else { return }
                dismiss()
                appState.open(request)
            }
        }
        .frame(minWidth: 720, minHeight: 380)
        .navigationTitle("\(drillDown.title): \(result.rows.count) Request\(result.rows.count == 1 ? "" : "s")")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }
}
