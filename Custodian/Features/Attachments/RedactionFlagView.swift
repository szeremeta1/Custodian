//
//  RedactionFlagView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The flag on a PDF whose redactions left the text in the file, and the
//  popover that explains it. It says where and how much; it never shows
//  the covered text, and nothing here changes the file.
//

import SwiftUI

/// A small "Hidden text" flag for a document row or cell. Shows nothing
/// unless the redaction check found text under a cover.
struct RedactionFlagView: View {
    @Environment(AppEnvironment.self) private var environment

    let attachment: Attachment
    /// The words beside the symbol; rows are tight, cells have room.
    var title = "Hidden text"

    @State private var isShowingDetails = false

    var body: some View {
        if let result = environment.redactions.result(for: attachment), result.isFlagged {
            Button {
                isShowingDetails = true
            } label: {
                Label(title, systemImage: RedactionFlagView.systemImage)
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                    .fixedSize()
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.orange)
            .help(result.summary)
            .accessibilityLabel(result.summary)
            .accessibilityHint("Shows what was found")
            .popover(isPresented: $isShowingDetails, arrowEdge: .bottom) {
                RedactionDetailsView(attachment: attachment, result: result)
            }
        }
    }

    nonisolated static let systemImage = "eye.trianglebadge.exclamationmark"
}

/// What the check found in one PDF, in plain words.
struct RedactionDetailsView: View {
    @Environment(AppEnvironment.self) private var environment

    let attachment: Attachment
    let result: RedactionCheckResult

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Hidden Text Under Redactions", systemImage: RedactionFlagView.systemImage)
                .font(.headline)
                .symbolRenderingMode(.hierarchical)

            Text("Text is still in the file under \(result.placeText), about \(result.hiddenCharacterCount) characters in all. It was covered, not removed, so anyone can select and copy it.")
                .fixedSize(horizontal: false, vertical: true)

            if !result.kindLines.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(result.kindLines, id: \.self) { line in
                        Text(line)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }

            Text("Check before you share this PDF. Custodian hasn't changed the file and doesn't show the covered text.")
                .fixedSize(horizontal: false, vertical: true)

            Text("Text hidden under pasted images or irregular shapes isn't detected, so a PDF without this flag isn't proven safe.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Text("Checked \(result.checkedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Check Again") {
                    environment.redactions.check(attachment, force: true)
                }
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 340)
    }
}

/// "Check Redactions Again", for a PDF's context menu.
struct RedactionCheckMenuItem: View {
    @Environment(AppEnvironment.self) private var environment

    let attachment: Attachment

    var body: some View {
        if attachment.category == .pdf {
            Button("Check Redactions Again") {
                environment.redactions.check(attachment, force: true)
            }
        }
    }
}
