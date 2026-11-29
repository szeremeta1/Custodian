//
//  ReportData.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The rows behind each report, built once from the requests in scope so
//  the on-screen preview, the CSV and the PDF always show the same rows
//  in the same order. Pure values: testable without views.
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

// MARK: - Fee Ledger

nonisolated struct FeeLedgerEntry: Identifiable, Sendable {
    let id: PersistentIdentifier
    let date: Date
    let recordedAt: Date
    let requestTitle: String
    let requestUID: UUID
    let agency: String
    let kind: FeeKind
    let amount: Decimal
    let note: String

    /// The entry's effect on money that changed hands: a refund comes
    /// back, so it is negative.
    var signedAmount: Decimal { kind == .refunded ? -amount : amount }

    /// Estimates are a quote, not money owed, so no total counts them.
    var countsTowardTotals: Bool { kind != .estimated }

    @MainActor
    static func entries(for requests: [RecordsRequest]) -> [FeeLedgerEntry] {
        requests
            .flatMap { request in
                request.feeList.map { fee in
                    FeeLedgerEntry(
                        id: fee.persistentModelID,
                        date: fee.incurredAt,
                        recordedAt: fee.createdAt,
                        requestTitle: request.displayTitle,
                        requestUID: request.uid,
                        agency: request.agency?.displayName ?? request.municipality,
                        kind: fee.kind,
                        amount: fee.amount,
                        note: fee.note
                    )
                }
            }
            .sorted(by: Self.newestFirst)
    }

    /// Newest first; entries on the same day keep the order they were
    /// recorded in, then fall back to the request, so the ledger never
    /// reshuffles between redraws or between preview and export.
    static func newestFirst(_ lhs: FeeLedgerEntry, _ rhs: FeeLedgerEntry) -> Bool {
        if lhs.date != rhs.date { return lhs.date > rhs.date }
        if lhs.recordedAt != rhs.recordedAt { return lhs.recordedAt > rhs.recordedAt }
        let order = lhs.requestTitle.localizedStandardCompare(rhs.requestTitle)
        if order != .orderedSame { return order == .orderedAscending }
        if lhs.requestUID != rhs.requestUID { return lhs.requestUID.uuidString < rhs.requestUID.uuidString }
        return lhs.kind.rawValue < rhs.kind.rawValue
    }
}

// MARK: - Monthly

nonisolated struct MonthlyReport: Sendable {
    let months: [MonthCount]
    /// Requests with no submitted date, which no month can count.
    let unsubmittedCount: Int
    /// Requests filed before the first month shown.
    let olderCount: Int

    nonisolated struct MonthCount: Sendable, Hashable {
        let month: Date
        let count: Int
    }

    var countedTotal: Int { months.reduce(0) { $0 + $1.count } }

    /// Why the months add up to less than the requests in scope, or nil
    /// when every request is counted.
    var exclusionNote: String? {
        var parts: [String] = []
        if unsubmittedCount > 0 {
            parts.append("\(unsubmittedCount) not yet submitted")
        }
        if olderCount > 0 {
            parts.append("\(olderCount) filed before \(months.first.map { $0.month.formatted(.dateTime.month(.wide).year()) } ?? "this period")")
        }
        guard !parts.isEmpty else { return nil }
        return "Not counted: " + parts.joined(separator: ", ") + "."
    }

    @MainActor
    init(requests: [RecordsRequest], now: Date = .now, calendar: Calendar = .current) {
        let perMonth = DashboardMetrics.perMonth(requests, endingAt: now, calendar: calendar)
        months = perMonth.map { MonthCount(month: $0.month, count: $0.count) }
        unsubmittedCount = requests.count(where: { $0.submittedAt == nil })
        let firstMonth = perMonth.first?.month ?? .distantPast
        olderCount = requests.count(where: { ($0.submittedAt ?? .distantFuture) < firstMonth })
    }
}

// MARK: - CSV values

/// Machine-readable numbers for spreadsheets: always "1234.50", never
/// "$1,234.5" or a locale's decimal comma.
nonisolated enum ReportCSV {
    static func money(_ amount: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter.string(from: amount as NSDecimalNumber) ?? "\(amount)"
    }

    static func oneDecimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }

    /// "2026-11": sorts, and every spreadsheet reads it as a month.
    static func month(_ date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", components.year ?? 0, components.month ?? 0)
    }

    static func date(_ date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
}

// MARK: - Scope

/// Which requests a report covers.
enum ReportScope: Hashable {
    case all
    /// Requests filed in no workspace, which no single workspace shows.
    case noWorkspace
    case workspace(Workspace)

    var displayName: String {
        switch self {
        case .all: "All Workspaces"
        case .noWorkspace: "No Workspace"
        case .workspace(let workspace): workspace.displayName
        }
    }

    func includes(_ request: RecordsRequest) -> Bool {
        switch self {
        case .all: true
        case .noWorkspace: request.workspace == nil
        case .workspace(let workspace): request.workspace == workspace
        }
    }
}
