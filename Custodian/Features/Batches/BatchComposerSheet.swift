//
//  BatchComposerSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  File → New Batch: one request written once and addressed to many
//  agencies. Creating it makes a draft request per agency, each under
//  that agency's own law; nothing is filed until Mark Batch Submitted.
//

import SwiftData
import SwiftUI

struct BatchComposerSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    var workspace: Workspace?

    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query(sort: \Agency.name) private var agencies: [Agency]

    @State private var name = ""
    @State private var requestText = ""
    @State private var selectedWorkspace: Workspace?
    @State private var chosen: Set<Agency?> = []
    @State private var isCommercialUse = false
    @State private var errorMessage: String?

    /// The chosen agencies, in the directory's order.
    private var recipients: [Agency] {
        agencies.filter { chosen.contains($0) }
    }

    private var canCreate: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !recipients.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("New Batch")
                .font(.headline)
                .padding(.top, 18)

            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("e.g. Body camera policies, Bergen County"))
                    Picker("Workspace", selection: $selectedWorkspace) {
                        Text("None").tag(Workspace?.none)
                        ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                            Text(workspace.displayName).tag(Workspace?.some(workspace))
                        }
                    }
                    Toggle("Commercial use", isOn: $isCommercialUse)
                } footer: {
                    Text("Every request in the batch takes this name as its title. You can edit each one afterwards.")
                }

                Section("Records Requested") {
                    TextEditor(text: $requestText)
                        .font(.body)
                        .frame(minHeight: 120)
                        .accessibilityLabel("Records requested")
                }

                Section {
                    SearchableMultiPicker(
                        title: "Agencies",
                        selection: $chosen,
                        emptyTitle: "Choose…",
                        choices: agencies.map { PickerChoice<Agency?>($0) },
                        prompt: "Search agencies"
                    )
                    BatchRecipientList(agencies: recipients, workspace: selectedWorkspace) { agency in
                        chosen.remove(agency)
                    }
                } header: {
                    Text("Send To")
                } footer: {
                    Text(recipientsFooter)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(createTitle) { create() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canCreate)
            }
            .padding()
        }
        .frame(width: 520, height: 640)
        .onAppear { selectedWorkspace = workspace }
    }

    private var createTitle: String {
        recipients.count > 1 ? "Create \(recipients.count) Drafts" : "Create Batch"
    }

    private var recipientsFooter: String {
        if agencies.isEmpty {
            return "Add agencies in the Agencies section first."
        }
        return "Each agency gets its own draft request under its own law, with its own reference number and deadline."
    }

    private func create() {
        do {
            let batch = try environment.workflow.createBatch(
                BatchDraft(name: name, requestText: requestText, isCommercialUse: isCommercialUse),
                agencies: recipients,
                in: selectedWorkspace,
                context: modelContext
            )
            appState.open(batch)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Recipients

/// The agencies a batch will go to, each with the law its request will
/// be filed under and a way to take it back out.
struct BatchRecipientList: View {
    @Environment(AppEnvironment.self) private var environment

    let agencies: [Agency]
    let workspace: Workspace?
    let onRemove: (Agency) -> Void

    var body: some View {
        ForEach(agencies) { agency in
            HStack(spacing: 8) {
                Text(agency.displayName)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(agency.displayName)
                Spacer(minLength: 8)
                Text(lawName(for: agency))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                Button {
                    onRemove(agency)
                } label: {
                    Label("Remove \(agency.displayName)", systemImage: "minus.circle")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Take \(agency.displayName) out of the batch")
            }
        }
    }

    /// The law a new request to this agency starts under: the same rule
    /// a single new request follows.
    private func lawName(for agency: Agency) -> String {
        let lawID = RecordsRequest.defaultLawID(workspace: workspace, agency: agency)
        return environment.lawRegistry.law(id: lawID)?.terminology.statuteShortName ?? ""
    }
}
