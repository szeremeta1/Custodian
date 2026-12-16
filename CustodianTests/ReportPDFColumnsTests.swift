//
//  ReportPDFColumnsTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Every report table, as a PDF and as a printout, shows every column it
//  has: a header and a value in each cell, not only the first column.
//  All records are invented.
//

import Foundation
import PDFKit
import Testing
@testable import Custodian

@Suite("Report PDFs: every column is on the page")
@MainActor
struct ReportPDFColumnsTests {
    /// Text of the first PDF page, with the positions of each column's header.
    private func firstPageText(_ data: Data) throws -> String {
        let document = try #require(PDFDocument(data: data))
        return document.string ?? ""
    }

    @Test("Outcomes: counts, percent and median days are printed beside each outcome")
    func outcomesColumns() throws {
        let fixture = ReportFixture()
        let definition = try #require(ReportLibrary.all.first { $0.name == "Outcomes" })
        let result = fixture.environment.reporting.run(definition, requests: fixture.requests, asOf: fixture.now)
        #expect(result.columns.count > 1)
        let data = try #require(ReportPDF.render(result, subtitle: "Test"))
        let text = try firstPageText(data)
        for column in result.columns.dropFirst() {
            // Headers may wrap onto two lines; the first word is enough to know the column is there.
            let first = String(column.title.split(whereSeparator: { " -".contains($0) }).first ?? "")
            #expect(text.contains(first), "column \(column.title) is missing from the PDF")
        }
        #expect(text.contains("Median"))
        // Every figure of the first row is on the page.
        for value in try #require(result.displayRows.first).dropFirst() where value != "—" && !value.isEmpty {
            #expect(text.contains(value), "value \(value) is missing")
        }
    }

    @Test("Every report in the library prints all of its columns, as PDF and as printout")
    func everyReport() throws {
        let fixture = ReportFixture()
        let printing = fixture.environment.printing
        var problems: [String] = []
        for definition in ReportLibrary.all {
            let result = fixture.environment.reporting.run(definition, requests: fixture.requests, asOf: fixture.now)
            guard !result.rows.isEmpty else { continue }
            let pdf = try #require(ReportPDF.render(result, subtitle: "Test"), "no PDF for \(definition.id)")
            let printed = try #require(printing.render(printing.reportJob(result: result, subtitle: "Test", name: definition.name))?.data, "no printout for \(definition.id)")
            for (label, data) in [("pdf", pdf), ("printed", printed)] {
                let text = try firstPageText(data)
                for column in result.columns {
                    let first = String(column.title.split(whereSeparator: { " -".contains($0) }).first ?? "")
                    if !text.contains(first) { problems.append("\(definition.id) [\(label)]: header \(column.title) missing") }
                }
                // A column whose every cell is blank is a column that was lost on the way.
                for (index, column) in result.columns.enumerated() {
                    let cells = result.displayRows.map { index < $0.count ? $0[index] : "" }
                    let shown = cells.filter { !$0.isEmpty && $0 != "—" && $0.count <= 6 }
                    if let sample = shown.first, !text.contains(sample) {
                        problems.append("\(definition.id) [\(label)]: column \(column.title) value \(sample) missing")
                    }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
    }
}
