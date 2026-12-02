//
//  StatusSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Statuses: rename, recolor, add and delete request statuses.
//

import SwiftData
import SwiftUI

// MARK: - Statuses

struct StatusSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StatusDefinition.sortOrder) private var definitions: [StatusDefinition]

    @State private var newStatusName = ""

    var body: some View {
        Form {
            Section {
                ForEach(definitions, id: \.persistentModelID) { definition in
                    StatusDefinitionRow(definition: definition)
                }
            } header: {
                Text("Request Statuses")
            } footer: {
                Text("Rename or recolor any status. Built-in statuses drive lifecycle automation and cannot be removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Add Custom Status") {
                HStack {
                    TextField("Status name", text: $newStatusName)
                        .onSubmit(addStatus)
                    Button("Add", action: addStatus)
                        .disabled(newStatusName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func addStatus() {
        let name = newStatusName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let key = "custom-" + name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        guard environment.statusCatalog.definition(for: key) == nil else { return }

        let definition = StatusDefinition(
            key: key,
            name: name,
            colorHex: CustodianPalette.hexValues[definitions.count % CustodianPalette.hexValues.count],
            systemImage: "flag",
            sortOrder: (definitions.map(\.sortOrder).max() ?? 0) + 1,
            isBuiltIn: false,
            isOpen: true,
            deadlineApplies: false
        )
        modelContext.insert(definition)
        try? modelContext.save()
        environment.statusCatalog.load(from: modelContext)
        newStatusName = ""
    }
}

private struct StatusDefinitionRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Bindable var definition: StatusDefinition
    @State private var isConfirmingDelete = false
    @State private var requestsUsingStatus = 0

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(CustodianPalette.hexValues, id: \.self) { hex in
                    Button {
                        definition.colorHex = hex
                        try? modelContext.save()
                        environment.statusCatalog.load(from: modelContext)
                    } label: {
                        HStack {
                            Image(systemName: "circle.fill")
                            Text(hex)
                        }
                    }
                }
            } label: {
                Circle()
                    .fill(Color(hex: definition.colorHex))
                    .frame(width: 14, height: 14)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            TextField("Name", text: $definition.name)
                .textFieldStyle(.plain)
                .onSubmit {
                    try? modelContext.save()
                    environment.statusCatalog.load(from: modelContext)
                }

            Spacer()

            Toggle("Counts as open", isOn: $definition.isOpen)
                .toggleStyle(.checkbox)
                .font(.caption)
                .disabled(definition.isBuiltIn)

            if !definition.isBuiltIn {
                Button {
                    requestsUsingStatus = countRequestsUsingStatus()
                    isConfirmingDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Delete custom status")
                .accessibilityLabel("Delete \(definition.name)")
            }
        }
        .confirmationDialog(
            "Delete “\(definition.name)”?",
            isPresented: $isConfirmingDelete
        ) {
            Button("Delete Status", role: .destructive) {
                deleteReassigningRequests()
            }
        } message: {
            Text(requestsUsingStatus > 0
                 ? "\(requestsUsingStatus) request\(requestsUsingStatus == 1 ? "" : "s") currently use\(requestsUsingStatus == 1 ? "s" : "") this status and will return to Draft."
                 : "No requests currently use this status.")
        }
    }

    private func countRequestsUsingStatus() -> Int {
        let key = definition.key
        let requests = (try? modelContext.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        return requests.count(where: { $0.statusKey == key })
    }

    /// Requests can't point at a status that no longer exists — anything
    /// using the deleted status is moved back to Draft first.
    private func deleteReassigningRequests() {
        let key = definition.key
        let requests = (try? modelContext.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        for request in requests where request.statusKey == key {
            environment.workflow.changeStatus(
                request,
                to: BuiltInStatus.draft.rawValue,
                note: "Status “\(definition.name)” was deleted.",
                context: modelContext
            )
        }
        modelContext.delete(definition)
        try? modelContext.save()
        environment.statusCatalog.load(from: modelContext)
    }
}
