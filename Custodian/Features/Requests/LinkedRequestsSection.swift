//
//  LinkedRequestsSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The requests a request is linked to: the one it follows up on,
//  resubmits, narrows or appeals, and the ones that do the same to it.
//  Each row opens the other request, so a chain can be walked end to end.
//

import SwiftData
import SwiftUI

struct LinkedRequestsSection: View {
    let request: RecordsRequest
    @State private var isLinking = false

    var body: some View {
        let linked = request.linkedRequests
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DetailSectionHeader(title: "Linked Requests", systemImage: "link")
                Button {
                    isLinking = true
                } label: {
                    Label("Link Request", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                }
                .controlSize(.small)
                .help("Link this request to the one it follows up on, resubmits, narrows or appeals")
            }

            if !linked.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(linked.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            Divider()
                        }
                        LinkedRequestRow(item: item)
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .sheet(isPresented: $isLinking) { LinkRequestSheet(request: request) }
    }
}

// MARK: - Row

private struct LinkedRequestRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let item: LinkedRequest

    var body: some View {
        Button {
            appState.open(item.other)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.link.kind.systemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        if !item.other.registerID.isEmpty {
                            ReferenceNumberChip(number: item.other.registerID)
                        }
                        Text(item.other.displayTitle)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    if !item.link.note.isEmpty {
                        Text(item.link.note)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                StatusBadgeView(statusKey: item.other.statusKey)
                    .fixedSize()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Open “\(item.other.displayTitle)”")
        .accessibilityLabel("\(item.label) \(item.other.displayTitle)")
        .accessibilityHint("Opens that request")
        .contextMenu {
            Button("Open Request") {
                appState.open(item.other)
            }
            Button("Remove Link") {
                environment.workflow.removeLink(item.link, context: modelContext)
            }
        }
    }
}

// MARK: - Sheet

/// Links the request on screen to another: "this request is a follow-up
/// of that one".
struct LinkRequestSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    @State private var kind: RequestLinkKind = .followUp
    @State private var other: RecordsRequest?
    @State private var note = ""

    /// Why the chosen request can't be linked, if it can't.
    private var problem: String? {
        guard let other else { return nil }
        if other === request { return RequestLinkError.sameRequest.errorDescription }
        if request.link(with: other) != nil { return RequestLinkError.alreadyLinked.errorDescription }
        return nil
    }

    var body: some View {
        SheetScaffold(title: "Link Request", confirmTitle: "Link", confirmDisabled: other == nil || problem != nil) {
            Picker("This request is", selection: $kind) {
                ForEach(RequestLinkKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            RequestPicker(title: "Request", selection: $other, noneTitle: "Choose a Request")
            if let problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            TextField("Note (optional)", text: $note)
        } onConfirm: {
            guard let other, problem == nil else { return }
            do {
                try environment.workflow.linkRequests(request, to: other, kind: kind, note: note, context: modelContext)
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
