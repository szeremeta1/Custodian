//
//  AgencyDirectorySettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Agencies: the federal agency directory, and the one-button,
//  opt-in refresh from FOIA.gov's public agency list.
//

import SwiftUI

struct AgencyDirectorySettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var keyText = ""
    @State private var hasKey = false

    private var store: FederalDirectoryStore { environment.federalDirectory }

    var body: some View {
        Form {
            directorySection
            keySection
        }
        .formStyle(.grouped)
        .onAppear { hasKey = store.hasPersonalKey }
    }

    private var directorySection: some View {
        Section {
            LabeledContent("Agencies and components", value: "\(store.directory?.agencies.count ?? 0)")
            LabeledContent("As of", value: store.directory?.retrievedAt ?? "—")
            LabeledContent("Source", value: store.isRefreshed ? "FOIA.gov, refreshed on this Mac" : "Bundled with Custodian")

            HStack {
                Button {
                    Task { await store.refresh() }
                } label: {
                    Text(store.isRefreshing ? "Refreshing…" : "Refresh from FOIA.gov")
                }
                .disabled(store.isRefreshing)

                if store.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                }
                Spacer()
                if store.isRefreshed {
                    Button("Use Bundled Directory") {
                        store.revertToBundled()
                    }
                    .disabled(store.isRefreshing)
                }
            }

            if let error = store.lastError?.errorDescription {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("Federal Agency Directory")
        } footer: {
            Text("Refreshing downloads FOIA.gov's public list of agencies (contacts, portals, processing times) and nothing else: no request, document or detail about you leaves this Mac. It runs only when you press the button. Agencies already in your library are never changed; add new ones from Agencies → Add Federal Agencies.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private var keySection: some View {
        Section {
            if hasKey {
                LabeledContent("api.data.gov key", value: "Saved in your Keychain")
                Button("Remove Key", role: .destructive) {
                    store.setPersonalKey("")
                    hasKey = false
                }
            } else {
                SecureField("api.data.gov key", text: $keyText, prompt: Text("Optional"))
                Button("Save Key") {
                    store.setPersonalKey(keyText)
                    keyText = ""
                    hasKey = store.hasPersonalKey
                }
                .disabled(keyText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        } header: {
            Text("FOIA.gov API Key")
        } footer: {
            Text("Without a key Custodian uses FOIA.gov's shared demo key, which allows only a few refreshes a day. A free personal key from api.data.gov/signup lifts the limit.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
