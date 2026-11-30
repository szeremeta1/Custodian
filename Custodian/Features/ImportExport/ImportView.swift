//
//  ImportView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Three-step import: choose a CSV/JSON file, map its columns onto request
//  fields (with sensible guesses pre-filled), review a preview, import.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]

    @State private var isFileImporterPresented = false
    @State private var fileName = ""
    @State private var preview: ImportPreview?
    @State private var mapping = ImportMapping()
    @State private var targetWorkspace: Workspace?
    @State private var result: ImportResult?
    @State private var errorMessage: String?
    @State private var isSuggestingMapping = false

    var body: some View {
        VStack(spacing: 0) {
            Text("Import Requests")
                .font(.headline)
                .padding(.top, 18)

            if let preview {
                mappingForm(preview: preview)
            } else {
                chooserView
            }

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                if preview != nil {
                    Button("Choose Different File…") {
                        self.preview = nil
                        mapping = ImportMapping()
                    }
                    Button("Import") { runImport() }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                        .disabled(mapping.columns[.title] == nil)
                }
            }
            .padding()
        }
        .frame(width: 640, height: preview == nil ? 320 : 620)
        .fileImporter(
            isPresented: $isFileImporterPresented,
            allowedContentTypes: [.commaSeparatedText, .json, .plainText],
            allowsMultipleSelection: false
        ) { fileResult in
            guard case .success(let urls) = fileResult, let url = urls.first else { return }
            load(url: url)
        }
        .alert("Import Complete", isPresented: Binding(
            get: { result != nil },
            set: { if !$0 { result = nil; dismiss() } }
        )) {
            Button("Done") { result = nil; dismiss() }
        } message: {
            if let result {
                Text(Self.summary(of: result))
            }
        }
        .alert("Import Failed", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    // MARK: Step 1 — choose

    private var chooserView: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
            Text("Import requests from a CSV file (or JSON). Importing the same file again never makes duplicates.")
                .foregroundStyle(.secondary)
            Text("Exporting from Excel? Save the sheet as CSV first.")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Button("Choose File…") {
                isFileImporterPresented = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Step 2 — map

    private func mappingForm(preview: ImportPreview) -> some View {
        Form {
            Section {
                LabeledContent("File", value: fileName)
                LabeledContent("Rows", value: "\(preview.rows.count)")
                if mapping.columns[.title] != nil {
                    let plan = ImportService.plan(preview: preview, mapping: mapping, context: modelContext)
                    LabeledContent("Will import", value: "\(plan.new) new request\(plan.new == 1 ? "" : "s")")
                    if plan.duplicates > 0 {
                        LabeledContent("Already in Custodian", value: "\(plan.duplicates) (will be skipped)")
                    }
                    if plan.untitled > 0 {
                        LabeledContent("No title", value: "\(plan.untitled) (will be skipped)")
                    }
                }
                Picker("Into workspace", selection: $targetWorkspace) {
                    Text("None").tag(Workspace?.none)
                    ForEach(workspaces) { workspace in
                        Text(workspace.displayName).tag(Workspace?.some(workspace))
                    }
                }
            }

            Section("Field Mapping") {
                if environment.intelligence != nil {
                    HStack(spacing: 8) {
                        Button {
                            suggestMappingWithAI(preview: preview)
                        } label: {
                            Label("Suggest Mapping", systemImage: "sparkles")
                        }
                        .disabled(isSuggestingMapping)
                        .help("Apple Intelligence reads the headers and sample rows and proposes a mapping. Runs entirely on this Mac.")

                        if isSuggestingMapping {
                            ProgressView()
                                .controlSize(.small)
                        }
                        Spacer()
                    }
                }

                ForEach(ImportField.allCases) { field in
                    Picker(field.displayName, selection: Binding(
                        get: { mapping.columns[field] },
                        set: { mapping.columns[field] = $0 }
                    )) {
                        Text("Skip").tag(Int?.none)
                        ForEach(Array(preview.headers.enumerated()), id: \.offset) { index, header in
                            Text(header.isEmpty ? "Column \(index + 1)" : header).tag(Int?.some(index))
                        }
                    }
                }
            }

            Section("Preview (first rows)") {
                ForEach(Array(preview.rows.prefix(4).enumerated()), id: \.offset) { _, row in
                    Text(mapping.value(.title, in: row) ?? "— no title —")
                        .font(.callout)
                        .foregroundStyle(mapping.value(.title, in: row) == nil ? .red : .primary)
                }
            }
        }
        .formStyle(.grouped)
    }

    /// "3 requests imported. 2 were already in Custodian and 1 had no title, so they were skipped."
    static func summary(of result: ImportResult) -> String {
        var text = "\(result.created) request\(result.created == 1 ? "" : "s") imported."
        var skipped: [String] = []
        if result.duplicates > 0 { skipped.append("\(result.duplicates) \(result.duplicates == 1 ? "was" : "were") already in Custodian") }
        if result.untitled > 0 { skipped.append("\(result.untitled) had no title") }
        if !skipped.isEmpty { text += " " + skipped.joined(separator: " and ") + ", so " + (result.skipped == 1 ? "it was" : "they were") + " skipped." }
        return text
    }

    // MARK: Actions

    private func suggestMappingWithAI(preview: ImportPreview) {
        guard let intelligence = environment.intelligence else { return }
        isSuggestingMapping = true
        Task {
            defer { isSuggestingMapping = false }
            if let suggested = try? await intelligence.suggestImportMapping(
                headers: preview.headers,
                sampleRows: Array(preview.rows.prefix(3))
            ) {
                // AI wins where it has an opinion; header-alias guesses fill the rest.
                var merged = ImportService.guessMapping(headers: preview.headers)
                merged.columns.merge(suggested.columns) { _, ai in ai }
                mapping = merged
            }
        }
    }

    private func load(url: URL) {
        do {
            let loaded = try ImportService.preview(fileURL: url)
            fileName = url.lastPathComponent
            preview = loaded
            mapping = ImportService.guessMapping(headers: loaded.headers)
            targetWorkspace = workspaces.first
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func runImport() {
        guard let preview else { return }
        result = ImportService.apply(
            preview: preview,
            mapping: mapping,
            workspace: targetWorkspace,
            statusCatalog: environment.statusCatalog,
            deadlineEngine: environment.deadlineEngine,
            context: modelContext
        )
        environment.workflow.rescheduleNotifications(context: modelContext)
    }
}
