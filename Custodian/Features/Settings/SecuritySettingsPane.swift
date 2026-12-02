//
//  SecuritySettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Security: the app lock.
//

import SwiftUI

// MARK: - Security

struct SecuritySettingsPane: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                Toggle("Require Touch ID or password to open Custodian", isOn: $settings.appLockEnabled)
                    .disabled(!AppLockService.biometryAvailable() && !settings.appLockEnabled)

                if settings.appLockEnabled {
                    Button("Lock Now") {
                        environment.appLock.lock()
                    }
                }
            } header: {
                Text("App Lock")
            } footer: {
                Text("Custodian's data lives inside the app's sandboxed container, protected by macOS file permissions and FileVault disk encryption. App Lock additionally gates the interface behind the device owner's identity.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
