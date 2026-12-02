//
//  SearchServiceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Search Everything (⌘K): what a request is found by, and that no one
//  kind of record crowds the others out of the results.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Search")
@MainActor
struct SearchServiceTests {
    @Test("A request is found by its own text and by its tags")
    func requestsMatchTextAndTags() throws {
        // Hold the container: a context outlives it only as a dangling reference.
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let tagged = RecordsRequest(title: "Footage, March 3")
        let tag = Tag(name: "Body Cameras")
        context.insert(tagged)
        context.insert(tag)
        tagged.tags = [tag]
        context.insert(RecordsRequest(title: "Overtime ledger"))
        try context.save()

        let byTag = SearchService.search(query: "body cam", kinds: [.request], context: context)
        #expect(byTag.map(\.title) == ["Footage, March 3"])
        let byTitle = SearchService.search(query: " overtime ", kinds: [.request], context: context)
        #expect(byTitle.map(\.title) == ["Overtime ledger"])
        #expect(SearchService.search(query: "  ", kinds: [.request], context: context).isEmpty)
    }

    @Test("Each kind keeps its share of the results")
    func perKindLimit() throws {
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        for index in 1...5 {
            context.insert(RecordsRequest(title: "Payroll request \(index)"))
        }
        let agency = Agency(name: "Payroll Office")
        context.insert(agency)
        try context.save()

        let hits = SearchService.search(query: "payroll", kinds: Set(SearchHitKind.allCases), context: context, limitPerKind: 2)
        #expect(hits.count(where: { $0.kind == .request }) == 2)
        #expect(hits.count(where: { $0.kind == .agency }) == 1, "Five matching requests don't hide the agency")
        #expect(hits.map(\.kind) == [.request, .request, .agency], "Grouped by kind, requests first")
    }
}
