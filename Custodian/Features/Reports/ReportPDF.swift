//
//  ReportPDF.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A report typeset on US Letter pages: title block, the chart on the
//  first page, the rows paginated with the header repeated, totals and
//  notes at the end. Wide reports turn the page sideways. Printing uses
//  the same PDF, so paper matches the file.
//

import AppKit
import PDFKit
import SwiftUI

enum ReportPDF {
    /// Columns past which a portrait page gets too cramped.
    static let portraitColumnLimit = 6

    static func pageSize(for result: ReportResult) -> CGSize {
        result.columns.count > portraitColumnLimit
            ? CGSize(width: PDFRenderer.letterSize.height, height: PDFRenderer.letterSize.width)
            : PDFRenderer.letterSize
    }

    /// Row ranges for each page: fewer on the first page when the chart
    /// sits above the rows. Always at least one page.
    static func pageChunks(rowCount: Int, landscape: Bool, hasChart: Bool) -> [Range<Int>] {
        let perPage = landscape ? 24 : 34
        let firstPage = hasChart ? perPage - (landscape ? 14 : 13) : perPage - 2
        guard rowCount > 0 else { return [0..<0] }
        var chunks: [Range<Int>] = [0..<min(firstPage, rowCount)]
        var start = chunks[0].upperBound
        while start < rowCount {
            chunks.append(start..<min(start + perPage, rowCount))
            start += perPage
        }
        return chunks
    }

    static func render(_ result: ReportResult, subtitle: String) -> Data? {
        let size = pageSize(for: result)
        let landscape = size.width > size.height
        let hasChart = ReportChartLayout.hasMarks(result, isPrinted: true)
        let chunks = pageChunks(rowCount: result.rows.count, landscape: landscape, hasChart: hasChart)
        let generated = result.generatedAt.formatted(date: .long, time: .shortened)
        let rows = result.displayRows
        let totals = result.totals.map { $0.values.map(\.displayText) }
        // Long notes get a page of their own rather than crowding rows.
        let notesOnOwnPage = result.footnotes.count > 6
        let pageCount = chunks.count + (notesOnOwnPage ? 1 : 0)

        var pages: [AnyView] = chunks.enumerated().map { index, range in
            let isLast = index == chunks.count - 1
            return AnyView(
                ReportPDFPage(
                    title: result.title,
                    subtitle: "\(subtitle) · Generated \(generated)",
                    pageNumber: index + 1,
                    pageCount: pageCount
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        if index == 0, hasChart {
                            ReportChartView(result: result, isPrinted: true)
                                .frame(height: min(ReportChartLayout.height(for: result, isPrinted: true), landscape ? 190 : 210))
                        }
                        ReportPDFTable(
                            columns: result.columns,
                            rows: Array(rows[range]),
                            totals: isLast ? totals : nil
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
                ReportPDFPage(title: "\(result.title): Notes", subtitle: subtitle, pageNumber: pageCount, pageCount: pageCount) {
                    ReportPDFNotes(notes: result.footnotes)
                }
                .environment(\.colorScheme, .light)
            ))
        }
        return PDFRenderer.renderPages(pages, pageSize: size)
    }

    /// Shows the standard print panel for a rendered report.
    static func print(_ data: Data, jobTitle: String) {
        guard let document = PDFDocument(data: data) else { return }
        let info = NSPrintInfo.shared.copy() as? NSPrintInfo ?? NSPrintInfo.shared
        if let page = document.page(at: 0) {
            let bounds = page.bounds(for: .mediaBox)
            info.orientation = bounds.width > bounds.height ? .landscape : .portrait
        }
        guard let operation = document.printOperation(for: info, scalingMode: .pageScaleToFit, autoRotate: true) else { return }
        operation.jobTitle = jobTitle
        if let window = NSApp.keyWindow {
            operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        } else {
            operation.run()
        }
    }
}

// MARK: - Page pieces

private struct ReportPDFPage<Content: View>: View {
    let title: String
    let subtitle: String
    let pageNumber: Int
    let pageCount: Int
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
            HStack {
                Text("Custodian")
                Spacer()
                Text("Page \(pageNumber) of \(pageCount)")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(36)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.white)
    }
}

private struct ReportPDFTable: View {
    let columns: [ReportResultColumn]
    let rows: [[String]]
    let totals: [String]?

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
        HStack(spacing: 8) {
            ForEach(Array(columns.enumerated()), id: \.offset) { index, column in
                let value = index < values.count ? values[index] : ""
                Text(value)
                    .font(style == .header ? .system(size: 8, weight: .semibold) : .system(size: 8.5, weight: style == .total ? .semibold : .regular))
                    .foregroundStyle(style == .header ? .secondary : .primary)
                    .monospacedDigit()
                    .lineLimit(style == .header ? 2 : 1)
                    .truncationMode(.tail)
                    .multilineTextAlignment(column.isNumeric ? .trailing : .leading)
                    .frame(maxWidth: column.isNumeric ? 70 : .infinity, alignment: column.isNumeric ? .trailing : .leading)
                    .layoutPriority(column.isNumeric ? 0 : 1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, style == .header ? 6 : 4)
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
