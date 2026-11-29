//
//  TemplateListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The reusable language library: request letters, certifications,
//  follow-ups, and appeals. Built-ins are editable but not deletable.
//

import SwiftData
import SwiftUI

struct TemplateListView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \RequestTemplate.name) private var templates: [RequestTemplate]
    @State private var isConfirmingDelete = false
    @State private var templatePendingDelete: RequestTemplate?

    private var grouped: [(kind: TemplateKind, items: [RequestTemplate])] {
        TemplateKind.allCases.compactMap { kind in
            let items = templates.filter { $0.kind == kind }
            return items.isEmpty ? nil : (kind, items)
        }
    }

    var body: some View {
        @Bindable var appState = appState

        List(selection: $appState.selectedTemplate) {
            ForEach(grouped, id: \.kind) { group in
                Section(group.kind.displayName) {
                    ForEach(group.items) { template in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(template.displayName)
                                    .font(.body.weight(.medium))
                                if template.isBuiltIn {
                                    Text("Built-in")
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(.quaternary))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            if !template.summary.isEmpty {
                                Text(template.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                        .padding(.vertical, 2)
                        .tag(template)
                        .contextMenu {
                            Button("Duplicate") {
                                let copy = RequestTemplate(
                                    name: template.name + " Copy",
                                    summary: template.summary,
                                    kind: template.kind,
                                    bodyText: template.bodyText,
                                    lawID: template.lawID
                                )
                                modelContext.insert(copy)
                                try? modelContext.save()
                                appState.selectedTemplate = copy
                            }
                            if !template.isBuiltIn {
                                Button("Delete…", role: .destructive) {
                                    templatePendingDelete = template
                                    isConfirmingDelete = true
                                }
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.inset)
        .onDeleteCommand {
            // ⌫ asks the same question as the context menu's Delete.
            if let selected = appState.selectedTemplate, !selected.isBuiltIn {
                templatePendingDelete = selected
                isConfirmingDelete = true
            }
        }
        .confirmationDialog(
            "Delete “\(templatePendingDelete?.displayName ?? "")”?",
            isPresented: $isConfirmingDelete,
            presenting: templatePendingDelete
        ) { template in
            Button("Delete Template", role: .destructive) {
                if appState.selectedTemplate == template {
                    appState.selectedTemplate = nil
                }
                modelContext.delete(template)
                try? modelContext.save()
                // The dialog title reads this on the next render — it must
                // not point at a deleted model.
                templatePendingDelete = nil
            }
        } message: { _ in
            Text("This custom template will be removed from your library.")
        }
        .navigationTitle("Templates")
        .toolbar {
            ToolbarItem {
                Button {
                    let template = RequestTemplate(name: "New Template")
                    modelContext.insert(template)
                    try? modelContext.save()
                    appState.selectedTemplate = template
                } label: {
                    Label("New Template", systemImage: "plus")
                }
            }
        }
    }
}

// MARK: - Editor

struct TemplateDetailView: View {
    @Environment(AppState.self) private var appState
    @Bindable var template: RequestTemplate
    @Query(sort: \Agency.name) private var agencies: [Agency]

    var body: some View {
        VStack(spacing: 0) {
            Form {
                TextField("Name", text: $template.name)
                TextField("Summary", text: $template.summary)
                Picker("Kind", selection: $template.kind) {
                    ForEach(TemplateKind.allCases) { kind in
                        Label(kind.displayName, systemImage: kind.systemImage).tag(kind)
                    }
                }
                Picker("Agency (optional)", selection: $template.agency) {
                    Text("Any Agency").tag(Agency?.none)
                    ForEach(agencies) { agency in
                        Text(agency.displayName).tag(Agency?.some(agency))
                    }
                }
            }
            .formStyle(.grouped)
            .frame(maxHeight: 210)

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Body")
                        .font(.headline)
                    Spacer()
                    let tokens = TemplateRenderer.placeholders(in: template.bodyText)
                    if !tokens.isEmpty {
                        Text("Tokens: " + tokens.map { "{{\($0)}}" }.joined(separator: "  "))
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .help("These placeholders are filled in by the Generator.")
                    }
                }
                TextEditor(text: $template.bodyText)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 8))
            }
            .padding()
        }
        .navigationTitle(template.displayName)
        .toolbar {
            ToolbarItem {
                Button {
                    appState.selectedTemplate = template
                    appState.sidebarSelection = .generator
                } label: {
                    Label("Use in Generator", systemImage: "wand.and.stars")
                }
                .help("Generate a document from this template")
            }
        }
        .onChange(of: template.bodyText) {
            template.updatedAt = .now
        }
    }
}
