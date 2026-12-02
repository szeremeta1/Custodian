//
//  StorageSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Storage & Sync: attachment storage, database location,
//  backup and restore.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Storage & Sync

struct StorageSettingsPane: View {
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
