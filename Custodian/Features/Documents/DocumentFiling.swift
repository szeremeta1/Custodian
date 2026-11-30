//
//  DocumentFiling.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The review tray's actions on a document: confirm where an import put
//  it, file it on a request, start a new request from it, or send it back
//  to the Inbox.
//

import SwiftData
import SwiftUI

struct DocumentFilingMenu: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let attachment: Attachment
    @Binding var isChoosingRequest: Bool

    var body: some View {
        if attachment.needsReview, attachment.request != nil {
            Button("Confirm Request") {
                environment.importEngine.confirmPlacement(of: attachment, context: modelContext)
            }
        }
        Button(attachment.request == nil ? "File on Request…" : "Move to Another Request…") {
            isChoosingRequest = true
        }
        Button("New Request from Document") { newRequest() }
        if attachment.request != nil {
            Button("Move to Inbox") { file(on: nil) }
        }
    }

    private func newRequest() {
        let title = (attachment.fileName as NSString).deletingPathExtension
        let request = environment.workflow.createRequest(title: title, in: appState.selectedWorkspace, agency: nil, context: modelContext)
        file(on: request)
        appState.open(request)
    }

    private func file(on request: RecordsRequest?) {
        let engine = environment.importEngine
        let context = modelContext
        let target = attachment
        Task { await engine.file(target, on: request, context: context) }
    }
}

/// Picks the request a document belongs on.
struct FileDocumentSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \RecordsRequest.updatedAt, order: .reverse) private var requests: [RecordsRequest]

    let attachment: Attachment
    @State private var searchText = ""
    @State private var selection: RecordsRequest?

    private var matching: [RecordsRequest] {
        let open = requests.filter { !$0.isArchived }
        guard !searchText.isEmpty else { return open }
        return open.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(searchText)
                || $0.confirmationNumber.localizedCaseInsensitiveContains(searchText)
                || ($0.agency?.name.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("File “\(attachment.fileName)”")
                .font(.headline)
                .lineLimit(1)
                .padding()
            List(matching, selection: $selection) { request in
                VStack(alignment: .leading, spacing: 2) {
                    Text(request.displayTitle)
                    Text([request.agency?.name ?? "", request.confirmationNumber].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .tag(request)
            }
            .searchable(text: $searchText, placement: .toolbar, prompt: "Title, agency or number")
            Divider()
            HStack {
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("File") { file() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(selection == nil)
            }
            .padding()
        }
        .frame(width: 460, height: 480)
    }

    private func file() {
        guard let selection else { return }
        let engine = environment.importEngine
        let context = modelContext
        let target = attachment
        Task { await engine.file(target, on: selection, context: context) }
        dismiss()
    }
}
