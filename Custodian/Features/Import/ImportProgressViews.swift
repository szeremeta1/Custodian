//
//  ImportProgressViews.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Progress while documents are read or filed (cancelable; what's filed
//  before a cancel stays and can be undone), and the summary at the end.
//

import SwiftUI

struct DocumentProgressView: View {
    let progress: DocumentImportProgress
    let isFiling: Bool

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: isFiling ? "tray.and.arrow.down" : "doc.text.magnifyingglass")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .font(.largeTitle)
            Text(isFiling ? "Filing documents" : "Reading documents")
                .font(.title3.weight(.semibold))
            ProgressView(value: progress.fractionComplete)
                .frame(maxWidth: 360)
            Text(statusLine)
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Text(progress.currentName.isEmpty ? " " : progress.currentName)
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: 420)
            Button("Stop") { progress.cancel() }
                .help(isFiling ? "Documents already filed stay; undo the import to take them back." : "Nothing has been filed yet.")
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    private var statusLine: String {
        isFiling
            ? "\(progress.imported.formatted()) of \(progress.total.formatted())"
            : "\(progress.examined.formatted()) of \(progress.found.formatted()) read"
    }
}

struct ImportFinishedView: View {
    @Environment(AppState.self) private var appState
    let batch: ImportBatch?
    let close: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: batch?.state == .cancelled ? "stop.circle" : "checkmark.circle")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.tint)
                .font(.system(.largeTitle))
            Text(batch?.state == .cancelled ? "Import stopped" : "Import complete")
                .font(.title3.weight(.semibold))
            if let batch {
                Text(batch.countsSummary)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                if batch.needsReview > 0 {
                    Button("Review \(batch.needsReview.formatted()) Documents") {
                        appState.documentLibrary.reviewFilter = .needsReview
                        appState.sidebarSelection = .documents
                        close()
                    }
                }
                if !batch.failureLog.isEmpty {
                    DisclosureGroup("\(batch.failures.formatted()) couldn’t be imported") {
                        ScrollView {
                            Text(batch.failureLog)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 120)
                    }
                    .frame(maxWidth: 440)
                }
                Text("Edit → Undo takes the whole import back. So does Revert in File → Import History.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
