//
//  ImportHistoryView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  File → Import History: every import, what it brought in, and Revert,
//  which takes back exactly what that import added or filled in.
//

import SwiftData
import SwiftUI

struct ImportHistoryView: View {
    static let windowID = "import-history"

    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ImportBatch.startedAt, order: .reverse) private var batches: [ImportBatch]

    @State private var confirming: ImportBatch?
    @State private var reverting: Set<UUID> = []

    var body: some View {
        Group {
            if batches.isEmpty {
                ContentUnavailableView(
                    "No Imports Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Spreadsheets, documents and email you bring in are listed here, each with a way to take it back.")
                )
            } else {
                List(batches) { batch in
                    ImportHistoryRow(batch: batch, isReverting: reverting.contains(batch.uid)) {
                        confirming = batch
                    }
                }
            }
        }
        .navigationTitle("Import History")
        .confirmationDialog(
            "Revert “\(confirming?.sourceSummary ?? "")”?",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            presenting: confirming
        ) { batch in
            Button("Revert Import", role: .destructive) { revert(batch) }
        } message: { batch in
            Text("Takes back what this import brought in (\(batch.countsSummary.lowercased())), deletes the files it stored, and empties the fields it filled in. Nothing else changes.")
        }
    }

    private func revert(_ batch: ImportBatch) {
        reverting.insert(batch.uid)
        let engine = environment.importEngine
        let context = modelContext
        Task {
            await engine.revert(batch, context: context)
            if batch.uid.uuidString == environment.settings.sampleDataBatchID { environment.settings.sampleDataBatchID = "" }
            reverting.remove(batch.uid)
        }
    }
}

private struct ImportHistoryRow: View {
    let batch: ImportBatch
    let isReverting: Bool
    let revert: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: batch.kind == .requests ? "tablecells" : "folder")
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(batch.sourceSummary).font(.headline)
                Text("\(batch.startedAt.formatted(date: .abbreviated, time: .shortened)) · \(batch.countsSummary)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if batch.state != .completed {
                    Text(stateText).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if isReverting {
                ProgressView().controlSize(.small)
            } else if batch.state != .reverted, batch.state != .running {
                Button("Revert…", action: revert)
            }
        }
        .padding(.vertical, 4)
    }

    private var stateText: String {
        switch batch.state {
        case .running: "Still running, or stopped by a quit. It carries on next time Custodian opens."
        case .cancelled: "Stopped before the end. What was filed is kept."
        case .reverted: "Reverted \(batch.revertedAt?.formatted(date: .abbreviated, time: .shortened) ?? "")."
        case .completed: ""
        }
    }
}
