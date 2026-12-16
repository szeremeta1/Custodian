//
//  PrintDocument.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What a surface wants on paper, as plain values: a title and a list of
//  blocks. The paginator sets the blocks on pages; the stamper adds the
//  page furniture. Builders for each surface (letter, case file, cover
//  sheet, agency summary, document index) live beside this file.
//

import Foundation

nonisolated enum PrintDocumentKind: String, Sendable, CaseIterable {
    case letter
    case caseFile
    case coverSheet
    case agencySummary
    case documentIndex
    case report
    case stampedDocument

    var displayName: String {
        switch self {
        case .letter: "Letter"
        case .caseFile: "Case File"
        case .coverSheet: "Cover Sheet"
        case .agencySummary: "Agency Summary"
        case .documentIndex: "Document Index"
        case .report: "Report"
        case .stampedDocument: "Document"
        }
    }
}

nonisolated struct PrintTable: Equatable, Sendable {
    struct Column: Equatable, Sendable {
        var title: String
        /// Share of the table's width; the columns are scaled to fill it.
        var weight: Double
        var alignsRight = false
    }
    var columns: [Column]
    var rows: [[String]]
}

nonisolated enum PrintBlock: Equatable, Sendable {
    /// 1 = page title, 2 = section, 3 = sub-section.
    case heading(String, level: Int)
    case paragraph(String)
    /// A letter's body: line breaks and blank lines kept exactly.
    case letterBody(String)
    /// Label and value pairs; a long value wraps under its own column.
    case keyValues([PrintKeyValue])
    case table(PrintTable)
    case bullets([String])
    /// Small gray text.
    case note(String)
    case rule
    case space(Double)
    case pageBreak
}

nonisolated struct PrintKeyValue: Equatable, Sendable {
    var label: String
    var value: String
}

nonisolated struct PrintDocument: Equatable, Sendable {
    var kind: PrintDocumentKind
    /// The job's name in the print queue, the PDF's title and `{{TITLE}}`.
    var title: String
    /// `{{REFERENCE}}` in headers and footers: a request's reference or confirmation number.
    var reference = ""
    /// `{{AGENCY}}`.
    var agency = ""
    var blocks: [PrintBlock]
    var landscape = false
    /// The letterhead block above the first page's content.
    var usesLetterhead = true

    /// Words that appear on the printout, for tests and for a quick
    /// "is anything in here" check.
    var allText: String {
        blocks.map { block -> String in
            switch block {
            case .heading(let text, _), .paragraph(let text), .letterBody(let text), .note(let text): text
            case .keyValues(let pairs): pairs.map { "\($0.label) \($0.value)" }.joined(separator: "\n")
            case .table(let table): ([table.columns.map(\.title)] + table.rows).map { $0.joined(separator: " ") }.joined(separator: "\n")
            case .bullets(let items): items.joined(separator: "\n")
            case .rule, .space, .pageBreak: ""
            }
        }.joined(separator: "\n")
    }
}
