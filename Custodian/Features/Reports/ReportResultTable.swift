//
//  ReportResultTable.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A report's rows as a native table. Clicking a column header sorts
//  the report itself (the engine sorts, then applies any top-N limit),
//  so the table, the export and the printout stay in the same order.
//

import AppKit
import SwiftUI

/// Sorting by one report column. The engine does the real sorting; this
/// only carries the user's header clicks into the report definition.
nonisolated struct ReportColumnComparator: SortComparator, Hashable, Sendable {
    var columnID: String
    var index: Int
    var order: SortOrder = .forward

    func compare(_ lhs: ReportResultRow, _ rhs: ReportResultRow) -> ComparisonResult {
        guard lhs.values.indices.contains(index), rhs.values.indices.contains(index) else { return .orderedSame }
        let result = ReportValue.ascending(lhs.values[index], rhs.values[index])
        guard order == .reverse else { return result }
        switch result {
        case .orderedAscending: return .orderedDescending
        case .orderedDescending: return .orderedAscending
        case .orderedSame: return .orderedSame
        }
    }
}

struct ReportResultTable: View {
    let result: ReportResult
    @Binding var definition: ReportDefinition
    let onOpen: (ReportResultRow) -> Void

    @State private var selection = Set<ReportResultRow.ID>()

    private var sortOrder: Binding<[ReportColumnComparator]> {
        Binding(
            get: {
                guard let column = definition.sortColumn,
                      let index = result.columns.firstIndex(where: { $0.id == column }) else { return [] }
                return [ReportColumnComparator(columnID: column, index: index, order: definition.sortAscending ? .forward : .reverse)]
            },
            set: { newValue in
                guard let first = newValue.first else {
                    definition.sortColumn = nil
                    return
                }
                definition.sortColumn = first.columnID
                definition.sortAscending = first.order == .forward
            }
        )
    }

    var body: some View {
        Table(of: ReportResultRow.self, selection: $selection, sortOrder: sortOrder) {
            TableColumnForEach(result.columns) { column in
                let index = result.columns.firstIndex(of: column) ?? 0
                TableColumn(column.title, sortUsing: ReportColumnComparator(columnID: column.id, index: index)) { row in
                    ReportCell(value: row.values.indices.contains(index) ? row.values[index] : .text(""),
                               column: column,
                               dotHex: index == 0 && definition.layout == .grouped ? row.colorHex : nil)
                }
                .width(min: column.isNumeric ? 60 : 90, ideal: Self.idealWidth(column))
            }
        } rows: {
            ForEach(result.rows) { row in
                TableRow(row)
            }
        }
        .contextMenu(forSelectionType: ReportResultRow.ID.self) { ids in
            if let row = rows(ids).first {
                Button(row.requestIDs.count == 1 && definition.layout != .grouped ? "Open Request" : "Show Requests") {
                    onOpen(row)
                }
                .disabled(row.requestIDs.isEmpty)
            }
        } primaryAction: { ids in
            if let row = rows(ids).first { onOpen(row) }
        }
    }

    private func rows(_ ids: Set<ReportResultRow.ID>) -> [ReportResultRow] {
        result.rows.filter { ids.contains($0.id) }
    }

    /// Wide enough for the column's kind of value and for its whole
    /// title, so headers like "Median Days to First Response" are not
    /// cut short until the user narrows them.
    static func idealWidth(_ column: ReportResultColumn) -> CGFloat {
        let content: CGFloat = switch column.kind {
        case .text: column.id == "group" || column.id == ReportField.title.rawValue || column.id == "detail" ? 260 : 150
        case .date: 110
        case .money: 100
        case .flag: 60
        default: 90
        }
        return max(content, headerWidth(column.title))
    }

    /// A header's title in the table header font, plus its padding and
    /// the sort arrow.
    static func headerWidth(_ title: String) -> CGFloat {
        let font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        return ((title as NSString).size(withAttributes: [.font: font]).width + 30).rounded(.up)
    }
}

private struct ReportCell: View {
    let value: ReportValue
    let column: ReportResultColumn
    let dotHex: String?

    var body: some View {
        HStack(spacing: 6) {
            if let dotHex {
                Circle()
                    .fill(Color(hex: dotHex))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            }
            if case .flag(let flag) = value {
                Image(systemName: flag ? "checkmark" : "minus")
                    .foregroundStyle(flag ? .primary : .tertiary)
                    .accessibilityLabel(flag ? "Yes" : "No")
            } else {
                Text(value.displayText)
                    .monospacedDigit()
                    .foregroundStyle(value.isBlank ? .tertiary : .primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .help(value.displayText)
            }
        }
        .frame(maxWidth: .infinity, alignment: column.isNumeric ? .trailing : .leading)
    }
}

// MARK: - Totals and notes

struct ReportFooterView: View {
    let result: ReportResult
    @State private var showsNotes = false

    private var totals: [(String, String)] {
        guard let totals = result.totals else { return [] }
        return zip(result.columns, totals.values).compactMap { column, value in
            guard !value.isBlank, !value.displayText.isEmpty else { return nil }
            return (column.title, value.displayText)
        }
    }

    private var totalsRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            if let first = totals.first {
                // The first total is the row label ("All 12 requests").
                Text(first.1)
                    .fontWeight(.semibold)
                ForEach(Array(totals.dropFirst().enumerated()), id: \.offset) { _, pair in
                    HStack(spacing: 4) {
                        Text(pair.0)
                            .foregroundStyle(.secondary)
                        Text(pair.1)
                            .monospacedDigit()
                    }
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("\(result.rows.count) row\(result.rows.count == 1 ? "" : "s")")
                    .foregroundStyle(.secondary)
            }
            if result.unlimitedRowCount > result.rows.count {
                Text("Showing \(result.rows.count) of \(result.unlimitedRowCount)")
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 16) {
                // Totals keep their full titles. When the window is too
                // narrow for all of them they scroll sideways and fade
                // at the edge, so a figure is never cut off mid-number.
                ViewThatFits(in: .horizontal) {
                    totalsRow
                    ScrollView(.horizontal) {
                        totalsRow
                            .padding(.trailing, 24)
                    }
                    .scrollIndicators(.never)
                    .mask {
                        LinearGradient(
                            stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                            startPoint: .leading, endPoint: .trailing
                        )
                    }
                }
                Spacer(minLength: 0)
                if !result.footnotes.isEmpty {
                    Button(showsNotes ? "Hide Notes" : "Notes", systemImage: "info.circle") {
                        withAnimation(.snappy) { showsNotes.toggle() }
                    }
                    .buttonStyle(.borderless)
                    .fixedSize()
                    .help("How these figures are counted")
                }
            }
            if showsNotes {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(result.footnotes, id: \.self) { note in
                        Text(note)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .transition(.opacity)
            }
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }
}
