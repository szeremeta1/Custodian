//
//  AttachmentAuthenticityMenu.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Context-menu actions about what a file is and what it gives away: a
//  copy with its metadata stripped (for a file about to leave the Mac),
//  and the SHA-256 fingerprint taken when it was filed.
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct AttachmentAuthenticityMenu: View {
    @Environment(AppEnvironment.self) private var environment

    let attachment: Attachment

    var body: some View {
        if CleanCopyExport.canClean(fileNamed: attachment.fileName) {
            Button("Save a Copy Without Metadata…") {
                CleanCopyExport.run(fileURL: environment.ocr.fileURL(for: attachment), fileName: attachment.fileName)
            }
        }
        if !attachment.sha256.isEmpty {
            Button("Copy SHA-256 Fingerprint") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(attachment.sha256, forType: .string)
            }
        }
    }
}

/// Asks where the clean copy goes, writes it off the main thread, and
/// says what was left out of it.
@MainActor
enum CleanCopyExport {
    /// PDFs and images, judged by name: enough to decide whether to offer
    /// the command. The scrubber itself looks at the contents.
    static func canClean(fileNamed name: String) -> Bool {
        guard let type = UTType(filenameExtension: (name as NSString).pathExtension) else { return false }
        return type.conforms(to: .pdf) || type.conforms(to: .image)
    }

    /// "Appeal.pdf" → "Appeal (clean).pdf"
    static func suggestedName(for name: String) -> String {
        let base = (name as NSString).deletingPathExtension
        let pathExtension = (name as NSString).pathExtension
        return pathExtension.isEmpty ? "\(base) (clean)" : "\(base) (clean).\(pathExtension)"
    }

    static func run(fileURL: URL?, fileName: String) {
        guard let source = fileURL else {
            show(title: "The file couldn’t be found.", detail: "“\(fileName)” is missing from the library or its original has moved.")
            return
        }
        let panel = NSSavePanel()
        if let type = UTType(filenameExtension: (fileName as NSString).pathExtension) {
            panel.allowedContentTypes = [type]
        }
        panel.nameFieldStringValue = suggestedName(for: fileName)
        panel.canCreateDirectories = true
        panel.message = "The copy has the same pages or picture, without the author, device, location and software details. The original stays as it is."
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        Task {
            let result = await Task.detached(priority: .userInitiated) {
                let accessing = source.startAccessingSecurityScopedResource()
                defer { if accessing { source.stopAccessingSecurityScopedResource() } }
                return Result { try MetadataScrubber.scrub(fileAt: source, to: destination) }
            }.value
            switch result {
            case .success(let removed):
                show(title: "Clean copy saved", detail: summary(of: removed))
            case .failure(let error):
                show(title: "The clean copy wasn’t saved.", detail: error.localizedDescription)
            }
        }
    }

    /// One line per thing left out, people and places first.
    static func summary(of removed: [MetadataFinding]) -> String {
        guard !removed.isEmpty else {
            return "The file carried no identifying details. The copy is safe to send as well."
        }
        let order = MetadataFinding.Kind.allCases
        let lines = removed
            .sorted { (order.firstIndex(of: $0.kind) ?? 0) < (order.firstIndex(of: $1.kind) ?? 0) }
            .map { "\($0.label): \($0.value)" }
        return "Left out of the copy:\n" + lines.joined(separator: "\n")
    }

    private static func show(title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        alert.runModal()
    }
}
