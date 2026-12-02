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
    /// The name that couldn't be added because a status already has it.
    @State private var duplicateName: String?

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

            Section {
                HStack {
                    TextField("Status name", text: $newStatusName)
                        .onSubmit(addStatus)
                    Button("Add", action: addStatus)
                        .disabled(newStatusName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text("Add Custom Status")
            } footer: {
                if let duplicateName {
                    Text("There’s already a status named “\(duplicateName)”.")
                        .font(.caption)
                        .foregroundStyle(.red)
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
        guard environment.statusCatalog.definition(for: key) == nil else {
            duplicateName = name
            return
        }
        duplicateName = nil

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
    /// The name as typed; it becomes the status's name when editing ends.
    @State private var nameDraft = ""
    @FocusState private var isEditingName: Bool

    var body: some View {
        HStack(spacing: 10) {
            colorMenu

            TextField("Name", text: $nameDraft)
                .textFieldStyle(.plain)
                .focused($isEditingName)
                .onSubmit(commitName)
                .onChange(of: isEditingName) { _, isEditing in
                    if !isEditing { commitName() }
                }

            Spacer()

            Toggle("Counts as open", isOn: $definition.isOpen)
                .toggleStyle(.checkbox)
                .font(.caption)
                .disabled(definition.isBuiltIn)
                .onChange(of: definition.isOpen) { save() }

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
        .onAppear { nameDraft = definition.name }
        .onChange(of: definition.name) { _, name in
            if !isEditingName { nameDraft = name }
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

    /// The swatch, opening a menu of the palette by name with the current
    /// color checked.
    private var colorMenu: some View {
        Menu {
            Picker("Color", selection: colorSelection) {
                ForEach(CustodianPalette.hexValues, id: \.self) { hex in
                    Label {
                        Text(CustodianPalette.name(forHex: hex) ?? hex)
                    } icon: {
                        Image(systemName: "circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color(hex: hex))
                    }
                    .tag(hex)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Circle()
                .fill(Color(hex: definition.colorHex))
                .frame(width: 14, height: 14)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Change color")
        .accessibilityLabel("Color of \(definition.name)")
        .accessibilityValue(CustodianPalette.name(forHex: definition.colorHex) ?? definition.colorHex)
    }

    private var colorSelection: Binding<String> {
        Binding(
            get: { definition.colorHex.uppercased() },
            set: { hex in
                definition.colorHex = hex
                save()
            }
        )
    }

    /// Takes the typed name once editing ends, by Return or by clicking
    /// away. An empty name is not a name: the old one comes back.
    private func commitName() {
        let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            nameDraft = definition.name
            return
        }
        nameDraft = name
        guard name != definition.name else { return }
        definition.name = name
        save()
    }

    /// Saves the status and tells the rest of the app about it.
    private func save() {
        try? modelContext.save()
        environment.statusCatalog.load(from: modelContext)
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
