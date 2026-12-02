//
//  NotificationSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Notifications: which deadline and follow-up reminders macOS
//  delivers, whether macOS lets Custodian deliver them at all, and what
//  the Dock icon's badge counts.
//

import SwiftData
import SwiftUI

// MARK: - Notifications

struct NotificationSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                Toggle("Enable deadline notifications", isOn: $settings.notificationsEnabled)
                if settings.notificationsEnabled, !environment.notifications.isAuthorized {
                    NotificationPermissionRow()
                }
            } footer: {
                Text("Notifications are delivered by macOS at 9 AM on the relevant day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Notify me when…") {
                Toggle("A response is due soon", isOn: $settings.notifyDueSoon)
                if settings.notifyDueSoon {
                    Stepper(
                        "\(settings.dueSoonLeadDays) business day\(settings.dueSoonLeadDays == 1 ? "" : "s") before",
                        value: $settings.dueSoonLeadDays,
                        in: AppSettings.dueSoonLeadDayRange
                    )
                    .help("Counted in business days, like the deadline badges. Appeal filing windows count calendar days.")
                }
                Toggle("A response is due today", isOn: $settings.notifyDueToday)
                Toggle("A response is overdue", isOn: $settings.notifyOverdue)
                Toggle("A follow-up is due", isOn: $settings.notifyFollowUp)
                    .help("On the morning of a request's follow-up date. Snooze it from the notification to be reminded again later.")
            }
            .disabled(!settings.notificationsEnabled)

            Section {
                Picker("Badge shows", selection: $settings.dockBadgeMode) {
                    ForEach(DockBadgeMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            } header: {
                Text("Dock Icon")
            } footer: {
                Text("The number on Custodian’s Dock icon while it is open. Snoozing a follow-up takes it off the follow-up count until it is due again.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Reminders out of date?") {
                    Button("Reschedule All Notifications") {
                        environment.workflow.rescheduleNotifications(context: modelContext)
                    }
                }
            } footer: {
                Text("Custodian reschedules reminders whenever a request or one of these settings changes. This rebuilds all of them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task { await environment.notifications.refreshAuthorizationStatus() }
        // Coming back from System Settings, where the answer may have changed.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await environment.notifications.refreshAuthorizationStatus() }
        }
        .onChange(of: notificationPreferences) {
            environment.workflow.rescheduleNotifications(context: modelContext)
        }
    }

    /// Everything the schedule depends on; changing any one rebuilds it.
    private var notificationPreferences: [Int] {
        let settings = environment.settings
        return [
            settings.notificationsEnabled ? 1 : 0,
            settings.notifyDueSoon ? 1 : 0,
            settings.dueSoonLeadDays,
            settings.notifyDueToday ? 1 : 0,
            settings.notifyOverdue ? 1 : 0,
            settings.notifyFollowUp ? 1 : 0,
            environment.notifications.isAuthorized ? 1 : 0,
        ]
    }
}

/// Shown while reminders are on but macOS won't deliver them: asks for
/// permission the first time, and points at System Settings after that.
private struct NotificationPermissionRow: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        LabeledContent {
            if environment.notifications.canPromptForAuthorization {
                Button("Allow Notifications…") {
                    Task { await environment.notifications.requestAuthorizationIfNeeded() }
                }
            } else {
                Button("Open Notification Settings…", action: openNotificationSettings)
            }
        } label: {
            Label("macOS isn’t allowing Custodian to show notifications, so no reminders will appear.",
                  systemImage: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func openNotificationSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
