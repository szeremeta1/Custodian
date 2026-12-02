//
//  RequestFilterService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Applies a `RequestFilter` to requests and keeps the user's smart
//  lists. Overdue and due this week come from the deadline agenda, the
//  follow-up date from the deadline engine and open or closed from the
//  status catalog, so a filtered list agrees with the Dashboard, the
//  badges and the reports. Smart lists are JSON in the settings. Built
//  once in AppEnvironment.
//

import Foundation

@MainActor
final class RequestFilterService {
    private let agenda: DeadlineAgendaService
    private let deadlineEngine: DeadlineEngine
    private let statusCatalog: StatusCatalog
    private let settings: AppSettings

    init(agenda: DeadlineAgendaService, deadlineEngine: DeadlineEngine, statusCatalog: StatusCatalog, settings: AppSettings) {
        self.agenda = agenda
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
        self.settings = settings
    }

    /// The calendar filed dates are compared in: the deadline engine's.
    var calendar: Calendar { deadlineEngine.calendar }

    // MARK: Filtering

    /// The requests a filter keeps, in the order given.
    func requests(_ requests: [RecordsRequest], matching filter: RequestFilter, asOf now: Date = .now) -> [RecordsRequest] {
        guard !filter.isEmpty else { return requests }
        let calendar = calendar
        return requests.filter { request in
            filter.matches(values(for: request, filter: filter, asOf: now), asOf: now, calendar: calendar)
        }
    }

    func matches(_ request: RecordsRequest, _ filter: RequestFilter, asOf now: Date = .now) -> Bool {
        filter.isEmpty || filter.matches(values(for: request, filter: filter, asOf: now), asOf: now, calendar: calendar)
    }

    /// What `filter` needs to know about a request. Deadline questions
    /// and the search text are only worked out when the filter asks.
    private func values(for request: RecordsRequest, filter: RequestFilter, asOf now: Date) -> RequestFilterValues {
        var values = RequestFilterValues(
            statusKey: request.statusKey,
            isOpen: statusCatalog.isOpen(request.statusKey),
            lawID: request.lawID,
            agencyKey: filter.agencyKeys.isEmpty ? nil : request.agency?.assistantID,
            tags: filter.tags.isEmpty ? [] : request.tagList.map(\.name),
            county: request.county,
            municipality: request.municipality,
            assignedTo: request.assignedTo,
            submittedAt: request.submittedAt,
            hasFees: !request.feeList.isEmpty,
            hasRecordsReceived: !request.recordsReceivedSummary.isEmpty
        )
        switch filter.show {
        case .dueSoon:
            values.isDueThisWeek = agenda.isDueThisWeek(request, asOf: now)
        case .overdue:
            values.isOverdue = agenda.assessment(for: request, asOf: now).isOverdue
        case .followUpDue:
            values.isFollowUpDue = deadlineEngine.isFollowUpDue(for: request, statusCatalog: statusCatalog, asOf: now)
        case .all, .open, .drafts, .closed:
            break
        }
        if !filter.searchText.isEmpty {
            values.searchableText = SearchService.searchableText(of: request)
        }
        return values
    }

    // MARK: Smart lists

    /// The user's smart lists, in the order they were saved.
    var smartLists: [SmartList] {
        SmartList.decode(settings.smartListsJSON)
    }

    func smartList(id: UUID) -> SmartList? {
        smartLists.first { $0.id == id }
    }

    /// Saves a smart list, replacing the one with the same id. The filter
    /// is stored in its normal form. Returns what was saved.
    @discardableResult
    func save(_ list: SmartList) -> SmartList {
        var saved = list
        saved.name = saved.displayName
        saved.filter = saved.filter.normalized
        var lists = smartLists
        if let index = lists.firstIndex(where: { $0.id == saved.id }) {
            lists[index] = saved
        } else {
            lists.append(saved)
        }
        settings.smartListsJSON = SmartList.encode(lists)
        return saved
    }

    /// Removes a smart list; returns whether one was removed. Requests
    /// are never touched: a smart list is only a saved filter.
    @discardableResult
    func deleteSmartList(id: UUID) -> Bool {
        var lists = smartLists
        guard let index = lists.firstIndex(where: { $0.id == id }) else { return false }
        lists.remove(at: index)
        settings.smartListsJSON = SmartList.encode(lists)
        return true
    }
}
