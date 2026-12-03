//
//  ReleaseLedgerSection.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The release ledger on a request: for each response, how many pages
//  came in full, how many came redacted and how many were withheld, with
//  the running totals and the share withheld underneath.
//

import SwiftData
import SwiftUI

struct ReleaseLedgerSection: View {
    let request: RecordsRequest
    @State private var isRecording = false

    var body: some View {
        let entries = request.releasesByDate
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                DetailSectionHeader(title: "Pages Released", systemImage: "doc.on.doc")
                Button {
                    isRecording = true
                } label: {
                    Label("Record Release", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                }
                .controlSize(.small)
                .help("Record how many pages a response released in full, released in part and withheld")
            }

            if !entries.isEmpty {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        ReleaseEntryRow(entry: entry)
                        Divider()
                    }
                    HStack {
                        Text("Total")
                            .font(.callout.weight(.medium))
                        Spacer()
                        Text(request.releaseTotals.summary)
                            .font(.callout.weight(.semibold))
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .sheet(isPresented: $isRecording) { ReleaseSheet(request: request, entry: nil) }
    }
}

// MARK: - Row

private struct ReleaseEntryRow: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let entry: ReleaseEntry

    @State private var isEditing = false
    @State private var isConfirmingDelete = false

    private var countsText: String {
        "\(entry.pagesReleasedInFull.formatted()) in full · \(entry.pagesReleasedInPart.formatted()) in part · \(entry.pagesWithheld.formatted()) withheld"
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(countsText)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 8)
            Text(entry.receivedOn.custodianDateText)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .contextMenu {
            Button("Edit Release…") {
                isEditing = true
            }
            Button("Delete Release…", role: .destructive) {
                isConfirmingDelete = true
            }
        }
        .sheet(isPresented: $isEditing) {
            if let request = entry.request {
                ReleaseSheet(request: request, entry: entry)
            }
        }
        .confirmationDialog("Delete this release?", isPresented: $isConfirmingDelete) {
            Button("Delete Release", role: .destructive) {
                environment.workflow.deleteRelease(entry, context: modelContext)
            }
        } message: {
            Text("The page counts for \(entry.receivedOn.custodianDateText) are removed from the ledger. Its timeline entry is kept.")
        }
    }
}

// MARK: - Sheet

/// Records a release, or corrects one already in the ledger.
struct ReleaseSheet: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext

    let request: RecordsRequest
    /// The ledger line being corrected; nil to add one.
    let entry: ReleaseEntry?

    @State private var receivedOn: Date
    @State private var inFull: Int
    @State private var inPart: Int
    @State private var withheld: Int
    @State private var note: String

    init(request: RecordsRequest, entry: ReleaseEntry?) {
        self.request = request
        self.entry = entry
        _receivedOn = State(initialValue: entry?.receivedOn ?? .now)
        _inFull = State(initialValue: entry?.pagesReleasedInFull ?? 0)
        _inPart = State(initialValue: entry?.pagesReleasedInPart ?? 0)
        _withheld = State(initialValue: entry?.pagesWithheld ?? 0)
        _note = State(initialValue: entry?.note ?? "")
    }

    private var isValid: Bool {
        inFull >= 0 && inPart >= 0 && withheld >= 0 && inFull + inPart + withheld > 0
    }

    var body: some View {
        SheetScaffold(
            title: entry == nil ? "Record Release" : "Edit Release",
            confirmTitle: entry == nil ? "Record" : "Save",
            confirmDisabled: !isValid
        ) {
            DatePicker("Received", selection: $receivedOn, displayedComponents: .date)
            Section {
                TextField("Released in full", value: $inFull, format: .number)
                TextField("Released in part", value: $inPart, format: .number)
                    .help("Pages released with redactions")
                TextField("Withheld", value: $withheld, format: .number)
            } header: {
                Text("Pages")
            } footer: {
                Text("Count a page once: released whole, released with redactions, or held back entirely.")
            }
            TextField("Note (optional)", text: $note, prompt: Text("e.g. Second rolling release"))
        } onConfirm: {
            do {
                if let entry {
                    try environment.workflow.updateRelease(
                        entry, receivedOn: receivedOn, pagesReleasedInFull: inFull, pagesReleasedInPart: inPart,
                        pagesWithheld: withheld, note: note, context: modelContext
                    )
                } else {
                    try environment.workflow.recordRelease(
                        receivedOn: receivedOn, pagesReleasedInFull: inFull, pagesReleasedInPart: inPart,
                        pagesWithheld: withheld, note: note, to: request, context: modelContext
                    )
                }
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }
}
