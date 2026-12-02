//
//  EmailSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Email: the mail client outgoing drafts open in.
//

import SwiftUI

// MARK: - Email

struct EmailSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                Picker("Compose with", selection: $settings.preferredEmailClient) {
                    ForEach(PreferredEmailClient.allCases) { client in
                        Text(client.displayName).tag(client)
                    }
                }
            } header: {
                Text("Outgoing Email")
            } footer: {
                Text("Outgoing messages open as drafts in your mail client. To file correspondence with a request, drag messages (.eml) from Mail or Outlook onto the request.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
