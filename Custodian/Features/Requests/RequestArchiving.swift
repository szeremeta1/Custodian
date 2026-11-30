//
//  RequestArchiving.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Archive and Unarchive as the user reaches them: the context menu, the
//  Request menu (⌃⌘A), the toolbar, and the banner on an archived
//  request. The change itself goes through RequestWorkflowService; this
//  only keeps the window's selection honest afterwards.
//

import SwiftData
import SwiftUI

// MARK: - Action

@MainActor
struct RequestArchiver {
    let environment: AppEnvironment
    let appState: AppState
    let context: ModelContext

    func archive(_ requests: [RecordsRequest]) {
        environment.workflow.archive(requests, context: context)
        deselectRequestsThatLeftTheList(requests)
    }

    func unarchive(_ requests: [RecordsRequest]) {
        environment.workflow.unarchive(requests, context: context)
        deselectRequestsThatLeftTheList(requests)
    }

    /// Requests that just moved out of the list on screen stop being
    /// selected, as a message does when Mail archives it.
    private func deselectRequestsThatLeftTheList(_ requests: [RecordsRequest]) {
        let scope = appState.sidebarSelection ?? .allRequests
        let ids = Set(requests.map(\.persistentModelID))
        appState.deselect { ids.contains($0.persistentModelID) && !scope.listIncludes($0) }
    }

    /// The Request menu's Archive and Unarchive for these requests: one of
    /// the two applies, depending on whether they're archived already.
    func commandActions(for requests: [RecordsRequest]) -> (archive: (() -> Void)?, unarchive: (() -> Void)?) {
        guard !requests.isEmpty else { return (nil, nil) }
        if requests.allSatisfy(\.isArchived) {
            return (nil, { unarchive(requests) })
        }
        return ({ archive(requests) }, nil)
    }
}

// MARK: - Menu item

/// Archive or Unarchive for a context menu or an Actions menu.
struct ArchiveMenuButton: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let requests: [RecordsRequest]

    var body: some View {
        let archiver = RequestArchiver(environment: environment, appState: appState, context: modelContext)
        if requests.allSatisfy(\.isArchived) {
            Button(requests.count == 1 ? "Unarchive" : "Unarchive \(requests.count) Requests") {
                archiver.unarchive(requests)
            }
        } else {
            Button(requests.count == 1 ? "Archive" : "Archive \(requests.count) Requests") {
                archiver.archive(requests)
            }
        }
    }
}

// MARK: - Toolbar

/// The detail toolbar's Archive / Unarchive button, as in Mail.
struct ArchiveToolbarButton: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    var body: some View {
        let archiver = RequestArchiver(environment: environment, appState: appState, context: modelContext)
        if request.isArchived {
            Button {
                archiver.unarchive([request])
            } label: {
                Label("Unarchive", systemImage: "tray.and.arrow.up")
            }
            .help("Unarchive (⌃⌘A): show this request in its lists, statistics and reminders again")
        } else {
            Button {
                archiver.archive([request])
            } label: {
                Label("Archive", systemImage: "archivebox")
            }
            .help("Archive (⌃⌘A): hide this request from lists, statistics and reminders without deleting it")
        }
    }
}

// MARK: - Banner

/// Says, at the top of an archived request, that it's archived and what
/// that means, with the way back.
struct ArchivedRequestBanner: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "archivebox.fill")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                Text("It doesn't appear in your lists, dashboard, reports or reminders. Nothing about it has changed.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Unarchive") {
                RequestArchiver(environment: environment, appState: appState, context: modelContext)
                    .unarchive([request])
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var title: String {
        guard let archivedAt = request.archivedAt else { return "Archived" }
        return "Archived \(archivedAt.custodianDateText)"
    }
}
