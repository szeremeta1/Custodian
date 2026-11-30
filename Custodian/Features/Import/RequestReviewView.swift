//
//  RequestReviewView.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The dry run: what importing would do, row by row. Rows that only look
//  like a request already here wait for a decision; nothing is guessed.
//

import SwiftData
import SwiftUI

struct RequestReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var model: ImportFlowModel

    var body: some View {
        let titles = Dictionary(model.engine.existingRequestSummaries(context: modelContext).map { ($0.uid, $0.title) }) { a, _ in a }
        let rows = model.plan?.rows ?? []
        List {
            Section {
                ImportCountsSummary(counts: model.counts)
            }
            rowSection("Needs your review", rows.filter { if case .review = $0.suggestion { true } else { false } }, titles)
            rowSection("Updates to requests already here", rows.filter { if case .merge = $0.suggestion { true } else { false } }, titles)
            rowSection("Skipped", rows.filter { if case .skip(let reason) = $0.suggestion { reason != .blank } else { false } }, titles)
        }
    }

    @ViewBuilder
    private func rowSection(_ title: String, _ rows: [PlannedRequestRow], _ titles: [UUID: String]) -> some View {
        if !rows.isEmpty {
            Section(title) {
                ForEach(rows) { row in
                    ReviewRow(row: row, titles: titles, decision: $model.decisions[row.index])
                }
            }
        }
    }
}

struct ImportCountsSummary: View {
    let counts: RequestImportCounts

    var body: some View {
        HStack(spacing: 24) {
            count(counts.add, "Will add", "plus.circle")
            count(counts.update, "Will update", "arrow.triangle.2.circlepath")
            count(counts.skip, "Will skip", "minus.circle")
            count(counts.needsReview, "Needs review", "questionmark.circle")
        }
        .padding(.vertical, 4)
    }

    private func count(_ value: Int, _ label: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(value.formatted(), systemImage: symbol)
                .font(.title2.weight(.semibold))
                .symbolRenderingMode(.hierarchical)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ReviewRow: View {
    let row: PlannedRequestRow
    let titles: [UUID: String]
    @Binding var decision: RequestRowDecision?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.values.title.isEmpty ? "Row \(row.sheetRowNumber)" : row.values.title)
                Text("Row \(row.sheetRowNumber) · \(row.reason)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Action", selection: $decision) {
                Text(defaultLabel).tag(RequestRowDecision?.none)
                Text("Import as New").tag(RequestRowDecision?.some(.add))
                Text("Skip").tag(RequestRowDecision?.some(.skip))
                ForEach(candidates, id: \.self) { uid in
                    Text("Fill in “\(titles[uid] ?? "request")”").tag(RequestRowDecision?.some(.merge(uid)))
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private var candidates: [UUID] {
        switch row.suggestion {
        case .review(let uids): uids
        case .merge(let uid, _): [uid]
        default: []
        }
    }

    private var defaultLabel: String {
        switch row.suggestion {
        case .review: "Decide Later (Skip)"
        case .merge: "Fill Empty Fields"
        case .skip: "Skip"
        case .add: "Import"
        }
    }
}
