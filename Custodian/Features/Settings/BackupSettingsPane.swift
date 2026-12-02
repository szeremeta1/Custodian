//
//  BackupSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Backup: back the whole library up to one file (a zip, or an
//  encrypted backup), and restore from one.
//

import SwiftData
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Backup

struct BackupSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var isBackingUp = false
    @State private var isInspectingRestore = false
    @State private var backupErrorMessage: String?
    @State private var pendingRestore: BackupContents?
    /// The passphrase sheet, when a backup or a restore needs one.
    @State private var passphraseRequest: BackupPassphraseRequest? = BackupSettingsPane.demoPassphraseRequest
    /// What the passphrase sheet produced, picked up once it has closed.
    @State private var newBackupPassphrase: String?
    @State private var openedRestore: BackupContents?

    /// A demo launch can open the passphrase sheet for a screenshot.
    private static var demoPassphraseRequest: BackupPassphraseRequest? {
        #if DEBUG
        DemoLibrary.isRequested && DemoLibrary.argument("-demoSettingsSheet") == "passphrase" ? .newBackup : nil
        #else
        nil
        #endif
    }

    var body: some View {
        let settings = environment.settings

        Form {
            Section {
                LabeledContent {
                    if isBackingUp {
                        ProgressView().controlSize(.small)
                    }
                    Button("Back Up Now…") { backUpNow() }
                        .disabled(isBackingUp)
                } label: {
                    Text("Last backup")
                    Text(settings.lastBackupDate.map {
                        $0.formatted(date: .abbreviated, time: .shortened)
                    } ?? "Never")
                }
                if let warning = BackupFreshness(lastBackup: settings.lastBackupDate).warning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                }
            } header: {
                Text("Back Up")
            } footer: {
                Text("A backup is a single file holding the database, every attachment (linked files included), and your settings. Keep it anywhere. Assistant access is never carried in a backup.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            BackupEncryptionSection()

            Section {
                LabeledContent("Replace this library with a backup") {
                    if isInspectingRestore {
                        ProgressView().controlSize(.small)
                    }
                    Button("Restore from Backup…") { chooseRestoreArchive() }
                        .disabled(isBackingUp || isInspectingRestore)
                }
            } header: {
                Text("Restore")
            } footer: {
                Text("Restoring replaces everything in Custodian with the backup. You’ll see what’s in it and confirm first. The data being replaced is kept in the app’s container in a PreRestore folder, and Custodian quits to finish.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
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
        .sheet(item: $passphraseRequest, onDismiss: continueAfterPassphrase) { request in
            BackupPassphraseSheet(request: request) { passphrase in
                await usePassphrase(passphrase, for: request)
            }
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
        if environment.settings.encryptBackups {
            passphraseRequest = .newBackup
        } else {
            saveBackup(passphrase: nil)
        }
    }

    /// The sheet hands its result over here; the save panel and the
    /// restore confirmation wait until it has closed.
    private func usePassphrase(_ passphrase: String, for request: BackupPassphraseRequest) async -> String? {
        switch request {
        case .newBackup:
            newBackupPassphrase = passphrase
            return nil
        case .restore(let archive):
            do {
                openedRestore = try await environment.backup.inspect(backupAt: archive, passphrase: passphrase)
                return nil
            } catch {
                return error.localizedDescription
            }
        }
    }

    private func continueAfterPassphrase() {
        if let passphrase = newBackupPassphrase {
            newBackupPassphrase = nil
            saveBackup(passphrase: passphrase)
        }
        if let contents = openedRestore {
            openedRestore = nil
            pendingRestore = contents
        }
    }

    private func saveBackup(passphrase: String?) {
        guard let storeURL = PersistenceController.storeURL(of: environment.modelContainer) else {
            backupErrorMessage = "The database location could not be determined."
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [passphrase == nil ? .zip : .encryptedCustodianBackup]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = BackupService.suggestedFileName(encrypted: passphrase != nil)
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
                    passphrase: passphrase,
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
        panel.allowedContentTypes = [.zip, .encryptedCustodianBackup]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a Custodian backup"
        guard panel.runModal() == .OK, let archive = panel.url else { return }
        guard !BackupService.isEncryptedBackup(archive) else {
            passphraseRequest = .restore(archive)
            return
        }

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
