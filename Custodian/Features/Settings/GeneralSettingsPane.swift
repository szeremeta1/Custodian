//
//  GeneralSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → General: requester identity, generation defaults,
//  appearance and software update.
//

import SwiftUI

// MARK: - General

struct GeneralSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                TextField("Name", text: $settings.requesterName)
                TextField("Address", text: $settings.requesterAddress, axis: .vertical)
                    .lineLimit(2...3)
                TextField("Email", text: $settings.requesterEmail)
                TextField("Phone", text: $settings.requesterPhone)
            } header: {
                Text("Requester Identity")
            } footer: {
                Text("Used to fill {{REQUESTER_…}} tokens in generated letters and certifications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Generation") {
                TextField("Contact me if fees exceed ($)", text: $settings.feeContactThreshold)
            }

            Section("Appearance") {
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(AppearanceOption.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            SoftwareUpdateSection()
        }
        .formStyle(.grouped)
    }
}

// MARK: - Software Update

/// Automatic or manual update checks, like System Settings → Software Update.
private struct SoftwareUpdateSection: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var updates = environment.updates

        Section {
            if updates.isAvailable {
                Toggle("Check for updates automatically", isOn: $updates.automaticallyChecks)
                Toggle("Download and install updates automatically", isOn: $updates.automaticallyDownloads)
                    .disabled(!updates.automaticallyChecks)
                LabeledContent {
                    Button("Check Now") {
                        updates.checkForUpdates()
                    }
                    .disabled(!updates.canCheckForUpdates)
                } label: {
                    if let lastCheck = updates.lastCheck {
                        Text("Last checked \(lastCheck.formatted(date: .abbreviated, time: .shortened))")
                    } else {
                        Text("Not checked yet")
                    }
                }
            } else if let explanation = updates.availability.explanation {
                Text(explanation)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Software Update")
        } footer: {
            Text("Custodian asks GitHub whether a newer version exists. Nothing about your requests or your Mac is sent.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
