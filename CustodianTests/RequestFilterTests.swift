//
//  RequestFilterTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The request list's filter bar and smart lists: what each criterion
//  matches, how criteria combine, that Overdue and Due This Week come
//  from the deadline agenda, and that smart lists survive the settings,
//  a backup and a relaunch.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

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

// MARK: - Matching

@Suite("Request filter: matching")
struct RequestFilterMatchingTests {
    private static let calendar = Calendar.current

    private static func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 10, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private static let now = at(2026, 12, 2)

    private func matches(_ filter: RequestFilter, _ values: RequestFilterValues) -> Bool {
        filter.matches(values, asOf: Self.now, calendar: Self.calendar)
    }

    @Test("An empty filter matches everything")
    func emptyMatchesEverything() {
        let filter = RequestFilter()
        #expect(filter.isEmpty)
        #expect(matches(filter, RequestFilterValues()))
        #expect(matches(filter, RequestFilterValues(statusKey: "denied", isOpen: false)))
    }

    @Test("Quick filters: open, closed, drafts, due this week, overdue, follow-up due")
    func quickFilters() {
        let open = RequestFilterValues(statusKey: BuiltInStatus.submitted.rawValue, isOpen: true)
        let closed = RequestFilterValues(statusKey: BuiltInStatus.completed.rawValue, isOpen: false)
        let draft = RequestFilterValues(statusKey: BuiltInStatus.draft.rawValue, isOpen: true)
        let ready = RequestFilterValues(statusKey: BuiltInStatus.readyToSubmit.rawValue, isOpen: true)

        #expect(matches(RequestFilter(show: .open), open))
        #expect(!matches(RequestFilter(show: .open), closed))
        #expect(matches(RequestFilter(show: .closed), closed))
        #expect(!matches(RequestFilter(show: .closed), open))
        #expect(matches(RequestFilter(show: .drafts), draft))
        #expect(matches(RequestFilter(show: .drafts), ready))
        #expect(!matches(RequestFilter(show: .drafts), open))

        #expect(matches(RequestFilter(show: .dueSoon), RequestFilterValues(isDueThisWeek: true)))
        #expect(!matches(RequestFilter(show: .dueSoon), RequestFilterValues(isOverdue: true)))
        #expect(matches(RequestFilter(show: .overdue), RequestFilterValues(isOverdue: true)))
        #expect(!matches(RequestFilter(show: .overdue), RequestFilterValues(isDueThisWeek: true)))
        #expect(matches(RequestFilter(show: .followUpDue), RequestFilterValues(isFollowUpDue: true)))
        #expect(!matches(RequestFilter(show: .followUpDue), RequestFilterValues()))
    }

    @Test("Within one criterion any value matches; across criteria all must")
    func anyWithinAllAcross() {
        var filter = RequestFilter()
        filter.statusKeys = ["denied", "appealed"]
        filter.lawIDs = [NewJerseyOPRA.lawID]

        #expect(matches(filter, RequestFilterValues(statusKey: "denied", lawID: NewJerseyOPRA.lawID)))
        #expect(matches(filter, RequestFilterValues(statusKey: "appealed", lawID: NewJerseyOPRA.lawID)))
        #expect(!matches(filter, RequestFilterValues(statusKey: "submitted", lawID: NewJerseyOPRA.lawID)))
        #expect(!matches(filter, RequestFilterValues(statusKey: "denied", lawID: FederalFOIA.lawID)))
    }

    @Test("Agency: only requests filed with one of the chosen agencies")
    func agency() {
        var filter = RequestFilter()
        filter.agencyKeys = ["agency-aaa", "agency-bbb"]
        #expect(matches(filter, RequestFilterValues(agencyKey: "agency-bbb")))
        #expect(!matches(filter, RequestFilterValues(agencyKey: "agency-ccc")))
        #expect(!matches(filter, RequestFilterValues(agencyKey: nil)))
    }

    @Test("Tags match whatever their capitalization")
    func tags() {
        var filter = RequestFilter()
        filter.tags = ["Police", "budget"]
        #expect(matches(filter, RequestFilterValues(tags: ["police"])))
        #expect(matches(filter, RequestFilterValues(tags: ["Schools", "Budget"])))
        #expect(!matches(filter, RequestFilterValues(tags: ["Schools"])))
        #expect(!matches(filter, RequestFilterValues(tags: [])))
    }

    @Test("County, municipality and assignee match part of the name, any case")
    func places() {
        var filter = RequestFilter()
        filter.county = " essex "
        #expect(matches(filter, RequestFilterValues(county: "Essex County")))
        #expect(!matches(filter, RequestFilterValues(county: "Hudson")))

        filter = RequestFilter()
        filter.municipality = "new"
        #expect(matches(filter, RequestFilterValues(municipality: "Newark")))
        #expect(!matches(filter, RequestFilterValues(municipality: "Trenton")))

        filter = RequestFilter()
        filter.assignedTo = "pat"
        #expect(matches(filter, RequestFilterValues(assignedTo: "Pat Example")))
        #expect(!matches(filter, RequestFilterValues(assignedTo: "")))
    }

    @Test("Date Filed includes every request filed on the first and last chosen days")
    func dateFiledIsInclusiveByCalendarDay() {
        // The pickers carry a time of day, e.g. 10:55; the range is whole days.
        var filter = RequestFilter()
        filter.dateFiled = .custom(start: Self.at(2026, 3, 2, 10, 55), end: Self.at(2026, 3, 9, 10, 55))

        #expect(matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 3, 2, 8, 15))))
        #expect(matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 3, 9, 17, 45))))
        #expect(!matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 3, 1, 23, 30))))
        #expect(!matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 3, 10, 0, 5))))
        #expect(!matches(filter, RequestFilterValues(submittedAt: nil)), "A draft has no filed date")
    }

    @Test("A running range moves with today")
    func runningDateRange() {
        var filter = RequestFilter()
        filter.dateFiled = .last30Days
        // Today is day 30 of the range; 30 days back is outside it.
        #expect(matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 12, 2, 23, 0))))
        #expect(matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 11, 3, 0, 30))))
        #expect(!matches(filter, RequestFilterValues(submittedAt: Self.at(2026, 11, 2, 23, 30))))
    }

    @Test("Has Fees and Records Received")
    func toggles() {
        var filter = RequestFilter()
        filter.hasFees = true
        #expect(matches(filter, RequestFilterValues(hasFees: true)))
        #expect(!matches(filter, RequestFilterValues(hasFees: false)))

        filter = RequestFilter()
        filter.hasRecordsReceived = true
        #expect(matches(filter, RequestFilterValues(hasRecordsReceived: true)))
        #expect(!matches(filter, RequestFilterValues(hasRecordsReceived: false)))
    }

    @Test("Search text narrows whatever the criteria leave")
    func searchText() {
        var filter = RequestFilter(show: .open)
        filter.text = "  body camera "
        #expect(matches(filter, RequestFilterValues(isOpen: true, searchableText: "Body Camera footage, March")))
        #expect(!matches(filter, RequestFilterValues(isOpen: true, searchableText: "Overtime records")))
        #expect(!matches(filter, RequestFilterValues(isOpen: false, searchableText: "Body camera footage")))
    }
}

// MARK: - The filter as a value

@Suite("Request filter: criteria and storage")
struct RequestFilterValueTests {
    private func fullFilter() -> RequestFilter {
        var filter = RequestFilter(show: .overdue)
        filter.statusKeys = ["submitted"]
        filter.agencyKeys = ["agency-aaa"]
        filter.lawIDs = [NewJerseyOPRA.lawID]
        filter.tags = ["Police"]
        filter.county = "Essex"
        filter.municipality = "Newark"
        filter.assignedTo = "Pat"
        filter.dateFiled = .thisYear
        filter.hasFees = true
        filter.hasRecordsReceived = true
        filter.text = "footage"
        return filter
    }

    @Test("Every criterion reports when it is set, and clears")
    func setAndClear() {
        var filter = fullFilter()
        #expect(filter.activeCriteria == RequestFilterCriterion.allCases)
        for criterion in RequestFilterCriterion.allCases {
            filter.clear(criterion)
            #expect(!filter.isSet(criterion))
        }
        #expect(filter.activeCriteria.isEmpty)
        #expect(!filter.isEmpty, "The quick filter and search text are still set")
        filter.show = .all
        filter.text = "  "
        #expect(filter.isEmpty)
    }

    @Test("Filters that select the same requests compare equal once normalized")
    func normalized() {
        var first = RequestFilter()
        first.statusKeys = ["denied", "appealed"]
        first.tags = ["Police", "budget"]
        first.county = "Essex "
        var second = RequestFilter()
        second.statusKeys = ["appealed", "denied", "denied"]
        second.tags = ["BUDGET", "police"]
        second.county = "Essex"
        #expect(first != second)
        #expect(first.normalized == second.normalized)
    }

    @Test("A filter round-trips through JSON, custom dates included")
    func codableRoundTrip() throws {
        var filter = fullFilter()
        let start = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 2)))
        let end = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 3, day: 9)))
        filter.dateFiled = .custom(start: start, end: end)

        let lists = [SmartList(name: "Overdue in Essex", filter: filter)]
        let decoded = SmartList.decode(SmartList.encode(lists))
        #expect(decoded == lists)
    }

    @Test("Missing fields and values a newer build wrote fall back to “any”")
    func tolerantDecoding() throws {
        let json = #"[{"id":"7F1B6A52-0B7C-4B55-9A63-2D0D0C6F7A11","name":"From the future","filter":{"show":"snoozed","statusKeys":["denied"],"dateFiled":{"nextDecade":{}},"somethingNew":true}},{"id":"11111111-2222-3333-4444-555555555555"}]"#
        let lists = SmartList.decode(json)
        try #require(lists.count == 2)
        #expect(lists[0].name == "From the future")
        #expect(lists[0].filter.show == .all)
        #expect(lists[0].filter.statusKeys == ["denied"])
        #expect(lists[0].filter.dateFiled == .allTime)
        #expect(lists[1].displayName == SmartList.untitledName)
        #expect(lists[1].filter.isEmpty)
    }

    @Test("Unreadable settings are no smart lists, not a crash")
    func garbage() {
        #expect(SmartList.decode("").isEmpty)
        #expect(SmartList.decode("not json").isEmpty)
        #expect(SmartList.encode([]).isEmpty)
    }
}

// MARK: - The service

@Suite("Request filter: service and smart lists")
@MainActor
struct RequestFilterServiceTests {
    private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 10)))
    }

    private func titles(_ requests: [RecordsRequest]) -> Set<String> {
        Set(requests.map(\.title))
    }

    @Test("Overdue and Due This Week are the deadline agenda's answers")
    func deadlineFiltersAgreeWithAgenda() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try day(2026, 11, 29)

        var all: [RecordsRequest] = []
        for (title, filed) in [
            ("Months late", try day(2026, 7, 3)),
            ("Weeks late", try day(2026, 10, 1)),
            ("Due next week", try day(2026, 11, 25)),
        ] {
            let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
            environment.workflow.markSubmitted(request, on: filed, method: .email, context: context)
            all.append(request)
        }
        all.append(environment.workflow.createRequest(title: "Draft", in: nil, agency: nil, context: context))

        let overdue = environment.requestFilters.requests(all, matching: RequestFilter(show: .overdue), asOf: now)
        let dueSoon = environment.requestFilters.requests(all, matching: RequestFilter(show: .dueSoon), asOf: now)
        let agenda = environment.agenda.agenda(for: all, asOf: now)

        #expect(titles(overdue) == titles(agenda.overdueRequests))
        #expect(titles(overdue) == ["Months late", "Weeks late"])
        #expect(titles(dueSoon) == titles(agenda.dueThisWeekRequests))
        #expect(titles(environment.requestFilters.requests(all, matching: RequestFilter(show: .drafts), asOf: now)) == ["Draft"])
    }

    @Test("Agency, tag, fees and search text read the request itself")
    func storedCriteria() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let police = Agency(name: "Newark Police Department", municipality: "Newark", county: "Essex")
        let clerk = Agency(name: "Trenton City Clerk", municipality: "Trenton", county: "Mercer")
        context.insert(police)
        context.insert(clerk)
        let tag = Tag(name: "Body Cameras")
        context.insert(tag)

        let footage = environment.workflow.createRequest(title: "Footage, March 3", in: nil, agency: police, context: context)
        footage.tags = [tag]
        let overtime = environment.workflow.createRequest(title: "Overtime ledger", in: nil, agency: police, context: context)
        let minutes = environment.workflow.createRequest(title: "Council minutes", in: nil, agency: clerk, context: context)
        let unfiled = environment.workflow.createRequest(title: "No agency yet", in: nil, agency: nil, context: context)
        try context.save()
        let all = [footage, overtime, minutes, unfiled]
        let service = environment.requestFilters

        var filter = RequestFilter()
        filter.agencyKeys = [police.assistantID]
        #expect(titles(service.requests(all, matching: filter)) == ["Footage, March 3", "Overtime ledger"])

        filter.tags = ["body cameras"]
        #expect(titles(service.requests(all, matching: filter)) == ["Footage, March 3"])

        // The search field finds a request by its tag, as Search Everything does.
        filter = RequestFilter()
        filter.text = "body cam"
        #expect(titles(service.requests(all, matching: filter)) == ["Footage, March 3"])
        #expect(service.matches(footage, filter))
        #expect(!service.matches(minutes, filter))

        filter = RequestFilter()
        filter.county = "mercer"
        #expect(titles(service.requests(all, matching: filter)) == ["Council minutes"])

        #expect(service.requests(all, matching: RequestFilter()) == all, "No filter keeps everything, in order")
    }

    @Test("Smart lists save, replace by id, rename and delete in the settings")
    func smartLists() {
        let environment = makeTestEnvironment()
        let service = environment.requestFilters
        #expect(service.smartLists.isEmpty)

        var filter = RequestFilter(show: .overdue)
        filter.county = " Essex "
        let saved = service.save(SmartList(name: "  Overdue in Essex ", filter: filter))
        #expect(saved.name == "Overdue in Essex")
        #expect(saved.filter.county == "Essex", "Saved in normal form")
        #expect(service.smartLists == [saved])
        #expect(service.smartList(id: saved.id) == saved)
        #expect(!environment.settings.smartListsJSON.isEmpty)

        let second = service.save(SmartList(name: "", filter: RequestFilter(show: .drafts)))
        #expect(second.name == SmartList.untitledName)

        var renamed = saved
        renamed.name = "Essex, late"
        service.save(renamed)
        #expect(service.smartLists.map(\.name) == ["Essex, late", SmartList.untitledName], "Replaced in place, order kept")

        #expect(service.deleteSmartList(id: saved.id))
        #expect(!service.deleteSmartList(id: saved.id))
        #expect(service.smartLists == [second])
        #expect(service.deleteSmartList(id: second.id))
        #expect(environment.settings.smartListsJSON.isEmpty)
    }

    @Test("Smart lists persist in the settings store across launches")
    func smartListsPersist() throws {
        let store = try #require(UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)"))
        let first = AppSettings(store: store)
        first.smartListsJSON = SmartList.encode([SmartList(name: "Denied", filter: RequestFilter(show: .closed))])
        let relaunched = AppSettings(store: store)
        #expect(SmartList.decode(relaunched.smartListsJSON).map(\.name) == ["Denied"])
    }

    @Test("A backup carries smart lists; an older backup leaves them alone")
    func backupRoundTrip() throws {
        let source = AppSettings(store: try #require(UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")))
        let lists = [SmartList(name: "Overdue", filter: RequestFilter(show: .overdue))]
        source.smartListsJSON = SmartList.encode(lists)

        let encoded = try JSONEncoder().encode(SettingsSnapshot.capture(from: source))
        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: encoded)
        let target = AppSettings(store: try #require(UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")))
        snapshot.apply(to: target)
        #expect(SmartList.decode(target.smartListsJSON) == lists)

        let older = try JSONDecoder().decode(SettingsSnapshot.self, from: Data(#"{"requesterName":"Pat Example"}"#.utf8))
        older.apply(to: target)
        #expect(SmartList.decode(target.smartListsJSON) == lists)
    }
}

// MARK: - Navigation

@Suite("Smart lists in the sidebar")
@MainActor
struct SmartListNavigationTests {
    private let list = SmartList(name: "Overdue", filter: RequestFilter(show: .overdue))

    private func lookup(_ id: UUID) -> SmartList? {
        id == list.id ? list : nil
    }

    @Test("Selecting a smart list loads its filter; leaving it clears the filter")
    func selectionLoadsAndClears() {
        let appState = AppState()
        appState.requestFilter = RequestFilter(show: .open)

        appState.sidebarSelection = .smartList(list.id)
        appState.sidebarSelectionChanged(from: .allRequests, to: .smartList(list.id), smartList: lookup)
        #expect(appState.requestFilter == list.filter)
        #expect(appState.selectedSmartListID == list.id)

        appState.sidebarSelection = .allRequests
        appState.sidebarSelectionChanged(from: .smartList(list.id), to: .allRequests, smartList: lookup)
        #expect(appState.requestFilter.isEmpty)
        #expect(appState.selectedSmartListID == nil)
    }

    @Test("Moving between All Requests, workspaces and the Dashboard keeps the filter")
    func otherMovesKeepFilter() {
        let appState = AppState()
        // What "Show All Overdue Requests" on the Dashboard does.
        appState.requestFilter = RequestFilter(show: .overdue)
        appState.sidebarSelection = .allRequests
        appState.sidebarSelectionChanged(from: .dashboard, to: .allRequests, smartList: lookup)
        #expect(appState.requestFilter.show == .overdue)

        appState.sidebarSelectionChanged(from: .allRequests, to: .archive, smartList: lookup)
        #expect(appState.requestFilter.show == .overdue)
    }

    @Test("A smart list that no longer exists falls back to All Requests, unfiltered")
    func deletedList() {
        let appState = AppState()
        appState.requestFilter = RequestFilter(show: .open)
        let gone = UUID()
        appState.sidebarSelection = .smartList(gone)
        appState.sidebarSelectionChanged(from: .dashboard, to: .smartList(gone), smartList: lookup)
        #expect(appState.sidebarSelection == .allRequests)
        #expect(appState.requestFilter.isEmpty)
    }

    @Test("A smart list shows every unarchived request, like All Requests")
    func scope() {
        let active = RecordsRequest(title: "Active")
        let archived = RecordsRequest(title: "Archived")
        archived.archivedAt = .now
        let item = SidebarItem.smartList(list.id)
        #expect(item.listIncludes(active))
        #expect(!item.listIncludes(archived))
        #expect(!SidebarItem.fixedDestinations.contains(item))
        #expect(item.goShortcutDigit == nil)
    }

    @Test("The selected smart list survives a relaunch; a deleted one restores to nothing")
    func restoration() {
        let container = PersistenceController.makeInMemoryContainer()
        let key = NavigationRestoration.key(for: .smartList(list.id))
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: container.mainContext, smartLists: [list]) == .smartList(list.id))
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: container.mainContext, smartLists: []) == nil)
        #expect(NavigationRestoration.sidebarItem(forKey: "smart-list:garbage", context: container.mainContext, smartLists: [list]) == nil)
    }

    @Test("A window last left on the retired Search section opens on the default")
    func retiredSearchKey() {
        let container = PersistenceController.makeInMemoryContainer()
        #expect(NavigationRestoration.sidebarItem(forKey: "search", context: container.mainContext) == nil)
    }
}
