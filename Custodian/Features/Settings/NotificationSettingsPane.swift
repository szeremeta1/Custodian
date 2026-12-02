//
//  NotificationSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Deadlines: which deadline notifications macOS delivers.
//

import SwiftData
import SwiftUI

// MARK: - Deadlines & Notifications

struct NotificationSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                Toggle("Enable deadline notifications", isOn: $settings.notificationsEnabled)
            } footer: {
                Text("Notifications are delivered by macOS at 9 AM on the relevant day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Notify me when a response is…") {
                Toggle("Due soon", isOn: $settings.notifyDueSoon)
                    .disabled(!settings.notificationsEnabled)
                if settings.notifyDueSoon {
                    Stepper(
                        "\(settings.dueSoonLeadDays) business day\(settings.dueSoonLeadDays == 1 ? "" : "s") before",
                        value: $settings.dueSoonLeadDays,
                        in: 1...14
                    )
                    .disabled(!settings.notificationsEnabled)
                    .help("Counted in business days, like the deadline badges. Appeal filing windows count calendar days.")
                }
                Toggle("Due today", isOn: $settings.notifyDueToday)
                    .disabled(!settings.notificationsEnabled)
                Toggle("Overdue", isOn: $settings.notifyOverdue)
                    .disabled(!settings.notificationsEnabled)
            }

            Section {
                Button("Reschedule All Notifications") {
                    environment.workflow.rescheduleNotifications(context: modelContext)
                }
            }
        }
        .formStyle(.grouped)
        .onChange(of: notificationPreferences) {
            environment.workflow.rescheduleNotifications(context: modelContext)
        }
    }

    /// Every setting the schedule depends on; changing any one rebuilds it.
    private var notificationPreferences: [Int] {
        let settings = environment.settings
        return [
            settings.notificationsEnabled ? 1 : 0,
            settings.notifyDueSoon ? 1 : 0,
            settings.dueSoonLeadDays,
            settings.notifyDueToday ? 1 : 0,
            settings.notifyOverdue ? 1 : 0,
        ]
    }
}
