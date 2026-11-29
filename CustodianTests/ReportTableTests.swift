//
//  ReportTableTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Request Summary table's rows keep full text and sort sensibly.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Request summary table")
@MainActor
struct ReportTableTests {
    private func makeTestEnvironment() -> AppEnvironment {
        let suite = "CustodianTests-\(UUID().uuidString)"
        let store = UserDefaults(suiteName: suite) ?? .standard
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        return AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: store
        )
    }

    @Test("Rows carry the full title and agency, and undated rows sort last by due date")
    func rowsAndSorting() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let calendar = Calendar.current
        let longAgency = Agency(name: "A Very Long County Department of Public Works and Engineering (Records)")
        context.insert(longAgency)

        let long = environment.workflow.createRequest(
            title: "Historical vendor registration files and correspondence, 1990 to 2005",
            in: nil, agency: longAgency, context: context
        )
        environment.workflow.markSubmitted(long, on: try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 2))),
                                           method: .email, context: context)
        let early = environment.workflow.createRequest(title: "Early", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(early, on: try #require(calendar.date(from: DateComponents(year: 2026, month: 9, day: 1))),
                                           method: .email, context: context)
        let draft = environment.workflow.createRequest(title: "Draft", in: nil, agency: nil, context: context)

        let rows = [long, early, draft].map { RequestSummaryRow(request: $0, statusCatalog: environment.statusCatalog) }
        let longRow = try #require(rows.first)
        #expect(longRow.title == long.title)
        #expect(longRow.agency == longAgency.name)

        let byDue = rows.sorted(using: KeyPathComparator(\RequestSummaryRow.dueSortKey)).map(\.title)
        #expect(byDue == ["Early", long.title, "Draft"])
        let newestFirst = rows.sorted(using: KeyPathComparator(\RequestSummaryRow.submittedSortKey, order: .reverse)).map(\.title)
        #expect(newestFirst == [long.title, "Early", "Draft"])
        let byTitle = rows.sorted(using: KeyPathComparator(\RequestSummaryRow.title)).map(\.title)
        #expect(byTitle == ["Draft", "Early", long.title])
    }

    @Test("Rows that tie on the sorted column keep a fixed order")
    func tiesAreStable() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let sameDay = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 7, day: 3)))
        let requests = ["Charlie", "Alpha", "Bravo", "Alpha"].map { title in
            let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
            environment.workflow.markSubmitted(request, on: sameDay, method: .email, context: context)
            return request
        }
        let rows = requests.map { RequestSummaryRow(request: $0, statusCatalog: environment.statusCatalog) }
        let order = [KeyPathComparator(\RequestSummaryRow.submittedSortKey, order: .reverse)]

        let first = RequestSummaryRow.sorted(rows, using: order).map(\.id)
        let second = RequestSummaryRow.sorted(rows.reversed(), using: order).map(\.id)
        #expect(first == second)
        #expect(RequestSummaryRow.sorted(rows, using: order).map(\.title) == ["Alpha", "Alpha", "Bravo", "Charlie"])
    }
}
