//
//  RequestSorter.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Sort orders for request lists. Pure ordering over values the caller
//  supplies (deadline assessments, status order), so it is testable
//  without views. Requests missing the sorted-on value (no due date, no
//  reference number, not yet submitted) always sort last, in either direction —
//  as Finder does with empty columns.
//

import Foundation

nonisolated enum RequestSortKey: String, CaseIterable, Identifiable, Sendable {
    case dateSubmitted = "date-submitted"
    case dueDate = "due-date"
    case daysOverdue = "days-overdue"
    case agency
    case status
    case referenceNumber = "reference-number"

    /// Raw values earlier builds stored, mapped to today's keys.
    static func stored(_ raw: String) -> RequestSortKey? {
        RequestSortKey(rawValue: raw) ?? (raw == "register-number" ? .referenceNumber : nil)
    }

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .dateSubmitted: "Date Submitted"
        case .dueDate: "Due Date"
        case .daysOverdue: "Days Overdue"
        case .agency: "Agency"
        case .status: "Status"
        case .referenceNumber: "Reference No."
        }
    }

    /// The direction a person usually wants when picking this key: newest
    /// submissions, soonest deadlines, most overdue, A to Z.
    var defaultAscending: Bool {
        switch self {
        case .dateSubmitted, .daysOverdue, .referenceNumber: false
        case .dueDate, .agency, .status: true
        }
    }
}

/// The values a request is sorted by, captured once per request.
nonisolated struct RequestSortValues: Sendable {
    var submittedAt: Date?
    var dueDate: Date?
    /// Business days overdue, nil when the request isn't overdue.
    var daysOverdue: Int?
    var agencyName: String
    var statusOrder: Int
    /// The request's reference number; empty when it has none.
    var referenceNumber: String = ""
    var title: String
}

nonisolated struct RequestSorter: Sendable, Equatable {
    var key: RequestSortKey
    var ascending: Bool

    static let `default` = RequestSorter(key: .dateSubmitted, ascending: false)

    /// Sorts any items by the values extracted from each, so callers keep
    /// their own model types.
    func sorted<Item>(_ items: [Item], values: (Item) -> RequestSortValues) -> [Item] {
        let keyed = items.map { (item: $0, values: values($0)) }
        return keyed
            .sorted { areInIncreasingOrder($0.values, $1.values) }
            .map(\.item)
    }

    func areInIncreasingOrder(_ lhs: RequestSortValues, _ rhs: RequestSortValues) -> Bool {
        if let result = primaryOrder(lhs, rhs) { return result }
        // Ties: newest submission first, then title, so the order is stable.
        if let result = Self.compareOptional(lhs.submittedAt, rhs.submittedAt, ascending: false) { return result }
        return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }

    private func primaryOrder(_ lhs: RequestSortValues, _ rhs: RequestSortValues) -> Bool? {
        switch key {
        case .dateSubmitted:
            Self.compareOptional(lhs.submittedAt, rhs.submittedAt, ascending: ascending)
        case .dueDate:
            Self.compareOptional(lhs.dueDate, rhs.dueDate, ascending: ascending)
        case .daysOverdue:
            Self.compareOptional(lhs.daysOverdue, rhs.daysOverdue, ascending: ascending)
        case .referenceNumber:
            Self.compareNames(lhs.referenceNumber, rhs.referenceNumber, ascending: ascending)
        case .status:
            lhs.statusOrder == rhs.statusOrder ? nil : (lhs.statusOrder < rhs.statusOrder) == ascending
        case .agency:
            Self.compareNames(lhs.agencyName, rhs.agencyName, ascending: ascending)
        }
    }

    /// nil means "equal — fall through to the tie-breaks".
    private static func compareOptional<Value: Comparable>(_ lhs: Value?, _ rhs: Value?, ascending: Bool) -> Bool? {
        switch (lhs, rhs) {
        case (nil, nil): nil
        case (nil, _): false
        case (_, nil): true
        case let (left?, right?): left == right ? nil : (left < right) == ascending
        }
    }

    /// Natural order ("R-9" before "R-10"), blanks last either way.
    private static func compareNames(_ lhs: String, _ rhs: String, ascending: Bool) -> Bool? {
        switch (lhs.isEmpty, rhs.isEmpty) {
        case (true, true): return nil
        case (true, false): return false
        case (false, true): return true
        case (false, false):
            let order = lhs.localizedStandardCompare(rhs)
            return order == .orderedSame ? nil : (order == .orderedAscending) == ascending
        }
    }
}
