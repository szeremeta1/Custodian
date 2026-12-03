//
//  BatchSheets.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The batch page's sheets: file every unfiled request at once, send the
//  request to more agencies, and rename the batch. Each is one step in
//  RequestWorkflowService, and one Undo.
//

import SwiftData
import SwiftUI

// MARK: - Mark Batch Submitted

struct BatchSubmitSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let batch: RequestBatch

    @State private var submittedOn = Date.now

    private var unfiled: [RecordsRequest] {
        environment.workflow.unfiledRequests(in: batch)
    }

    /// Each law among the unfiled requests, once, in the grid's order.
    private var lawIDs: [String] {
        var seen: [String] = []
        for request in unfiled where !seen.contains(request.lawID) {
            seen.append(request.lawID)
        }
        return seen
    }

    var body: some View {
        let count = unfiled.count
        SheetScaffold(
            title: "Mark Batch Submitted",
            confirmTitle: count == 1 ? "Mark 1 Request Submitted" : "Mark \(count) Requests Submitted",
            confirmDisabled: count == 0
        ) {
            Section {
                DatePicker("Date submitted", selection: $submittedOn, displayedComponents: .date)
            } footer: {
                Text("Requests already filed are left as they are. Each request keeps its own delivery method.")
            }

            Section("Response Due") {
                ForEach(lawIDs, id: \.self) { lawID in
                    LabeledContent(lawName(lawID)) {
                        if let due = environment.deadlineEngine.statutoryDueDate(forSubmissionOn: submittedOn, lawID: lawID) {
                            Text(due.custodianDateText)
                                .fontWeight(.medium)
                        } else {
                            Text("No fixed deadline")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        } onConfirm: {
            environment.workflow.markBatchSubmitted(batch, on: submittedOn, context: modelContext)
        }
    }

    private func lawName(_ lawID: String) -> String {
        environment.lawRegistry.law(id: lawID)?.terminology.statuteShortName ?? lawID
    }
}

// MARK: - Add Agencies

struct BatchAddAgenciesSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Agency.name) private var agencies: [Agency]

    let batch: RequestBatch

    @State private var chosen: Set<Agency?> = []

    /// Agencies the batch doesn't go to yet.
    private var available: [Agency] {
        let present = batch.requestList.compactMap(\.agency)
        return agencies.filter { agency in !present.contains { $0 === agency } }
    }

    private var recipients: [Agency] {
        available.filter { chosen.contains($0) }
    }

    /// New requests join the workspace the batch's requests are in.
    private var workspace: Workspace? {
        batch.requestsByAgency.first?.workspace
    }

    var body: some View {
        SheetScaffold(
            title: "Add Agencies",
            confirmTitle: recipients.count > 1 ? "Add \(recipients.count) Drafts" : "Add Draft",
            confirmDisabled: recipients.isEmpty
        ) {
            Section {
                SearchableMultiPicker(
                    title: "Agencies",
                    selection: $chosen,
                    emptyTitle: "Choose…",
                    choices: available.map { PickerChoice<Agency?>($0) },
                    prompt: "Search agencies"
                )
                BatchRecipientList(agencies: recipients, workspace: workspace) { agency in
                    chosen.remove(agency)
                }
            } footer: {
                Text("Each agency gets a draft with the batch's wording, under its own law.")
            }
        } onConfirm: {
            environment.workflow.addAgencies(recipients, to: batch, in: workspace, context: modelContext)
        }
    }
}

// MARK: - Edit Batch

struct BatchEditSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let batch: RequestBatch

    @State private var name = ""
    @State private var note = ""

    var body: some View {
        SheetScaffold(
            title: "Edit Batch",
            confirmTitle: "Save",
            confirmDisabled: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ) {
            Section {
                TextField("Name", text: $name)
                TextField("Note (optional)", text: $note, axis: .vertical)
                    .lineLimit(2...5)
            } footer: {
                Text("Renaming the batch leaves each request's own title alone.")
            }
        } onConfirm: {
            // Only an empty name can fail, and Save is disabled for one.
            _ = try? environment.workflow.updateBatch(batch, name: name, note: note, context: modelContext)
        }
        .onAppear {
            name = batch.name
            note = batch.note
        }
    }
}

// MARK: - New batch from a selection

private struct NewBatchNamePrompt: ViewModifier {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var name = ""

    func body(content: Content) -> some View {
        content.alert(
            "New Batch",
            isPresented: Binding(
                get: { !appState.requestsForNewBatch.isEmpty },
                set: { if !$0 { appState.requestsForNewBatch = [] } }
            )
        ) {
            TextField("Name", text: $name)
            Button("Create Batch") { create() }
            Button("Cancel", role: .cancel) { name = "" }
        } message: {
            let count = appState.requestsForNewBatch.count
            Text("Groups \(count == 1 ? "this request" : "these \(count) requests") so you can track and file them together. Nothing else about them changes.")
        }
    }

    private func create() {
        let requests = appState.requestsForNewBatch
        // An empty name leaves the requests as they were.
        if let batch = try? environment.workflow.groupIntoNewBatch(requests, name: name, context: modelContext) {
            appState.open(batch)
        }
        name = ""
    }
}

extension View {
    /// Asks for the name of a batch that groups `AppState.requestsForNewBatch`.
    func newBatchNamePrompt() -> some View {
        modifier(NewBatchNamePrompt())
    }
}

// MARK: - On a request

/// On a request's page: the batch it belongs to, and the way to it.
struct BatchMembershipRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(AppState.self) private var appState

    let batch: RequestBatch

    var body: some View {
        Button {
            appState.open(batch)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: SidebarItem.batchSystemImage)
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Part of the batch “\(batch.displayName)”")
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Text(environment.batches.progress(for: batch).summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .help("Show the batch’s grid")
        .accessibilityHint("Shows the batch")
    }
}
