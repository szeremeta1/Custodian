//
//  MarkdownExportTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Markdown export's per-request tables stay tables whatever the
//  request's text contains.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Markdown export")
@MainActor
struct MarkdownExportTests {
    @Test("Pipes and line breaks in values never break a table row")
    func tableCellsAreEscaped() {
        let container = PersistenceController.makeInMemoryContainer()
        let catalog = StatusCatalog()
        catalog.load(from: container.mainContext)
        let request = RecordsRequest(title: "Fire | EMS run logs\nJanuary–March")
        request.confirmationNumber = "A|B"
        request.municipality = "Ocean\nTownship"
        container.mainContext.insert(request)

        let text = String(decoding: ExportService.markdownData([request], statusCatalog: catalog), as: UTF8.self)
        let lines = text.components(separatedBy: "\n")

        // The heading stays one line.
        #expect(lines.contains("## Fire \\| EMS run logs January–March"))
        // Every table row has exactly three unescaped pipes.
        let rows = lines.filter { $0.hasPrefix("| ") && !$0.hasPrefix("| ---") }
        #expect(!rows.isEmpty)
        for row in rows {
            let unescaped = row.indices.filter { index in
                row[index] == "|" && (index == row.startIndex || row[row.index(before: index)] != "\\")
            }
            #expect(unescaped.count == 3, "Broken row: \(row)")
        }
        #expect(rows.contains("| Confirmation | A\\|B |"))
        #expect(rows.contains("| Municipality | Ocean Township |"))
    }
}
