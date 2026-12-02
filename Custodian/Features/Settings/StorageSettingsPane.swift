//
//  StorageSettingsPane.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Storage: how added files are kept, and where the attachment
//  library and the database live on this Mac.
//

import SwiftUI

// MARK: - Storage

struct StorageSettingsPane: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var storeBytes: Int64?

    var body: some View {
        @Bindable var settings = environment.settings

        Form {
            Section {
                Picker("When adding files", selection: $settings.attachmentStorageMode) {
                    ForEach(AttachmentStorageMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
            } header: {
                Text("Documents")
            } footer: {
                Text("Copies stay safe if the originals move or are deleted. Links save space but break if the files move. This applies to files you add from now on.")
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
