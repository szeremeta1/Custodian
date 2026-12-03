//
//  LetterTemplateListView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The content column of Letters: the reusable language library (request
//  letters, certifications, follow-ups and appeals). Selecting a template
//  shows the letter it writes, or its wording to edit. Built-ins are
//  editable but not deletable.
//

import SwiftData
import SwiftUI

struct LetterTemplateListView: View {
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

    /// Lands on a template that suits the letter's subject, so "Generate
    /// Letter" on a FOIA request opens the FOIA letter.
    private func chooseTemplate() {
        appState.selectedTemplate = LetterTemplateChoice.template(
            current: appState.selectedTemplate,
            subjectLawID: appState.selectedRequestForGeneration?.lawID,
            among: templates
        )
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
                                appState.letterPane = .template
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
        .navigationTitle("Letters")
        .onAppear { chooseTemplate() }
        .toolbar {
            ToolbarItem {
                Button {
                    let template = RequestTemplate(name: "New Template")
                    modelContext.insert(template)
                    try? modelContext.save()
                    appState.selectedTemplate = template
                    // A new template has no wording to preview yet.
                    appState.letterPane = .template
                } label: {
                    Label("New Template", systemImage: "plus")
                }
                .help("New template")
            }
        }
    }
}
