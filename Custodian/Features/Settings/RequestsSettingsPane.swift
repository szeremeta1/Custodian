//
//  RequestsSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Requests: the law new requests usually use, and the way
//  into the status editor.
//

import SwiftData
import SwiftUI

struct RequestsSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Query private var statuses: [StatusDefinition]
    @State private var isEditingStatuses = RequestsSettingsPane.opensStatusEditor

    /// A demo launch can open the status editor for a screenshot.
    private static var opensStatusEditor: Bool {
        #if DEBUG
        DemoLibrary.isRequested && DemoLibrary.argument("-demoSettingsSheet") == "statuses"
        #else
        false
        #endif
    }

    private var statusSummary: String {
        let custom = statuses.count(where: { !$0.isBuiltIn })
        let total = "\(statuses.count) status\(statuses.count == 1 ? "" : "es")"
        return custom == 0 ? total : "\(total), \(custom) of your own"
    }

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                LawPicker(title: "Usual law", selection: $settings.defaultLawID)
                DeadlinePreviewRow(lawID: settings.defaultLawID)
            } header: {
                Text("New Requests")
            } footer: {
                Text("Used when neither the request’s agency nor its workspace names a law.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent {
                    Button("Edit Statuses…") {
                        isEditingStatuses = true
                    }
                } label: {
                    Text("Request statuses")
                    Text(statusSummary)
                }
            } header: {
                Text("Statuses")
            } footer: {
                Text("Rename or recolor the statuses a request moves through, and add your own.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $isEditingStatuses) {
            StatusEditorSheet()
        }
    }
}

/// The status editor, as a sheet over Settings.
private struct StatusEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        StatusSettingsPane()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
                .padding(12)
                .background(.bar)
            }
            .frame(width: 520, height: 520)
    }
}
