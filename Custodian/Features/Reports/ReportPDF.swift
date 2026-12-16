//
//  ReportPDF.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A report typeset on US Letter pages: title block, the chart on the
//  first page, the rows paginated with the header repeated, totals and
//  notes at the end. Wide reports turn the page sideways. The paper, the
//  margins and the page furniture (headers, "Page X of Y", watermark,
//  page IDs) come from the printing profile; the print engine stamps them
//  on these pages, so paper matches the file.
//

import AppKit
import SwiftUI

enum ReportPDF {
    /// Columns past which a portrait page gets too cramped.
    static let portraitColumnLimit = 6

    static func isLandscape(_ result: ReportResult) -> Bool {
        result.columns.count > portraitColumnLimit
    }

    static func pageSize(for result: ReportResult, profile: PrintProfile = .standard) -> CGSize {
        profile.pageSize(landscape: isLandscape(result))
    }

    /// How much of a Letter page's usable height this profile leaves, against the
    /// half-inch margins the row counts below were set for.
    static func heightScale(for size: CGSize, margin: CGFloat) -> Double {
        Double((size.height - 2 * margin) / (PDFRenderer.letterSize.height - 72))
    }

    /// Row ranges for each page: fewer on the first page when the chart
    /// sits above the rows. Always at least one page.
    static func pageChunks(rowCount: Int, landscape: Bool, hasChart: Bool, heightScale: Double = 1) -> [Range<Int>] {
        let base = landscape ? 24 : 34
        let perPage = max(Int((Double(base) * min(heightScale, 1.25)).rounded(.down)), 8)
        let firstPage = max(hasChart ? perPage - (landscape ? 14 : 13) : perPage - 2, 3)
        guard rowCount > 0 else { return [0..<0] }
        var chunks: [Range<Int>] = [0..<min(firstPage, rowCount)]
        var start = chunks[0].upperBound
        while start < rowCount {
            chunks.append(start..<min(start + perPage, rowCount))
            start += perPage
        }
        return chunks
    }

    /// Average width of one 8.5-point character in the body, and one 8-point
    /// semibold character in the header, for sizing columns before they are drawn.
    private static let bodyCharacterWidth: CGFloat = 5.1
    private static let headerCharacterWidth: CGFloat = 5.4
    /// Space between columns, and padding at each edge of a row.
    static func columnSpacing(count: Int) -> CGFloat { count > 10 ? 3 : 6 }
    static let rowPadding: CGFloat = 8
    /// The smallest a wide table's type may shrink to, as a share of normal.
    static let smallestTypeScale: CGFloat = 0.8

    /// How a table is laid out: a width for every column and the type scale.
    struct ColumnLayout: Equatable {
        var widths: [CGFloat]
        var typeScale: CGFloat
    }

    /// A width for every column that fits `available` points, so none of them
    /// is squeezed to nothing: each column wants room for its longest value
    /// (never less than its header's longest word). A table too wide for the
    /// page first sets its type a little smaller, then lets text columns lose
    /// their tails, and only then shares the shortfall out evenly.
    static func columnLayout(columns: [ReportResultColumn], rows: [[String]], totals: [String]?, available: CGFloat) -> ColumnLayout {
        guard !columns.isEmpty else { return ColumnLayout(widths: [], typeScale: 1) }
        let gaps = columnSpacing(count: columns.count) * CGFloat(columns.count - 1)
        let room = max(available - gaps, 1)
        var minimum: [CGFloat] = []
        var natural: [CGFloat] = []
        var shrinkable: [Bool] = []
        for (index, column) in columns.enumerated() {
            var values = rows.map { index < $0.count ? $0[index] : "" }
            if let totals, index < totals.count { values.append(totals[index]) }
            let longestValue = values.map(\.count).max() ?? 0
            let longestWord = column.title.split(separator: " ").map(\.count).max() ?? 0
            // A cell may set its text up to 25% smaller to fit rather than lose letters.
            let word = CGFloat(longestWord) * headerCharacterWidth * 0.78 + 3
            let value = CGFloat(longestValue) * bodyCharacterWidth + 3
            let tightValue = CGFloat(longestValue) * bodyCharacterWidth * 0.8 + 3
            // A short figure or date never shrinks; a long text can lose its tail.
            let canLoseTail = !column.isNumeric && longestValue > 12
            minimum.append(canLoseTail ? max(word, min(value, 64)) : max(word, tightValue))
            natural.append(max(minimum[index], value))
            shrinkable.append(canLoseTail)
        }
        let sumMin = minimum.reduce(0, +)
        // Type shrinks only as far as needed, never past the floor.
        let typeScale = sumMin <= room ? 1 : max(min(room / sumMin, 1), smallestTypeScale)
        minimum = minimum.map { $0 * typeScale }
        natural = natural.map { $0 * typeScale }
        let scaledMin = minimum.reduce(0, +)
        let sumNatural = natural.reduce(0, +)
        if scaledMin >= room {
            return ColumnLayout(widths: minimum.map { $0 * room / scaledMin }, typeScale: typeScale)
        }
        if sumNatural >= room {
            let t = (room - scaledMin) / (sumNatural - scaledMin)
            return ColumnLayout(widths: zip(minimum, natural).map { $0 + ($1 - $0) * t }, typeScale: typeScale)
        }
        // Spare room goes to the text columns, in proportion to their text.
        let spare = room - sumNatural
        let flexible = columns.indices.filter { !columns[$0].isNumeric }
        let weight = flexible.reduce(CGFloat(0)) { $0 + natural[$1] }
        guard weight > 0 else {
            return ColumnLayout(widths: natural.map { $0 + spare / CGFloat(columns.count) }, typeScale: typeScale)
        }
        return ColumnLayout(widths: columns.indices.map { index in
            columns[index].isNumeric ? natural[index] : natural[index] + spare * natural[index] / weight
        }, typeScale: typeScale)
    }

    /// The report's pages, unstamped.
    static func render(_ result: ReportResult, subtitle: String, profile: PrintProfile = .standard) -> Data? {
        let size = pageSize(for: result, profile: profile)
        let landscape = size.width > size.height
        let margin = max(profile.clamped.margin, 43)
        let hasChart = ReportChartLayout.hasMarks(result, isPrinted: true)
        let chunks = pageChunks(rowCount: result.rows.count, landscape: landscape, hasChart: hasChart, heightScale: heightScale(for: size, margin: margin))
        let generated = result.generatedAt.formatted(date: .long, time: .shortened)
        let rows = result.displayRows
        let totals = result.totals.map { $0.values.map(\.displayText) }
        // Long notes get a page of their own rather than crowding rows.
        let notesOnOwnPage = result.footnotes.count > 6
        // One set of widths for every page, so the columns line up from page to page.
        let layout = columnLayout(columns: result.columns, rows: rows, totals: totals, available: size.width - 2 * margin - 2 * rowPadding)

        var pages: [AnyView] = chunks.enumerated().map { index, range in
            let isLast = index == chunks.count - 1
            return AnyView(
                ReportPDFPage(
                    title: result.title,
                    subtitle: "\(subtitle) · Generated \(generated)",
                    margin: margin
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        if index == 0, hasChart {
                            ReportChartView(result: result, isPrinted: true)
                                .frame(height: min(ReportChartLayout.height(for: result, isPrinted: true), landscape ? 190 : 210))
                        }
                        ReportPDFTable(
                            columns: result.columns,
                            rows: Array(rows[range]),
                            totals: isLast ? totals : nil,
                            layout: layout
                        )
                        if isLast, !notesOnOwnPage {
                            ReportPDFNotes(notes: result.footnotes)
                        }
                    }
                }
                // Printed on white paper, whatever the Mac's appearance.
                .environment(\.colorScheme, .light)
            )
        }
        if notesOnOwnPage {
            pages.append(AnyView(
                ReportPDFPage(title: "\(result.title): Notes", subtitle: subtitle, margin: margin) {
                    ReportPDFNotes(notes: result.footnotes)
                }
                .environment(\.colorScheme, .light)
            ))
        }
        return PDFRenderer.renderPages(pages, pageSize: size)
    }
}

// MARK: - Page pieces

private struct ReportPDFPage<Content: View>: View {
    let title: String
    let subtitle: String
    let margin: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.title2.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            content
            Spacer(minLength: 0)
        }
        .padding(margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.white)
    }
}

private struct ReportPDFTable: View {
    let columns: [ReportResultColumn]
    let rows: [[String]]
    let totals: [String]?
    let layout: ReportPDF.ColumnLayout

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(columns.map(\.title), style: .header)
            ForEach(Array(rows.enumerated()), id: \.offset) { index, values in
                row(values, style: .body)
                    .background(index.isMultiple(of: 2) ? Color.clear : Color.gray.opacity(0.06))
            }
            if let totals {
                Divider()
                row(totals, style: .total)
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
    }

    private enum Style { case header, body, total }

    private func row(_ values: [String], style: Style) -> some View {
        HStack(spacing: ReportPDF.columnSpacing(count: columns.count)) {
            ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                let value = index < values.count ? values[index] : ""
                Text(value)
                    .font(style == .header ? .system(size: 8 * layout.typeScale, weight: .semibold) : .system(size: 8.5 * layout.typeScale, weight: style == .total ? .semibold : .regular))
                    .foregroundStyle(style == .header ? .secondary : .primary)
                    .monospacedDigit()
                    .lineLimit(style == .header ? 2 : 1)
                    .minimumScaleFactor(0.75)
                    .truncationMode(.tail)
                    .multilineTextAlignment(column.isNumeric ? .trailing : .leading)
                    .frame(width: index < layout.widths.count ? layout.widths[index] : nil, alignment: column.isNumeric ? .trailing : .leading)
            }
        }
        .padding(.horizontal, ReportPDF.rowPadding)
        .padding(.vertical, style == .header ? 6 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(style == .header ? Color.gray.opacity(0.12) : Color.clear)
    }
}

private struct ReportPDFNotes: View {
    let notes: [String]

    var body: some View {
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(notes, id: \.self) { note in
                    Text(note)
                }
            }
            .font(.system(size: 8.5))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
