//
//  WorkspaceEditorView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Create or edit a workspace: name, purpose, icon, and color.
//

import SwiftData
import SwiftUI

struct WorkspaceEditorView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// nil creates a new workspace.
    let workspace: Workspace?

    @State private var name = ""
    @State private var summary = ""
    @State private var iconSystemName = "folder"
    @State private var colorHex = "#0A84FF"
    @State private var defaultLawID = NewJerseyOPRA.lawID

    private static let iconChoices = [
        "folder", "building.2", "shield", "scale.3d", "briefcase",
        "newspaper", "doc.text.magnifyingglass", "person.2", "flame",
        "car", "graduationcap", "banknote",
    ]

    /// Spoken names for the icon choices.
    private static func iconName(_ symbol: String) -> String {
        switch symbol {
        case "folder": "Folder"
        case "building.2": "Buildings"
        case "shield": "Shield"
        case "scale.3d": "Scales"
        case "briefcase": "Briefcase"
        case "newspaper": "Newspaper"
        case "doc.text.magnifyingglass": "Document Search"
        case "person.2": "People"
        case "flame": "Flame"
        case "car": "Car"
        case "graduationcap": "Graduation Cap"
        case "banknote": "Banknote"
        default: symbol
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(workspace == nil ? "New Workspace" : "Edit Workspace")
                .font(.headline)
                .padding(.top, 18)

            Form {
                TextField("Name", text: $name, prompt: Text("e.g. Police Incident"))
                TextField("Purpose (optional)", text: $summary, axis: .vertical)
                    .lineLimit(2...4)
                Picker("Default law for new requests", selection: $defaultLawID) {
                    ForEach(environment.lawRegistry.all, id: \.id) { law in
                        Text(law.displayName).tag(law.id)
                    }
                }

                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                        ForEach(Self.iconChoices, id: \.self) { icon in
                            Button {
                                iconSystemName = icon
                            } label: {
                                Image(systemName: icon)
                                    .font(.title3)
                                    .frame(width: 38, height: 32)
                                    .background(
                                        RoundedRectangle(cornerRadius: 7)
                                            .fill(icon == iconSystemName
                                                  ? Color(hex: colorHex).opacity(0.2)
                                                  : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Self.iconName(icon))
                            .accessibilityAddTraits(icon == iconSystemName ? .isSelected : [])
                        }
                    }
                }

                Section("Color") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                        ForEach(CustodianPalette.hexValues, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 22, height: 22)
                                    .overlay {
                                        if hex == colorHex {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundStyle(.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(CustodianPalette.name(forHex: hex) ?? hex)
                            .accessibilityAddTraits(hex == colorHex ? .isSelected : [])
                        }
                    }
                }
            }
            .formStyle(.grouped)

            Divider()

            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button(workspace == nil ? "Create Workspace" : "Save") { save() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            if let workspace {
                name = workspace.name
                summary = workspace.summary
                iconSystemName = workspace.iconSystemName
                colorHex = workspace.colorHex
                defaultLawID = workspace.defaultLawID
            }
        }
    }

    private func save() {
        if let workspace {
            workspace.name = name
            workspace.summary = summary
            workspace.iconSystemName = iconSystemName
            workspace.colorHex = colorHex
            workspace.defaultLawID = defaultLawID
            workspace.updatedAt = .now
        } else {
            let count = (try? modelContext.fetchCount(FetchDescriptor<Workspace>())) ?? 0
            let created = Workspace(
                name: name,
                summary: summary,
                iconSystemName: iconSystemName,
                colorHex: colorHex,
                sortOrder: count
            )
            created.defaultLawID = defaultLawID
            modelContext.insert(created)
            appState.sidebarSelection = .workspace(created)
        }
        try? modelContext.save()
        dismiss()
    }
}
