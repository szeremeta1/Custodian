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
                Toggle("Require Touch ID or password to open Custodian", isOn: lockEnabled)
                    .disabled(!AppLockService.biometryAvailable() && !settings.appLockEnabled)

                if settings.appLockEnabled {
                    Toggle("Lock when the Mac sleeps or the screen locks", isOn: $settings.autoLockOnSleep)

                    Picker("Lock when unused for", selection: $settings.autoLockIdleMinutes) {
                        ForEach(AppLockPolicy.idleChoices, id: \.self) { minutes in
                            Text(Self.idleLabel(minutes)).tag(minutes)
                        }
                    }

                    Button("Lock Now") {
                        environment.appLock.lock()
                    }
                }
            } header: {
                Text("App Lock")
            } footer: {
                Text("Custodian's data lives inside the app's sandboxed container, protected by macOS file permissions and FileVault disk encryption. App Lock additionally gates the interface behind the device owner's identity. While Custodian is locked, AI assistants can't read or change anything.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// Turning the lock on is immediate; turning it off asks for Touch ID
    /// or the password first, so an unlocked Mac left alone can't have its
    /// lock removed.
    private var lockEnabled: Binding<Bool> {
        Binding {
            environment.settings.appLockEnabled
        } set: { enabled in
            guard !enabled else {
                environment.settings.appLockEnabled = true
                return
            }
            Task {
                if await environment.appLock.confirmIdentity(reason: "turn off App Lock") {
                    environment.settings.appLockEnabled = false
                }
            }
        }
    }

    private static func idleLabel(_ minutes: Int) -> String {
        switch minutes {
        case 0: "Never"
        case 1: "1 minute"
        case 60: "1 hour"
        default: "\(minutes) minutes"
        }
    }
}
