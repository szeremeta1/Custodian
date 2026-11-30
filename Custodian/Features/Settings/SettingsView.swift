//
//  SettingsView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Standard macOS Settings scene: General, Deadlines & Notifications,
//  Statuses, Records Register, Agencies, Storage & Sync, Email,
//  Assistants and Security.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var tab = SettingsView.initialTab

    /// The tab Settings opens on; a demo launch can name one.
    private static var initialTab: String {
        #if DEBUG
        if DemoLibrary.isRequested, let tab = DemoLibrary.argument("-demoSettingsTab") { return tab }
        #endif
        return "general"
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
            if environment.settings.vesperPlumbing {
                RegisterSettingsPane()
                    .tabItem { Label("Register", systemImage: "list.number") }
                    .tag("register")
            }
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

// MARK: - General

private struct GeneralSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                TextField("Name", text: $settings.requesterName)
                TextField("Address", text: $settings.requesterAddress, axis: .vertical)
                    .lineLimit(2...3)
                TextField("Email", text: $settings.requesterEmail)
                TextField("Phone", text: $settings.requesterPhone)
            } header: {
                Text("Requester Identity")
            } footer: {
                Text("Used to fill {{REQUESTER_…}} tokens in generated letters and certifications.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Generation") {
                TextField("Contact me if fees exceed ($)", text: $settings.feeContactThreshold)
            }

            Section("Appearance") {
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(AppearanceOption.allCases) { option in
                        Text(option.displayName).tag(option)
                    }
                }
                .pickerStyle(.segmented)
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

// MARK: - Deadlines & Notifications

private struct NotificationSettingsPane: View {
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

// MARK: - Statuses

private struct StatusSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StatusDefinition.sortOrder) private var definitions: [StatusDefinition]

    @State private var newStatusName = ""

    var body: some View {
        Form {
            Section {
                ForEach(definitions, id: \.persistentModelID) { definition in
                    StatusDefinitionRow(definition: definition)
                }
            } header: {
                Text("Request Statuses")
            } footer: {
                Text("Rename or recolor any status. Built-in statuses drive lifecycle automation and cannot be removed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Add Custom Status") {
                HStack {
                    TextField("Status name", text: $newStatusName)
                        .onSubmit(addStatus)
                    Button("Add", action: addStatus)
                        .disabled(newStatusName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func addStatus() {
        let name = newStatusName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let key = "custom-" + name.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
            .joined(separator: "-")
        guard environment.statusCatalog.definition(for: key) == nil else { return }

        let definition = StatusDefinition(
            key: key,
            name: name,
            colorHex: CustodianPalette.hexValues[definitions.count % CustodianPalette.hexValues.count],
            systemImage: "flag",
            sortOrder: (definitions.map(\.sortOrder).max() ?? 0) + 1,
            isBuiltIn: false,
            isOpen: true,
            deadlineApplies: false
        )
        modelContext.insert(definition)
        try? modelContext.save()
        environment.statusCatalog.load(from: modelContext)
        newStatusName = ""
    }
}

private struct StatusDefinitionRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Bindable var definition: StatusDefinition
    @State private var isConfirmingDelete = false
    @State private var requestsUsingStatus = 0

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(CustodianPalette.hexValues, id: \.self) { hex in
                    Button {
                        definition.colorHex = hex
                        try? modelContext.save()
                        environment.statusCatalog.load(from: modelContext)
                    } label: {
                        HStack {
                            Image(systemName: "circle.fill")
                            Text(hex)
                        }
                    }
                }
            } label: {
                Circle()
                    .fill(Color(hex: definition.colorHex))
                    .frame(width: 14, height: 14)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            TextField("Name", text: $definition.name)
                .textFieldStyle(.plain)
                .onSubmit {
                    try? modelContext.save()
                    environment.statusCatalog.load(from: modelContext)
                }

            Spacer()

            Toggle("Counts as open", isOn: $definition.isOpen)
                .toggleStyle(.checkbox)
                .font(.caption)
                .disabled(definition.isBuiltIn)

            if !definition.isBuiltIn {
                Button {
                    requestsUsingStatus = countRequestsUsingStatus()
                    isConfirmingDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Delete custom status")
                .accessibilityLabel("Delete \(definition.name)")
            }
        }
        .confirmationDialog(
            "Delete “\(definition.name)”?",
            isPresented: $isConfirmingDelete
        ) {
            Button("Delete Status", role: .destructive) {
                deleteReassigningRequests()
            }
        } message: {
            Text(requestsUsingStatus > 0
                 ? "\(requestsUsingStatus) request\(requestsUsingStatus == 1 ? "" : "s") currently use\(requestsUsingStatus == 1 ? "s" : "") this status and will return to Draft."
                 : "No requests currently use this status.")
        }
    }

    private func countRequestsUsingStatus() -> Int {
        let key = definition.key
        let requests = (try? modelContext.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        return requests.count(where: { $0.statusKey == key })
    }

    /// Requests can't point at a status that no longer exists — anything
    /// using the deleted status is moved back to Draft first.
    private func deleteReassigningRequests() {
        let key = definition.key
        let requests = (try? modelContext.fetch(FetchDescriptor<RecordsRequest>())) ?? []
        for request in requests where request.statusKey == key {
            environment.workflow.changeStatus(
                request,
                to: BuiltInStatus.draft.rawValue,
                note: "Status “\(definition.name)” was deleted.",
                context: modelContext
            )
        }
        modelContext.delete(definition)
        try? modelContext.save()
        environment.statusCatalog.load(from: modelContext)
    }
}

// MARK: - Storage & Sync

private struct StorageSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var storeBytes: Int64?
    @State private var isBackingUp = false
    @State private var isInspectingRestore = false
    @State private var backupErrorMessage: String?
    @State private var pendingRestore: BackupContents?

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section("Attachments") {
                Picker("When adding files", selection: $settings.attachmentStorageMode) {
                    ForEach(AttachmentStorageMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                LabeledContent("Library size") {
                    Text(storeBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Calculating…")
                }
                Button("Show Attachment Library in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([environment.attachmentStore.baseURL])
                }
            }

            Section("Database") {
                if let url = PersistenceController.storeURL(of: environment.modelContainer) {
                    LabeledContent("Location") {
                        Text(url.deletingLastPathComponent().path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                }
            }

            Section {
                LabeledContent("Last backup") {
                    Text(settings.lastBackupDate.map {
                        $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? "Never")
                }
                HStack {
                    Button("Back Up Now…") { backUpNow() }
                        .disabled(isBackingUp)
                    Button("Restore from Backup…") { chooseRestoreArchive() }
                        .disabled(isBackingUp || isInspectingRestore)
                    if isBackingUp || isInspectingRestore {
                        ProgressView().controlSize(.small)
                    }
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("A backup is a single zip holding the database, every attachment (linked files included), and your settings. Restoring replaces all current data — the data being replaced is kept in the app's container in a PreRestore folder, and Custodian relaunches to finish.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Sync with iCloud", isOn: $settings.iCloudSyncEnabled)
            } header: {
                Text("iCloud")
            } footer: {
                Text("Custodian is fully functional offline. Turning sync on (or off) takes effect the next time the app launches, and requires the iCloud capability to be enabled for this build. Conflicts are resolved automatically by CloudKit with last-writer-wins per field.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .task {
            storeBytes = await environment.attachmentStore.totalBytesUsed()
        }
        .alert(
            "Backup Problem",
            isPresented: Binding(
                get: { backupErrorMessage != nil },
                set: { if !$0 { backupErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(backupErrorMessage ?? "")
        }
        .confirmationDialog(
            "Replace all data with this backup?",
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { cancelRestore() } }
            )
        ) {
            Button("Restore and Quit", role: .destructive) { performRestore() }
            Button("Cancel", role: .cancel) { cancelRestore() }
        } message: {
            Text(restoreSummary)
        }
    }

    private var restoreSummary: String {
        guard let contents = pendingRestore else { return "" }
        let database = ByteCountFormatter.string(
            fromByteCount: contents.databaseByteCount, countStyle: .file
        )
        var lines = [
            "Database: \(database) · Attachments: \(contents.attachmentFileCount) file\(contents.attachmentFileCount == 1 ? "" : "s")"
        ]
        if contents.linkedFileCount > 0 {
            lines.append(
                "Linked files: \(contents.linkedFileCount). Any whose original isn't on this Mac are kept in Custodian's attachment library instead."
            )
        }
        if let created = contents.manifest?.createdAt {
            lines.append("Backed up \(created.formatted(date: .abbreviated, time: .shortened)).")
        }
        lines.append("Everything currently in Custodian will be replaced. Custodian will quit; reopen it to finish restoring.")
        if environment.settings.iCloudSyncEnabled {
            lines.append("iCloud sync will be turned off so cloud data can't merge into the restored library; re-enable it afterward if you want.")
        }
        return lines.joined(separator: "\n")
    }

    private func backUpNow() {
        guard let storeURL = PersistenceController.storeURL(of: environment.modelContainer) else {
            backupErrorMessage = "The database location could not be determined."
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.zip]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue =
            "Custodian-Backup-\(Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash))).zip"
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        let snapshot = SettingsSnapshot.capture(from: environment.settings)
        let linkedFiles = BackupService.linkedFileSources(
            context: environment.modelContainer.mainContext,
            store: environment.attachmentStore
        )
        isBackingUp = true
        Task {
            defer { isBackingUp = false }
            do {
                let manifest = try await environment.backup.createBackup(
                    storeURL: storeURL,
                    attachmentsURL: environment.attachmentStore.baseURL,
                    linkedFiles: linkedFiles,
                    settings: snapshot,
                    to: destination
                )
                environment.settings.lastBackupDate = .now
                if let missing = manifest.missingLinkedFileCount, missing > 0 {
                    backupErrorMessage = "The backup was saved, but \(missing) linked file\(missing == 1 ? "" : "s") couldn't be found or read and \(missing == 1 ? "isn't" : "aren't") in it. Relink \(missing == 1 ? "it" : "them") from the request's attachments, then back up again."
                }
            } catch {
                backupErrorMessage = error.localizedDescription
            }
        }
    }

    private func chooseRestoreArchive() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.zip]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Custodian backup zip"
        guard panel.runModal() == .OK, let archive = panel.url else { return }

        isInspectingRestore = true
        Task {
            defer { isInspectingRestore = false }
            do {
                pendingRestore = try await environment.backup.inspect(backupAt: archive)
            } catch {
                backupErrorMessage = error.localizedDescription
            }
        }
    }

    private func performRestore() {
        guard let contents = pendingRestore else { return }
        pendingRestore = nil
        Task {
            do {
                try await environment.backup.stageRestore(contents)
                contents.settings?.apply(to: environment.settings)
                // Otherwise the relaunch opens a CloudKit-mirrored store and
                // cloud state merges right back into the restored data.
                environment.settings.iCloudSyncEnabled = false
                NSApp.terminate(nil)
            } catch {
                backupErrorMessage = error.localizedDescription
            }
        }
    }

    private func cancelRestore() {
        guard let contents = pendingRestore else { return }
        pendingRestore = nil
        Task { await environment.backup.discard(contents) }
    }
}

// MARK: - Records register

private struct RegisterSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isSyncing = false
    @State private var lastReport: RegisterSyncReport?
    @State private var errorMessage: String?

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                LabeledContent("Register file") {
                    Text(environment.registerFileURL?.lastPathComponent ?? "Not chosen")
                        .foregroundStyle(.secondary)
                        .help(environment.registerFileURL?.path ?? "")
                }
                Button("Choose Register…") { chooseRegister() }
                LabeledContent("Hub folder") {
                    Text(environment.hubFolderURL?.path ?? "Not chosen")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                }
                Button("Choose Hub Folder…") { chooseHubFolder() }
            } header: {
                Text("Records Register")
            } footer: {
                Text("The register (REGISTER.csv) lists every request filed, one row per R-number. Syncing adds new rows, updates changed ones, and never duplicates. The Hub folder lets requests open their files.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Sync") {
                Toggle("Sync when Custodian opens", isOn: $settings.registerAutoSync)
                LabeledContent("Last sync") {
                    Text(settings.lastRegisterSyncDate.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Never")
                }
                if !settings.lastRegisterSyncSummary.isEmpty {
                    Text(settings.lastRegisterSyncSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Sync Now") { syncNow() }
                    .disabled(isSyncing || settings.registerFileBookmark == nil)
            }

            if let report = lastReport, !report.unregisteredTitles.isEmpty {
                Section("In Custodian but not in the register") {
                    ForEach(report.unregisteredTitles, id: \.self) { title in
                        Text(title)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .alert("Register", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func chooseRegister() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        panel.message = "Choose the records register (REGISTER.csv)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            environment.settings.registerFileBookmark = try AppEnvironment.securityScopedBookmark(for: url)
            syncNow()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func chooseHubFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Choose the Hub folder (the one containing “Investigations” and “Records requests”)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            environment.settings.hubFolderBookmark = try AppEnvironment.securityScopedBookmark(for: url)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func syncNow() {
        isSyncing = true
        defer { isSyncing = false }
        do {
            lastReport = try environment.syncRecordsRegister()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Email

private struct EmailSettingsPane: View {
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

// MARK: - Security

private struct SecuritySettingsPane: View {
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
