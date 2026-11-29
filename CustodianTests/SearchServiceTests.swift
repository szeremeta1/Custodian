//
//  SearchServiceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Submitted date filters compare calendar days, not instants: the
//  date pickers carry whatever time of day they were created with.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Search")
@MainActor
struct SearchServiceTests {
    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func titles(after: Date?, before: Date?, in context: ModelContext) -> Set<String> {
        var filters = SearchFilters()
        filters.submittedAfter = after
        filters.submittedBefore = before
        let hits = SearchService.search(query: "", kinds: [.request], filters: filters, context: context)
        return Set(hits.map(\.title))
    }

    @Test("Submitted After/Before include every request filed on the chosen days")
    func submittedRangeIsInclusiveByCalendarDay() throws {
        // Hold the container: a context outlives it only as a dangling reference.
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        for (title, submitted) in [
            ("Morning of the first day", at(2026, 3, 2, 8, 15)),
            ("Evening of the last day", at(2026, 3, 9, 17, 45)),
            ("Day before the range", at(2026, 3, 1, 23, 30)),
            ("Day after the range", at(2026, 3, 10, 0, 5)),
        ] {
            let request = RecordsRequest(title: title)
            request.submittedAt = submitted
            context.insert(request)
        }
        try context.save()

        // The pickers start at "now"-ish times of day, e.g. 10:55.
        let found = titles(after: at(2026, 3, 2, 10, 55), before: at(2026, 3, 9, 10, 55), in: context)
        #expect(found == ["Morning of the first day", "Evening of the last day"])
    }
}
