//
//  CSV.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Minimal, dependency-free RFC 4180 CSV reading and writing, used by the
//  import and export pipelines.
//

import Foundation

nonisolated enum CSV {
    /// Parses CSV text into rows of fields. Handles quoted fields, escaped
    /// quotes (""), embedded newlines, and both LF and CRLF line endings.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var field = ""
        var insideQuotes = false
        var iterator = text.makeIterator()
        var pending: Character?

        func endField() {
            currentRow.append(field)
            field = ""
        }

        func endRow() {
            endField()
            // Skip rows that are entirely empty (trailing newline artifacts).
            if !(currentRow.count == 1 && currentRow[0].isEmpty) {
                rows.append(currentRow)
            }
            currentRow = []
        }

        while let character = pending ?? iterator.next() {
            pending = nil

            if insideQuotes {
                if character == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" {
                            field.append("\"")
                        } else {
                            insideQuotes = false
                            pending = next
                        }
                    } else {
                        insideQuotes = false
                    }
                } else if character == "\r\n" {
                    // Swift treats CRLF as one grapheme cluster; normalize.
                    field.append("\n")
                } else {
                    field.append(character)
                }
                continue
            }

            switch character {
            case "\"" where field.isEmpty:
                insideQuotes = true
            case ",":
                endField()
            case "\r\n", "\r", "\n":
                // CRLF arrives as a single Character in Swift strings.
                endRow()
            default:
                field.append(character)
            }
        }

        if !field.isEmpty || !currentRow.isEmpty {
            endRow()
        }
        return rows
    }

    /// Encodes rows as CSV text with CRLF line endings.
    static func encode(_ rows: [[String]]) -> String {
        rows.map { row in
            row.map(escape).joined(separator: ",")
        }
        .joined(separator: "\r\n")
    }

    private static func escape(_ field: String) -> String {
        if field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return field
    }
}
