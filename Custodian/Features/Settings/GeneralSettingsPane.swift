//
//  GeneralSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → General: appearance, the usual law, the mail app drafts
//  open in, and software update.
//

import SwiftUI

// MARK: - General

struct GeneralSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(AppearanceOption.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section {
                Picker("Usual law", selection: $settings.defaultLawID) {
                    ForEach(environment.lawRegistry.all, id: \.id) { law in
                        Text(law.displayName).tag(law.id)
                    }
                }
                DeadlinePreviewRow(lawID: settings.defaultLawID)
            } header: {
                Text("New Requests")
            } footer: {
                Text("Used when neither the request’s agency nor its workspace names a law.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Compose with", selection: $settings.preferredEmailClient) {
                    ForEach(PreferredEmailClient.allCases) { client in
                        Text(client.displayName).tag(client)
                    }
                }
            } header: {
                Text("Email")
            } footer: {
                Text("Outgoing messages open as drafts in your mail app. To file correspondence with a request, drag messages (.eml) from Mail or Outlook onto the request.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
