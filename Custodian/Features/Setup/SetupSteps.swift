//
//  SetupSteps.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Setup Assistant's steps. Each writes straight to the same settings
//  the Settings window shows, so nothing here is a separate copy.
//

import SwiftData
import SwiftUI

struct SetupWelcomeStep: View {
    let start: () -> Void
    let explore: () -> Void

    var body: some View {
        VStack(spacing: 22) {
            SetupHeading(
                symbol: "building.columns",
                title: "Welcome to Custodian",
                detail: "A place to file public records requests, keep their deadlines, and hold what comes back."
            )
            VStack(alignment: .leading, spacing: 16) {
                tile("calendar.badge.clock", "Deadlines worked out for you",
                     "Response dates follow the law you file under, counting business days and holidays.")
                tile("doc.on.doc", "Every document in its place",
                     "Letters, records and email are filed on the request they answer.")
                tile("lock.shield", "Kept on this Mac",
                     "Your library stays here, with iCloud sync only if you turn it on.")
            }
            VStack(spacing: 10) {
                Button("Get Started", action: start)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                Button("Explore with Sample Data", action: explore)
                    .help("Loads a few invented requests, marked as samples. Remove them any time from the sidebar or Import History.")
            }
        }
    }

    private func tile(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .font(.title)
                .frame(width: 40)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SetupAboutYouStep: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings
        VStack(alignment: .leading, spacing: 18) {
            SetupHeading(
                symbol: "person.crop.circle",
                title: "About You",
                detail: "Your name and email go on the letters Custodian drafts. They aren’t sent anywhere else."
            )
            Form {
                TextField("Name", text: $settings.requesterName, prompt: Text("Your name"))
                TextField("Email", text: $settings.requesterEmail, prompt: Text("you@example.com"))
                    .textContentType(.emailAddress)
                Picker("Usual law", selection: $settings.defaultLawID) {
                    ForEach(environment.deadlineEngine.lawRegistry.all, id: \.id) { law in
                        Text(law.displayName).tag(law.id)
                    }
                }
            }
            .formStyle(.grouped)
            SetupSettingsNote(text: "Change these later in Settings → General.")
        }
    }
}

struct SetupStorageStep: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings
        VStack(alignment: .leading, spacing: 18) {
            SetupHeading(
                symbol: "externaldrive.badge.icloud",
                title: "Storage and Sync",
                detail: "Decide where documents live before bringing any in."
            )
            Form {
                Section {
                    Picker("Documents you add", selection: $settings.attachmentStorageMode) {
                        Text("Copy into Custodian").tag(AttachmentStorageMode.copied)
                        Text("Link where they are").tag(AttachmentStorageMode.referenced)
                    }
                    .pickerStyle(.radioGroup)
                } footer: {
                    Text("Copies are safe if the originals move or are deleted. Links save space but break if the files move.")
                }
                Section {
                    Toggle("Sync with iCloud", isOn: $settings.iCloudSyncEnabled)
                } footer: {
                    Text("Custodian works fully offline. Turning sync on or off takes effect the next time Custodian opens.")
                }
                Section {
                    Label("Back up from Settings → Storage & Sync → Backup. A backup is one file you can keep anywhere.",
                          systemImage: "clock.arrow.circlepath")
                }
            }
            .formStyle(.grouped)
            SetupSettingsNote(text: "Change these later in Settings → Storage & Sync.")
        }
    }
}

struct SetupDeadlinesStep: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings
        VStack(alignment: .leading, spacing: 18) {
            SetupHeading(
                symbol: "bell.badge",
                title: "Deadlines and Reminders",
                detail: "Custodian can remind you before a response is due, on the day, and when it’s late."
            )
            Form {
                Section {
                    Toggle("Remind me about deadlines", isOn: $settings.notificationsEnabled)
                    Stepper(value: $settings.dueSoonLeadDays, in: 1...10) {
                        Text("Warn \(settings.dueSoonLeadDays) business \(settings.dueSoonLeadDays == 1 ? "day" : "days") ahead")
                    }
                    .disabled(!settings.notificationsEnabled)
                    if settings.notificationsEnabled, !environment.notifications.isAuthorized {
                        Button("Allow Notifications…") {
                            Task { await environment.notifications.requestAuthorizationIfNeeded() }
                        }
                        .help("macOS asks once. Reminders are scheduled on this Mac; nothing is sent anywhere.")
                    }
                } footer: {
                    Text("Reminders need macOS’s permission to show notifications.")
                }
                Section("How deadlines are counted") {
                    DeadlinePreviewRow(lawID: settings.defaultLawID)
                }
            }
            .formStyle(.grouped)
            SetupSettingsNote(text: "Change these later in Settings → Deadlines.")
        }
        .task { await environment.notifications.refreshAuthorizationStatus() }
    }
}

/// "Filed today, a response is due Tuesday, March 10: 7 business days,
/// which is 9 calendar days with the weekend."
private struct DeadlinePreviewRow: View {
    @Environment(AppEnvironment.self) private var environment
    let lawID: String

    var body: some View {
        let engine = environment.deadlineEngine
        let law = engine.lawRegistry.law(id: lawID)
        let today = Calendar.current.startOfDay(for: .now)
        if let law, let due = engine.statutoryDueDate(forSubmissionOn: today, lawID: lawID) {
            let calendarDays = Calendar.current.dateComponents([.day], from: today, to: due).day ?? 0
            VStack(alignment: .leading, spacing: 4) {
                Text("Filed today under \(law.displayName), a response is due \(due.formatted(date: .complete, time: .omitted)).")
                Text(periodText(law.responsePeriod, calendarDays: calendarDays))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } else if let law, law.responsePeriod == .noFixedDeadline {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(law.displayName) sets no fixed number of days to respond.")
                Text("Custodian won’t count down or mark these requests overdue. You can set a due date on any request by hand.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func periodText(_ period: ResponsePeriod, calendarDays: Int) -> String {
        switch period {
        case .businessDays(let count):
            "That’s \(count) business days, skipping weekends and holidays: \(calendarDays) calendar days from today."
        case .calendarDays(let count):
            "That’s \(count) calendar days, moved to the next business day if it lands on a weekend or holiday."
        case .noFixedDeadline:
            "There’s no fixed deadline."
        }
    }
}
