//
//  RequestValuesView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Step two of a spreadsheet import: what the sheet's words mean here.
//  Each status as written maps to one of Custodian's statuses; each
//  agency name matches an agency already in Custodian or creates one.
//

import SwiftData
import SwiftUI

struct RequestValuesView: View {
    @Environment(AppEnvironment.self) private var environment
    @Bindable var model: ImportFlowModel

    @Query(sort: \Workspace.sortOrder) private var workspaces: [Workspace]
    @Query(sort: \Agency.name) private var agencies: [Agency]

    var body: some View {
        Form {
            Section {
                Picker("Put new requests in", selection: $model.workspace) {
                    Text("No Workspace").tag(Workspace?.none)
                    ForEach(workspaces.filter { !$0.isArchived }) { workspace in
                        Text(workspace.displayName).tag(Workspace?.some(workspace))
                    }
                }
            } footer: {
                Text("A Workspace column in the sheet wins over this.")
            }

            if !model.statusSuggestions.isEmpty {
                Section("Statuses") {
                    ForEach(model.statusSuggestions, id: \.text) { entry in
                        StatusRow(text: entry.text, count: entry.count, statusKeys: $model.options.statusKeys,
                                  catalog: environment.statusCatalog.definitions)
                    }
                }
            }

            if !model.agencySuggestions.isEmpty {
                Section {
                    ForEach(model.agencySuggestions) { suggestion in
                        AgencyRow(suggestion: suggestion, resolutions: $model.options.agencies, agencies: agencies.map(\.name))
                    }
                } header: {
                    Text("Agencies")
                } footer: {
                    Text("Spellings of the same agency are matched to one; check any marked “Similar”.")
                }
            }
        }
        .formStyle(.grouped)
    }
}

private struct StatusRow: View {
    let text: String
    let count: Int
    @Binding var statusKeys: [String: String]
    let catalog: [StatusDefinition]

    private var key: String { StatusMapper.normalized(text) }

    var body: some View {
        Picker(selection: Binding(get: { statusKeys[key] }, set: { statusKeys[key] = $0 })) {
            Text("Leave as Draft").tag(String?.none)
            ForEach(catalog, id: \.key) { definition in
                Text(definition.name).tag(String?.some(definition.key))
            }
        } label: {
            Text("“\(text)”")
            Text(count == 1 ? "1 row" : "\(count) rows")
        }
    }
}

private struct AgencyRow: View {
    let suggestion: AgencySuggestion
    @Binding var resolutions: [String: AgencyResolution]
    let agencies: [String]

    var body: some View {
        LabeledContent {
            SearchablePicker(
                title: "Agency for “\(suggestion.written)”",
                selection: Binding(
                    get: { resolutions[suggestion.written] ?? .new(suggestion.written) },
                    set: { resolutions[suggestion.written] = $0 }
                ),
                pinned: creations,
                choices: agencies.map { PickerChoice(value: .existing($0), title: $0) },
                prompt: "Search agencies"
            )
            .labelsHidden()
        } label: {
            HStack(spacing: 6) {
                Text(suggestion.written)
                if !suggestion.isConfident, case .existing = suggestion.suggested {
                    Text("Similar").font(.caption).foregroundStyle(.orange)
                        .help(suggestion.reason)
                }
            }
            Text(suggestion.rowCount == 1 ? "1 row · \(suggestion.reason)" : "\(suggestion.rowCount) rows · \(suggestion.reason)")
        }
    }

    /// The "make a new agency" choices: as written, and as the planner
    /// would spell it when that differs.
    private var creations: [PickerChoice<AgencyResolution>] {
        var result = [PickerChoice(value: AgencyResolution.new(suggestion.written), title: "Create “\(suggestion.written)”")]
        if case .new(let other) = suggestion.suggested, other != suggestion.written {
            result.append(PickerChoice(value: suggestion.suggested, title: "Create as “\(other)”"))
        }
        return result
    }
}
