//
//  BackupEncryptionViews.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Backup: the switch that encrypts backups, and the sheet
//  that asks for a passphrase when one is made or restored. The
//  passphrase is asked for each time and never stored.
//

import SwiftUI
import UniformTypeIdentifiers

// MARK: - Section

struct BackupEncryptionSection: View {
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        @Bindable var settings = environment.settings

        Section {
            Toggle("Encrypt backups with a passphrase", isOn: $settings.encryptBackups)
        } header: {
            Text("Encryption")
        } footer: {
            Text("Custodian asks for the passphrase each time you back up and never stores it. An encrypted backup can only be opened with its passphrase: if you forget it, nobody can recover the backup, including you.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Passphrase sheet

/// Why a passphrase is being asked for.
enum BackupPassphraseRequest: Identifiable {
    /// Choosing the passphrase for a backup about to be made.
    case newBackup
    /// Opening an encrypted backup chosen for restore.
    case restore(URL)

    var id: String {
        switch self {
        case .newBackup: "new"
        case .restore(let url): url.path
        }
    }
}

extension UTType {
    /// An encrypted Custodian backup, by its file extension.
    static var encryptedCustodianBackup: UTType {
        UTType(filenameExtension: BackupService.encryptedFileExtension) ?? .data
    }
}

struct BackupPassphraseSheet: View {
    let request: BackupPassphraseRequest
    /// Tries the passphrase. A message means it didn't work and the sheet
    /// stays up showing it; nil closes the sheet.
    let submit: (String) async -> String?

    @Environment(\.dismiss) private var dismiss
    @State private var passphrase = ""
    @State private var confirmation = ""
    @State private var problem: String?
    @State private var isWorking = false
    @FocusState private var focus: Field?

    private enum Field {
        case passphrase
        case confirmation
    }

    private var isNew: Bool {
        if case .newBackup = request { true } else { false }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "lock.doc")
                    .font(.largeTitle)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(isNew ? "Choose a Passphrase for This Backup" : "This Backup Is Encrypted")
                        .font(.headline)
                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SecureField("Passphrase", text: $passphrase)
                    .focused($focus, equals: .passphrase)
                    .onSubmit {
                        if isNew { focus = .confirmation } else { attempt() }
                    }
                if isNew {
                    SecureField("Passphrase again", text: $confirmation)
                        .focused($focus, equals: .confirmation)
                        .onSubmit(attempt)
                }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .textFieldStyle(.roundedBorder)
            .disabled(isWorking)

            HStack {
                if isWorking {
                    ProgressView().controlSize(.small)
                    if !isNew {
                        Text("Opening the backup…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(isWorking)
                Button(isNew ? "Continue" : "Open Backup", action: attempt)
                    .keyboardShortcut(.defaultAction)
                    .disabled(passphrase.isEmpty || isWorking)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onAppear { focus = .passphrase }
    }

    private var explanation: String {
        if isNew {
            "You’ll need it to restore this backup. Custodian doesn’t keep it, and there’s no way to recover a backup whose passphrase is lost."
        } else {
            "Enter the passphrase it was made with."
        }
    }

    private func attempt() {
        guard !passphrase.isEmpty, !isWorking else { return }
        if isNew, let trouble = PassphraseRule.problem(passphrase: passphrase, confirmation: confirmation) {
            problem = trouble.message
            return
        }
        problem = nil
        isWorking = true
        Task {
            let failure = await submit(passphrase)
            isWorking = false
            if let failure {
                problem = failure
                focus = .passphrase
            } else {
                dismiss()
            }
        }
    }
}
