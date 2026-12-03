//
//  BatchGridTable.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The batch's grid: one line per agency, with sortable, resizable
//  columns. Return or a double-click opens the request.
//

import SwiftUI

struct BatchGridTable: View {
    let rows: [BatchRow]
    let onOpen: (BatchRow) -> Void

    @State private var selection = Set<BatchRow.ID>()
    @State private var sortOrder = [KeyPathComparator(\BatchRow.agencyName, comparator: .localizedStandard)]

    private var sorted: [BatchRow] {
        rows.sorted(using: sortOrder)
    }

    var body: some View {
        Table(sorted, selection: $selection, sortOrder: $sortOrder) {
            identityColumns
            dateColumns
            resultColumns
        }
        .contextMenu(forSelectionType: BatchRow.ID.self) { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) {
                Button("Open Request") { onOpen(row) }
            }
        } primaryAction: { ids in
            if let row = rows.first(where: { ids.contains($0.id) }) {
                onOpen(row)
            }
        }
    }

    @TableColumnBuilder<BatchRow, KeyPathComparator<BatchRow>>
    private var identityColumns: some TableColumnContent<BatchRow, KeyPathComparator<BatchRow>> {
        TableColumn("Agency", value: \BatchRow.agencyName) { (row: BatchRow) in
            BatchTextCell(text: row.agencyName)
        }
        .width(min: 140, ideal: 220)
        TableColumn("Reference No.", value: \BatchRow.referenceNumber) { (row: BatchRow) in
            BatchTextCell(text: row.referenceNumber)
        }
        .width(min: 70, ideal: 100)
        TableColumn("Law", value: \BatchRow.lawName) { (row: BatchRow) in
            BatchTextCell(text: row.lawName)
        }
        .width(min: 50, ideal: 70)
        TableColumn("Progress", value: \BatchRow.stageSortKey) { (row: BatchRow) in
            BatchStageCell(row: row)
        }
        .width(min: 110, ideal: 170)
    }

    @TableColumnBuilder<BatchRow, KeyPathComparator<BatchRow>>
    private var dateColumns: some TableColumnContent<BatchRow, KeyPathComparator<BatchRow>> {
        TableColumn("Filed", value: \BatchRow.filedSortKey) { (row: BatchRow) in
            BatchTextCell(text: row.filedOn?.custodianDateText ?? "")
        }
        .width(min: 80, ideal: 100)
        TableColumn("Due", value: \BatchRow.dueSortKey) { (row: BatchRow) in
            BatchTextCell(text: row.dueOn?.custodianDateText ?? "")
        }
        .width(min: 80, ideal: 100)
        TableColumn("Answered", value: \BatchRow.answeredSortKey) { (row: BatchRow) in
            BatchTextCell(text: row.answeredOn?.custodianDateText ?? "")
        }
        .width(min: 80, ideal: 100)
    }

    @TableColumnBuilder<BatchRow, KeyPathComparator<BatchRow>>
    private var resultColumns: some TableColumnContent<BatchRow, KeyPathComparator<BatchRow>> {
        TableColumn("Pages", value: \BatchRow.pages.pageCount) { (row: BatchRow) in
            BatchTextCell(text: Self.pagesText(row.pages), isNumeric: true)
        }
        .width(min: 70, ideal: 130)
        TableColumn("Charged", value: \BatchRow.fees.billed) { (row: BatchRow) in
            BatchTextCell(text: Self.moneyText(row.fees.billed), isNumeric: true)
        }
        .width(min: 70, ideal: 90)
        TableColumn("Owed", value: \BatchRow.fees.outstanding) { (row: BatchRow) in
            BatchTextCell(text: Self.moneyText(row.fees.outstanding), isNumeric: true)
        }
        .width(min: 70, ideal: 90)
    }

    /// "212 of 240" (released of all pages); blank with no pages recorded.
    static func pagesText(_ pages: ReleaseTotals) -> String {
        guard pages.pageCount > 0 else { return "" }
        return "\(pages.releasedInFull + pages.releasedInPart) of \(pages.pageCount)"
    }

    /// Blank for nothing, so the eye lands on the agencies that charged.
    static func moneyText(_ amount: Decimal) -> String {
        amount == 0 ? "" : amount.formatted(.currency(code: "USD"))
    }
}

// MARK: - Cells

/// One line of text that truncates, with the whole value on hover.
private struct BatchTextCell: View {
    let text: String
    var isNumeric = false

    var body: some View {
        Text(text.isEmpty ? "—" : text)
            .monospacedDigit()
            .foregroundStyle(text.isEmpty ? .tertiary : .primary)
            .lineLimit(1)
            .truncationMode(.tail)
            .help(text)
            .frame(maxWidth: .infinity, alignment: isNumeric ? .trailing : .leading)
            .accessibilityLabel(text.isEmpty ? "None" : text)
    }
}

/// Where the request stands, in words and a symbol; an overdue one says
/// by how many business days, as the deadline engine counts them.
private struct BatchStageCell: View {
    let row: BatchRow

    private var text: String {
        if row.stage == .overdue, let days = row.businessDaysOverdue {
            return "Overdue \(days) business day\(days == 1 ? "" : "s")"
        }
        if row.stage == .resolved {
            return row.statusName
        }
        return row.stage.displayName
    }

    var body: some View {
        Label {
            Text(text)
                .lineLimit(1)
                .truncationMode(.tail)
        } icon: {
            Image(systemName: row.stage.systemImage)
                .foregroundStyle(tint)
        }
        .help("\(text) · \(row.statusName)")
    }

    private var tint: AnyShapeStyle {
        switch row.stage {
        case .overdue: AnyShapeStyle(.red)
        case .resolved: AnyShapeStyle(.green)
        case .replied: AnyShapeStyle(.tint)
        case .notFiled, .waiting: AnyShapeStyle(.secondary)
        }
    }
}
