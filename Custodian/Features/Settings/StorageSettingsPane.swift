//
//  StorageSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Storage: how added files are kept (copied, with linking
//  under Advanced), and where the attachment library and the database
//  live on this Mac.
//

import SwiftUI

// MARK: - Storage

struct StorageSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var storeBytes: Int64?
    @State private var showsAdvanced = false

    private var isLinking: Bool {
        environment.settings.attachmentStorageMode == .referenced
    }

    private var linking: Binding<Bool> {
        Binding(
            get: { isLinking },
            set: { environment.settings.attachmentStorageMode = $0 ? .referenced : .copied }
        )
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Files you add") {
                    Text(isLinking ? "Linked where they are" : "Copied into Custodian")
                }
                DisclosureGroup("Advanced", isExpanded: $showsAdvanced) {
                    Toggle("Link to files where they are instead of copying", isOn: linking)
                    Text("Links save space, but a linked document is lost to Custodian if its file is moved, renamed or deleted, and a backup can only include it while the file is still there. This applies to files you add from now on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } header: {
                Text("Documents")
            } footer: {
                Text("A copy stays safe in Custodian whatever happens to the original.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Attachment Library") {
                LabeledContent("Size") {
                    Text(storeBytes.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Calculating…")
                }
                LocationRow(url: environment.attachmentStore.baseURL, reveal: "Show Attachment Library in Finder")
            }

            if let url = PersistenceController.storeURL(of: environment.modelContainer) {
                Section {
                    LocationRow(url: url.deletingLastPathComponent(), selecting: url, reveal: "Show in Finder")
                } header: {
                    Text("Database")
                } footer: {
                    Text("Everything is kept on this Mac. To move or protect your library, use Settings → Backup rather than copying these files while Custodian is open.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        // Someone already linking sees the switch that says so.
        .onAppear { showsAdvanced = isLinking }
        .task {
            storeBytes = await environment.attachmentStore.totalBytesUsed()
        }
    }
}

/// A folder's path, middle-truncated with the whole path on hover, and a
/// button that shows it in Finder.
private struct LocationRow: View {
    let url: URL
    /// The file to select in Finder, when it isn't the folder itself.
    var selecting: URL?
    let reveal: String

    var body: some View {
        LabeledContent {
            Button(reveal) {
                NSWorkspace.shared.activateFileViewerSelecting([selecting ?? url])
            }
        } label: {
            Text("Location")
            Text(url.path)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(url.path)
        }
    }
}
