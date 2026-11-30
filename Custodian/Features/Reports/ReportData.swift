//
//  ReportData.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Dashboard's Most-Requested Agencies rows: requests grouped by
//  agency identity. Pure values: testable without views. (Reports run
//  on the report engine in Core/Services/Reporting.)
//

import Foundation
import SwiftData

// MARK: - By Agency

nonisolated struct AgencyReportRow: Identifiable, Sendable {
    /// Grouped by identity, never by name: two agencies both called
    /// "Police Department" stay two rows.
    enum Key: Hashable, Sendable {
        case agency(PersistentIdentifier)
        case municipality(String)
        case unassigned
    }

    let id: Key
    var name: String
    let total: Int
    let open: Int
    /// Calendar days from submission to completion, averaged.
    let averageDays: Double?

    @MainActor
    static func rows(for requests: [RecordsRequest], statusCatalog: StatusCatalog) -> [AgencyReportRow] {
        var groups: [Key: [RecordsRequest]] = [:]
        var names: [Key: String] = [:]
        var locations: [Key: String] = [:]
        for request in requests {
            let key: Key
            if let agency = request.agency {
                key = .agency(agency.persistentModelID)
                names[key] = agency.displayName
                locations[key] = agency.locationSummary
            } else if !request.municipality.isEmpty {
                key = .municipality(request.municipality)
                names[key] = request.municipality
            } else {
                key = .unassigned
                names[key] = "Unassigned"
            }
            groups[key, default: []].append(request)
        }

        var rows = groups.map { key, items in
            let durations = items.compactMap(\.responseDurationDays)
            return AgencyReportRow(
                id: key,
                name: names[key] ?? "",
                total: items.count,
                open: items.count(where: { statusCatalog.isOpen($0.statusKey) }),
                averageDays: durations.isEmpty ? nil : Double(durations.reduce(0, +)) / Double(durations.count)
            )
        }

        // Rows that would read the same say where they differ.
        let nameCounts = Dictionary(rows.map { ($0.name, 1) }, uniquingKeysWith: +)
        for index in rows.indices where (nameCounts[rows[index].name] ?? 0) > 1 {
            switch rows[index].id {
            case .agency:
                if let location = locations[rows[index].id], !location.isEmpty,
                   location.caseInsensitiveCompare(rows[index].name) != .orderedSame {
                    rows[index].name += " (\(location))"
                }
            case .municipality:
                rows[index].name += " (no agency on file)"
            case .unassigned:
                break
            }
        }

        return rows.sorted { lhs, rhs in
            if lhs.total != rhs.total { return lhs.total > rhs.total }
            let order = lhs.name.localizedStandardCompare(rhs.name)
            if order != .orderedSame { return order == .orderedAscending }
            return String(describing: lhs.id) < String(describing: rhs.id)
        }
    }
}
