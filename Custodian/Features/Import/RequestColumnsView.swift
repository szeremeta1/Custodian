//
//  RequestColumnsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Step one of a spreadsheet import: which column holds what. Guesses are
//  filled in from the headers (and from how this layout was mapped last
//  time); the table below shows the first rows exactly as they'll be stored.
//

import SwiftData
import SwiftUI

struct RequestColumnsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel

    @State private var isSuggesting = false

    var body: some View {
        if let preview = model.preview {
            Form {
                Section {
                    LabeledContent("Source", value: model.sourceName)
                    LabeledContent("Rows", value: preview.rows.count.formatted())
                } footer: {
                    Text("Columns left on Skip aren’t imported. Only the title is required.")
                }
                Section("Columns") {
                    if offersSuggestions(preview) { suggestButton(preview) }
                    ForEach(mappedFieldsFirst(preview), id: \.self) { field in
                        ColumnPicker(field: field, headers: preview.headers, mapping: $model.options.mapping)
                    }
                }
                Section("How the first rows will look") {
                    ImportRowsPreview(model: model, preview: preview)
                }
            }
            .formStyle(.grouped)
        }
    }

    /// Fields with a column first, in the order the importer knows them.
    private func mappedFieldsFirst(_ preview: ImportPreview) -> [ImportField] {
        let mapped = ImportField.allCases.filter { model.options.mapping.columns[$0] != nil }
        return mapped + ImportField.allCases.filter { model.options.mapping.columns[$0] == nil }
    }

    /// Suggest Columns is for what the header rules missed: it's offered
    /// while some named column still has no field (and stays up while a
    /// suggestion is running).
    private func offersSuggestions(_ preview: ImportPreview) -> Bool {
        guard environment.intelligence != nil else { return false }
        return isSuggesting || !model.options.mapping.unmappedColumns(headers: preview.headers).isEmpty
    }

    private func suggestButton(_ preview: ImportPreview) -> some View {
        HStack {
            Button {
                suggest(preview)
            } label: {
                Label("Suggest Columns", systemImage: "sparkles")
            }
            .disabled(isSuggesting)
            .help("Some columns weren’t recognized. Apple Intelligence reads the headers and a few rows on this Mac and proposes where they go.")
            if isSuggesting { ProgressView().controlSize(.small) }
        }
    }

    private func suggest(_ preview: ImportPreview) {
        guard let intelligence = environment.intelligence else { return }
        isSuggesting = true
        Task {
            defer { isSuggesting = false }
            if let suggested = try? await intelligence.suggestImportMapping(
                headers: preview.headers, sampleRows: Array(preview.rows.prefix(3))
            ) {
                model.options.mapping.columns.merge(suggested.columns) { _, suggestion in suggestion }
            }
        }
    }
}

private struct ColumnPicker: View {
    let field: ImportField
    let headers: [String]
    @Binding var mapping: ImportMapping

    var body: some View {
        Picker(field.displayName, selection: Binding(
            get: { mapping.columns[field] },
            set: { mapping.columns[field] = $0 }
        )) {
            Text("Skip").tag(Int?.none)
            ForEach(Array(headers.enumerated()), id: \.offset) { index, header in
                Text(header.isEmpty ? "Column \(index + 1)" : header).tag(Int?.some(index))
            }
        }
    }
}

/// The first five rows, planned exactly as an import would store them.
struct ImportRowsPreview: View {
    @Environment(\.modelContext) private var modelContext
    let model: ImportFlowModel
    let preview: ImportPreview

    var body: some View {
        let sample = ImportPreview(headers: preview.headers, rows: Array(preview.rows.prefix(5)))
        let rows = model.engine.planRequests(preview: sample, options: model.options, context: modelContext).rows
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
            GridRow {
                Text("Title"); Text("Agency"); Text("Filed"); Text("Due"); Text("Status")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            ForEach(rows) { row in
                GridRow {
                    Text(row.values.title.isEmpty ? "No title (skipped)" : row.values.title)
                        .foregroundStyle(row.values.title.isEmpty ? .secondary : .primary)
                    Text(row.values.agencyName)
                    Text(row.values.filedAt?.formatted(date: .abbreviated, time: .omitted) ?? "")
                    dueText(row.values)
                    Text(row.values.statusKey.map(model.engine.statusCatalog.name(for:)) ?? row.values.statusText)
                }
                .lineLimit(1)
            }
        }
        .font(.callout)
    }

    @ViewBuilder
    private func dueText(_ values: ImportedRequestValues) -> some View {
        if let due = values.dueAt {
            Text(due.formatted(date: .abbreviated, time: .omitted) + (values.dueSource == .computed ? " (computed)" : ""))
        } else {
            Text("")
        }
    }
}
