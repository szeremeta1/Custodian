//
//  SearchablePickerTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The searchable picker that replaces screen-filling pop-up menus: what
//  typing matches, the order matches come in, what the list shows before
//  anything is typed, and the shortcuts derived from the library.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Searchable picker matching")
struct ChoiceSearchTests {
    @Test("Typing ignores case and accents")
    func foldsCaseAndAccents() {
        #expect(ChoiceSearch.rank(query: "pena", title: "Borough of Peña") != nil)
        #expect(ChoiceSearch.rank(query: "MAPLE", title: "Township of Maplewood") != nil)
    }

    @Test("Every typed word must match, in any order")
    func allWordsAnyOrder() {
        #expect(ChoiceSearch.rank(query: "police newark", title: "Newark Police Department") == .wordPrefix)
        #expect(ChoiceSearch.rank(query: "newark fire", title: "Newark Police Department") == nil)
    }

    @Test("Initials find an agency, with or without the small words")
    func initials() {
        #expect(ChoiceSearch.rank(query: "fbi", title: "Federal Bureau of Investigation") == .wordPrefix)
        #expect(ChoiceSearch.rank(query: "doj", title: "U.S. Department of Justice") == .wordPrefix)
        #expect(ChoiceSearch.rank(query: "dj", title: "U.S. Department of Justice") == nil)
        #expect(ChoiceSearch.rank(query: "xyz", title: "Federal Bureau of Investigation") == nil)
    }

    @Test("A title that starts with the text beats one that only contains it")
    func ranksPrefixFirst() {
        let names = ["East Orange", "Orange", "South Orange Village", "Storage Authority"]
        let ranked = ChoiceSearch.ranked(names, query: "orange", title: { $0 })
        #expect(ranked == ["Orange", "East Orange", "South Orange Village"])
        #expect(ChoiceSearch.ranked(names, query: "rage", title: { $0 }) == ["Storage Authority"])
    }

    @Test("Subtitle and keywords match, after title matches")
    func extrasRankLast() {
        #expect(ChoiceSearch.rank(query: "essex", title: "Township of Maplewood", extras: ["Maplewood, Essex"]) == .extras)
        #expect(ChoiceSearch.rank(query: "552", title: "Texas Public Information Act", extras: ["Tex. Gov't Code ch. 552"]) == .extras)
    }

    @Test("An empty search keeps everything in its original order")
    func emptyQuery() {
        #expect(ChoiceSearch.ranked(["b", "a"], query: "  ", title: { $0 }) == ["b", "a"])
    }
}

@Suite("Searchable picker rows")
struct PickerRowsTests {
    private let none = PickerChoice<String?>(value: nil, title: "None")
    private let choices = ["Bayonne", "Hoboken", "Jersey City", "Newark"].map { PickerChoice<String?>(value: $0, title: $0) }

    @Test("Before typing: pinned rows, then the suggestions, then everything")
    func idleLayout() {
        let rows = PickerRows(pinned: [none], suggested: [choices[3]], choices: choices, query: "")
        #expect(rows.ordered.map(\.title) == ["None", "Newark", "Bayonne", "Hoboken", "Jersey City", "Newark"])
        #expect(rows.suggested.count == 1)
        // A suggestion repeats a row of the full list; the two stay distinct.
        #expect(Set(rows.ordered.map(\.id)).count == rows.ordered.count)
    }

    @Test("Typing drops the suggestions and filters pinned rows too")
    func searchingLayout() {
        let rows = PickerRows(pinned: [none], suggested: [choices[3]], choices: choices, query: "new")
        #expect(rows.suggested.isEmpty)
        #expect(rows.ordered.map(\.title) == ["Newark"])
        #expect(PickerRows(pinned: [none], suggested: [], choices: choices, query: "no").ordered.map(\.title) == ["None"])
    }

    @Test("The list opens on the current value, or the first row without one")
    func initialRow() {
        let rows = PickerRows(pinned: [none], suggested: [choices[3]], choices: choices, query: "")
        #expect(rows.initialRow { $0 == "Hoboken" }?.title == "Hoboken")
        #expect(rows.initialRow { $0 == "Newark" }?.section == .suggested)
        #expect(rows.initialRow { $0 == "Trenton" }?.title == "None")
    }
}

@MainActor
@Suite("Searchable picker suggestions")
struct ChoiceSuggestionsTests {
    private let container = PersistenceController.makeInMemoryContainer()
    private var context: ModelContext { container.mainContext }

    private func request(_ title: String, agency: Agency? = nil, law: String = NewJerseyOPRA.lawID, minutesAgo: Double) -> RecordsRequest {
        let request = RecordsRequest()
        request.title = title
        request.agency = agency
        request.lawID = law
        request.updatedAt = Date(timeIntervalSinceReferenceDate: 800_000_000 - minutesAgo * 60)
        context.insert(request)
        return request
    }

    private func agency(_ name: String) -> Agency {
        let agency = Agency(name: name)
        context.insert(agency)
        return agency
    }

    @Test("Recent agencies follow the latest work, each agency once")
    func recentAgencies() {
        let newark = agency("Newark"), hoboken = agency("Hoboken"), bayonne = agency("Bayonne")
        let requests = [
            request("old", agency: bayonne, minutesAgo: 90),
            request("newest", agency: hoboken, minutesAgo: 1),
            request("no agency", minutesAgo: 2),
            request("again", agency: hoboken, minutesAgo: 3),
            request("middle", agency: newark, minutesAgo: 30),
        ]
        #expect(ChoiceSuggestions.recentAgencies(in: requests).map(\.name) == ["Hoboken", "Newark", "Bayonne"])
        #expect(ChoiceSuggestions.recentAgencies(in: requests, limit: 2).map(\.name) == ["Hoboken", "Newark"])
    }

    @Test("Recent requests are newest first and skip the archive")
    func recentRequests() {
        let archived = request("archived", minutesAgo: 1)
        archived.archivedAt = .now
        let requests = [request("b", minutesAgo: 20), archived, request("a", minutesAgo: 10)]
        #expect(ChoiceSuggestions.recentRequests(in: requests).map(\.title) == ["a", "b"])
    }

    @Test("Laws in use are ordered by how many requests file under them")
    func lawsInUse() {
        let requests = [
            request("1", law: FederalFOIA.lawID, minutesAgo: 1),
            request("2", law: NewJerseyOPRA.lawID, minutesAgo: 2),
            request("3", law: NewJerseyOPRA.lawID, minutesAgo: 3),
        ]
        #expect(ChoiceSuggestions.lawsInUse(by: requests) == [NewJerseyOPRA.lawID, FederalFOIA.lawID])
        #expect(ChoiceSuggestions.lawsInUse(by: []).isEmpty)
    }

    @Test("The law list people scan is alphabetical and complete")
    func alphabeticalLaws() {
        let registry = LawRegistry.standard()
        let names = registry.alphabetical.map(\.displayName)
        #expect(names.count == registry.all.count)
        #expect(names == names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }
}
