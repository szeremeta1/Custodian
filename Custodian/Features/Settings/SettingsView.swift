//
//  SettingsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Standard macOS Settings scene: General, Deadlines & Notifications,
//  Statuses, Records Register, Agencies, Storage & Sync, Email,
//  Assistants and Security.
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var tab = SettingsView.initialTab

    /// The tab Settings opens on; a demo launch can name one.
    private static var initialTab: String {
        #if DEBUG
        if DemoLibrary.isRequested, let tab = DemoLibrary.argument("-demoSettingsTab") { return tab }
        #endif
        // The library didn't open: Settings opens where Restore is.
        return PersistenceController.openFailure == nil ? "general" : "storage"
    }

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettingsPane()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag("general")
            NotificationSettingsPane()
                .tabItem { Label("Deadlines", systemImage: "bell.badge") }
                .tag("deadlines")
            StatusSettingsPane()
                .tabItem { Label("Statuses", systemImage: "flag.2.crossed") }
                .tag("statuses")
            AgencyDirectorySettingsPane()
                .tabItem { Label("Agencies", systemImage: "building.columns") }
                .tag("agencies")
            StorageSettingsPane()
                .tabItem { Label("Storage & Sync", systemImage: "externaldrive") }
                .tag("storage")
            EmailSettingsPane()
                .tabItem { Label("Email", systemImage: "envelope") }
                .tag("email")
            AssistantSettingsPane()
                .tabItem { Label("Assistants", systemImage: "sparkles") }
                .tag("assistants")
            SecuritySettingsPane()
                .tabItem { Label("Security", systemImage: "lock") }
                .tag("security")
        }
        .frame(width: 560, height: 480)
        // The Settings window is its own window: without its own gate it
        // would hand out backups, exports and the lock switch itself while
        // the main window is locked.
        .overlay {
            if environment.appLock.isLocked {
                LockScreenView()
            }
        }
    }
}
