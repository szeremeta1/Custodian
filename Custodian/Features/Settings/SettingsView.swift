//
//  SettingsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Settings window, laid out like System Settings: a searchable
//  sidebar of panes (see `SettingsPane`) beside the selected pane.
//

import SwiftUI

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @State private var query = ""

    private var visibleGroups: [[SettingsPane]] {
        SettingsPane.groups(matching: query)
    }

    /// The sidebar's selection. Clearing it (a search that hides the
    /// current pane) leaves the pane on screen.
    private var selection: Binding<SettingsPane?> {
        Binding(
            get: { appState.settingsPane },
            set: { pane in
                if let pane { appState.settingsPane = pane }
            }
        )
    }

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(selection: selection) {
                ForEach(visibleGroups, id: \.self) { group in
                    Section {
                        ForEach(group) { pane in
                            SettingsPaneLabel(pane: pane)
                                .tag(pane)
                        }
                    }
                }
            }
            .overlay {
                if visibleGroups.isEmpty {
                    Text("No Results")
                        .foregroundStyle(.secondary)
                }
            }
            .searchable(text: $query, placement: .sidebar, prompt: "Search")
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(min: 215, ideal: 215, max: 215)
        } detail: {
            SettingsPaneContent(pane: appState.settingsPane)
                .navigationTitle(appState.settingsPane.title)
        }
        .frame(minWidth: 780, idealWidth: 780, maxWidth: 780, minHeight: 440, idealHeight: 560, maxHeight: .infinity)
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

/// A sidebar row: the pane's symbol on a colored tile, then its name.
private struct SettingsPaneLabel: View {
    let pane: SettingsPane

    var body: some View {
        Label {
            Text(pane.title)
        } icon: {
            Image(systemName: pane.systemImage)
                .font(.callout)
                .imageScale(.small)
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(pane.tint.gradient, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
    }
}

/// The view for each pane.
private struct SettingsPaneContent: View {
    let pane: SettingsPane

    var body: some View {
        switch pane {
        case .general: GeneralSettingsPane()
        case .requester: RequesterSettingsPane()
        case .requests: RequestsSettingsPane()
        case .notifications: NotificationSettingsPane()
        case .agencies: AgencyDirectorySettingsPane()
        case .storage: StorageSettingsPane()
        case .backup: BackupSettingsPane()
        case .assistants: AssistantSettingsPane()
        case .security: SecuritySettingsPane()
        }
    }
}
