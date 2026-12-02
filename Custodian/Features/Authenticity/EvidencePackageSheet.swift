//
//  EvidencePackageSheet.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Export Evidence Package: one request's files, record and timeline in
//  a zip with a fingerprint manifest, optionally encrypted. Also opens
//  an encrypted package someone sends back (File → Open Encrypted
//  Package…).
//

import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct EvidencePackageSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var isEncrypted = false
    @State private var passphrase = ""
    @State private var confirmation = ""

    private var passphraseProblem: PassphraseRule.Problem? {
        isEncrypted ? PassphraseRule.problem(passphrase: passphrase, confirmation: confirmation) : nil
    }

    var body: some View {
        SheetScaffold(
            title: "Export Evidence Package",
            confirmTitle: "Export…",
            confirmDisabled: passphraseProblem != nil
        ) {
            Section {
                LabeledContent("Documents", value: "\(request.attachmentList.count)")
                LabeledContent("Saved messages", value: "\(request.emailList.count(where: { !$0.storedFileRelativePath.isEmpty }))")
                LabeledContent("Timeline entries", value: "\(request.eventList.count)")
            } footer: {
                Text("A zip of the files exactly as Custodian holds them, the request and its sealed timeline, and a list of SHA-256 fingerprints anyone can check without Custodian. It says which files still match the fingerprint taken when they were filed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Encrypt with a passphrase", isOn: $isEncrypted)
                if isEncrypted {
                    SecureField("Passphrase", text: $passphrase)
                    SecureField("Passphrase again", text: $confirmation)
                    if let passphraseProblem, !passphrase.isEmpty, !confirmation.isEmpty || passphraseProblem == .tooShort {
                        Label(passphraseProblem.message, systemImage: "exclamationmark.triangle.fill")
                            .symbolRenderingMode(.multicolor)
                            .font(.callout)
                    }
                }
            } footer: {
                if isEncrypted {
                    Text("Whoever opens it needs Custodian (File → Open Encrypted Package…) and the passphrase. Send the passphrase separately. It can’t be recovered if lost.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } onConfirm: {
            EvidenceExport.run(
                request: request,
                passphrase: isEncrypted ? passphrase : nil,
                environment: environment,
                context: modelContext
            )
        }
    }
}

extension UTType {
    /// An encrypted evidence package, by its file extension.
    static var encryptedEvidencePackage: UTType {
        UTType(filenameExtension: EvidencePackage.encryptedFileExtension) ?? .data
    }
}

/// The save panel, the export, and the note about what was written.
@MainActor
enum EvidenceExport {
    static func run(request: RecordsRequest, passphrase: String?, environment: AppEnvironment, context: ModelContext) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [passphrase == nil ? .zip : .encryptedEvidencePackage]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = EvidencePackage.suggestedFileName(
            title: request.displayTitle, encrypted: passphrase != nil
        )
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        Task {
            do {
                let result = try await environment.evidence.export(
                    request, to: destination, passphrase: passphrase, context: context
                )
                report(result, at: destination)
            } catch {
                let alert = NSAlert()
                alert.messageText = "The evidence package wasn’t saved."
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    /// What went in, what didn't, and the package's fingerprint.
    static func summary(of result: EvidencePackageResult) -> String {
        var lines: [String] = []
        let verified = result.count(.verified)
        if verified > 0 {
            lines.append(verified == 1
                ? "1 file matches the fingerprint taken when it was filed."
                : "\(verified) files match the fingerprints taken when they were filed.")
        }
        let unrecorded = result.count(.unrecorded)
        if unrecorded > 0 {
            lines.append("\(unrecorded) had no fingerprint from when \(unrecorded == 1 ? "it was" : "they were") filed; \(unrecorded == 1 ? "its" : "theirs") was taken now.")
        }
        let changed = result.count(.changed)
        if changed > 0 {
            lines.append("\(changed) changed since \(changed == 1 ? "it was" : "they were") filed. The package says so.")
        }
        let missing = result.count(.missing)
        if missing > 0 {
            lines.append("\(missing) couldn’t be found and \(missing == 1 ? "is" : "are") not in the package.")
        }
        lines.append("")
        lines.append("Package fingerprint (SHA-256):\n\(result.fingerprint)")
        lines.append("")
        lines.append("Keep the fingerprint somewhere separate from the package. It is also on the request’s timeline.")
        return lines.joined(separator: "\n")
    }

    private static func report(_ result: EvidencePackageResult, at destination: URL) {
        let alert = NSAlert()
        alert.messageText = "Evidence package saved"
        alert.informativeText = summary(of: result)
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Copy Fingerprint")
        alert.addButton(withTitle: "Show in Finder")
        switch alert.runModal() {
        case .alertSecondButtonReturn:
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(result.fingerprint, forType: .string)
        case .alertThirdButtonReturn:
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        default:
            break
        }
    }
}

/// File → Open Encrypted Package…: asks for the package, its passphrase
/// and where the zip inside it should go.
@MainActor
enum EncryptedPackageOpener {
    static func run() {
        let open = NSOpenPanel()
        open.allowedContentTypes = [.encryptedEvidencePackage]
        open.allowsMultipleSelection = false
        open.message = "Choose an encrypted evidence package"
        guard open.runModal() == .OK, let source = open.url else { return }
        guard EncryptedArchive.isEncrypted(source) else {
            show("This isn’t an encrypted package.", "“\(source.lastPathComponent)” wasn’t encrypted by Custodian.")
            return
        }

        let save = NSSavePanel()
        save.allowedContentTypes = [.zip]
        save.canCreateDirectories = true
        save.nameFieldStringValue = source.deletingPathExtension().lastPathComponent + ".zip"
        save.message = "Where should the opened package go?"
        guard save.runModal() == .OK, let destination = save.url else { return }

        attempt(source: source, destination: destination, problem: nil)
    }

    /// Asks for the passphrase until it works or the user gives up.
    private static func attempt(source: URL, destination: URL, problem: String?) {
        guard let passphrase = askForPassphrase(fileName: source.lastPathComponent, problem: problem) else { return }
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Result { try EvidencePackage.decrypt(packageAt: source, to: destination, passphrase: passphrase) }
            }.value
            switch result {
            case .success:
                NSWorkspace.shared.activateFileViewerSelecting([destination])
            case .failure(let error):
                if error as? EvidencePackageError == .encryption(.wrongPassphraseOrDamaged) {
                    attempt(source: source, destination: destination, problem: "That passphrase didn’t open it. Try again.")
                } else {
                    show("The package couldn’t be opened.", error.localizedDescription)
                }
            }
        }
    }

    private static func askForPassphrase(fileName: String, problem: String?) -> String? {
        let alert = NSAlert()
        alert.messageText = "Enter the passphrase for “\(fileName)”"
        alert.informativeText = problem ?? "The person who sent the package should have given it to you separately."
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.placeholderString = "Passphrase"
        alert.accessoryView = field
        alert.addButton(withTitle: "Open")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn, !field.stringValue.isEmpty else { return nil }
        return field.stringValue
    }

    private static func show(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
}
