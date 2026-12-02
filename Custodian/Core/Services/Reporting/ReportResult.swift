//
//  ReportResult.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A report once run: its columns, rows, totals, chart and footnotes.
//  The screen, the PDF, the printout, the spreadsheet and the assistant
//  all read this one value, so they always show the same rows in the
//  same order.
//

import Foundation

nonisolated struct ReportResultColumn: Sendable, Hashable, Identifiable {
    /// The field, measure or event-field raw value, or "group".
    var id: String
    var title: String
    var kind: ReportValueKind
    /// What the figure means, for column help and footnotes.
    var help: String = ""

    var isNumeric: Bool { kind.isNumeric }
}

nonisolated struct ReportResultRow: Sendable, Identifiable, Hashable {
    var id: String
    var values: [ReportValue]
    /// The requests behind the row, so a row can open them.
    var requestIDs: [UUID]
    /// A status, outcome or deadline color for the row's chart mark.
    var colorHex: String?
}

nonisolated struct ReportChartPoint: Sendable, Identifiable, Hashable {
    var id: String
    var label: String
    var value: Double
    var colorHex: String?
    /// The group had nothing to measure (a median with no answers yet):
    /// the table shows a dash, and the chart must not draw it as zero.
    var isBlank = false
}

nonisolated struct ReportResult: Sendable {
    var definition: ReportDefinition
    var columns: [ReportResultColumn]
    var rows: [ReportResultRow]
    var totals: ReportResultRow?
    var footnotes: [String]
    var chart: [ReportChartPoint]
    var chartTitle: String
    var chartKind: ReportValueKind
    /// Requests the filter matched (a grouped report's rows can add up to
    /// more when a request falls in several groups).
    var matchedRequestCount: Int
    /// Rows before `limit` cut the list short.
    var unlimitedRowCount: Int
    var generatedAt: Date

    var isEmpty: Bool { rows.isEmpty }

    var title: String { definition.name }

    /// Header, rows, totals and footnotes as spreadsheet cells: plain
    /// numbers and ISO dates.
    func csvRows(calendar: Calendar = .current) -> [[String]] {
        var lines: [[String]] = [columns.map(\.title)]
        lines += rows.map { row in row.values.map { $0.csvText(calendar: calendar) } }
        if let totals {
            lines.append(totals.values.map { $0.csvText(calendar: calendar) })
        }
        if !footnotes.isEmpty {
            lines.append([])
            lines += footnotes.map { [$0] }
        }
        return lines
    }

    /// The same rows as display text, for the PDF and printing.
    var displayRows: [[String]] {
        rows.map { $0.values.map(\.displayText) }
    }
}
