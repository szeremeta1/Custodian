//
//  RequesterSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Requester: who the letters are from, and the fee limit
//  they state.
//

import SwiftUI

struct RequesterSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                TextField("Name", text: $settings.requesterName)
                    .textContentType(.name)
                TextField("Address", text: $settings.requesterAddress, axis: .vertical)
                    .lineLimit(2...3)
                TextField("Email", text: $settings.requesterEmail)
                    .textContentType(.emailAddress)
                TextField("Phone", text: $settings.requesterPhone)
                    .textContentType(.telephoneNumber)
            } header: {
                Text("Identity")
            } footer: {
                Text("Fills the {{REQUESTER_…}} tokens in generated letters, forms and certifications. Some laws only let a named requester appeal. Nothing here leaves this Mac except in what you send.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                TextField("Contact me if fees exceed ($)", text: $settings.feeContactThreshold)
            } header: {
                Text("Fees")
            } footer: {
                Text("Generated letters ask the agency to check with you before charging more than this.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
