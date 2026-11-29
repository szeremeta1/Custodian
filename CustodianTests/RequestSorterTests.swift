//
//  RequestSorterTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The All Requests sort orders, including the default (date submitted,
//  newest first) and "missing values sort last" in both directions.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Request sorting")
struct RequestSorterTests {
    private static let calendar = Calendar(identifier: .gregorian)

    private static func day(_ month: Int, _ day: Int) -> Date? {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day))
    }

    private static func row(
        _ id: String,
        submitted: Date?,
        due: Date? = nil,
        overdue: Int? = nil,
        agency: String = "",
        status: Int = 0,
        title: String? = nil
    ) -> RequestSortValues {
        RequestSortValues(
            submittedAt: submitted, dueDate: due, daysOverdue: overdue,
            agencyName: agency, statusOrder: status, registerID: id, title: title ?? id
        )
    }

    /// The order the list showed in the bug report, with its filing dates.
    private let reported: [RequestSortValues] = [
        row("R-019", submitted: day(7, 4), due: day(7, 15), agency: "Borough A", status: 9),
        row("R-018", submitted: day(7, 3), due: day(7, 14), overdue: 93, agency: "Borough B", status: 4),
        row("R-014", submitted: day(7, 1), due: day(7, 13), overdue: 94, agency: "Township C", status: 2),
        row("R-015", submitted: day(7, 3), due: day(7, 14), agency: "Tilden", status: 12),
        row("R-013", submitted: day(6, 29), due: day(7, 9), agency: "Borough D", status: 10),
        row("R-017", submitted: day(7, 3), due: day(7, 14), agency: "Township E", status: 13),
        row("R-090", submitted: day(11, 19), agency: "EPA", status: 13),
        row("R-076", submitted: day(11, 17), agency: "Broadcaster", status: 9),
        row("", submitted: nil, agency: "", status: 0, title: "Draft"),
    ]

    private func ids(_ sorter: RequestSorter) -> [String] {
        sorter.sorted(reported) { $0 }.map { $0.registerID.isEmpty ? $0.title : $0.registerID }
    }

    @Test("Default is date submitted, newest first; same-day ties by title; unsubmitted last")
    func defaultOrder() {
        #expect(RequestSorter.default == RequestSorter(key: .dateSubmitted, ascending: false))
        #expect(ids(.default) == ["R-090", "R-076", "R-019", "R-015", "R-017", "R-018", "R-014", "R-013", "Draft"])
    }

    @Test("Due date ascending puts the soonest first and undated requests last")
    func dueDate() {
        #expect(ids(RequestSorter(key: .dueDate, ascending: true))
                == ["R-013", "R-014", "R-015", "R-017", "R-018", "R-019", "R-090", "R-076", "Draft"])
    }

    @Test("Days overdue puts the most overdue first; requests that aren't late follow")
    func daysOverdue() {
        let sorted = ids(RequestSorter(key: .daysOverdue, ascending: false))
        #expect(Array(sorted.prefix(2)) == ["R-014", "R-018"])
        #expect(sorted.last == "Draft")
    }

    @Test("R-number sorts numerically, not as text, with unregistered requests last")
    func registerNumber() {
        #expect(ids(RequestSorter(key: .registerNumber, ascending: true))
                == ["R-013", "R-014", "R-015", "R-017", "R-018", "R-019", "R-076", "R-090", "Draft"])
        #expect(ids(RequestSorter(key: .registerNumber, ascending: false)).first == "R-090")
        #expect(RequestSortValues(submittedAt: nil, dueDate: nil, daysOverdue: nil, agencyName: "",
                                  statusOrder: 0, registerID: "R-100", title: "").registerNumber == 100)
    }

    @Test("Agency sorts A to Z with blank agencies last")
    func agency() {
        let sorted = ids(RequestSorter(key: .agency, ascending: true))
        #expect(sorted.first == "R-019")
        #expect(sorted.last == "Draft")
    }

    @Test("Status follows the status catalog's order")
    func status() {
        let sorted = ids(RequestSorter(key: .status, ascending: true))
        #expect(Array(sorted.prefix(3)) == ["Draft", "R-014", "R-018"])
    }

    @Test("Each sort key has a sensible default direction")
    func defaultDirections() {
        #expect(RequestSortKey.dateSubmitted.defaultAscending == false)
        #expect(RequestSortKey.daysOverdue.defaultAscending == false)
        #expect(RequestSortKey.dueDate.defaultAscending == true)
        #expect(RequestSortKey.agency.defaultAscending == true)
    }

    @Test("The chosen sort is remembered across launches")
    @MainActor
    func remembered() {
        let suite = "CustodianTests-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite) ?? .standard
        defer { store.removePersistentDomain(forName: suite) }
        #expect(AppSettings(store: store).requestSorter == .default)
        AppSettings(store: store).requestSorter = RequestSorter(key: .dueDate, ascending: true)
        #expect(AppSettings(store: store).requestSorter == RequestSorter(key: .dueDate, ascending: true))
    }
}
