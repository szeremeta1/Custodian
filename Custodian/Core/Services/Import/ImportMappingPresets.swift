//
//  ImportMappingPresets.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Column mappings the user settled on, remembered per spreadsheet layout
//  (its set of headers), so next month's export from the same tracker
//  maps itself the way it was mapped last time.
//

import Foundation

nonisolated struct ImportMappingPresets: Codable, Sendable, Equatable {
    /// Layout key → field raw value → column index.
    var layouts: [String: [String: Int]] = [:]

    /// The same headers in any order and spelling of case and spacing.
    static func layoutKey(for headers: [String]) -> String {
        headers.map { $0.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .joined(separator: "|")
    }

    func mapping(for headers: [String]) -> ImportMapping? {
        guard let stored = layouts[Self.layoutKey(for: headers)] else { return nil }
        var mapping = ImportMapping()
        for (raw, column) in stored {
            if let field = ImportField(rawValue: raw), column < headers.count { mapping.columns[field] = column }
        }
        return mapping
    }

    mutating func remember(_ mapping: ImportMapping, for headers: [String]) {
        layouts[Self.layoutKey(for: headers)] = Dictionary(
            mapping.columns.map { ($0.key.rawValue, $0.value) }
        ) { first, _ in first }
    }
}
