//
//  RequestFilter.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Which requests a request list shows: the quick filter (Open, Overdue,
//  …) plus any number of criteria (status, agency, law, tag, place, date
//  filed, fees, records received) and the words typed in the search
//  field. Every criterion that is set must hold; within one criterion any
//  of its values may match. A smart list is one of these with a name,
//  saved in the settings (so backups carry it and no schema change is
//  needed). Pure values: `RequestFilterService` captures what a request
//  looks like and this decides whether it matches.
//

import Foundation

/// Quick filters for request lists.
nonisolated enum RequestListFilter: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case open
    case dueSoon = "due-soon"
    case overdue
    case followUpDue = "follow-up-due"
    case drafts
    case closed

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "All"
        case .open: "Open"
        case .dueSoon: "Due This Week"
        case .overdue: "Overdue"
        case .followUpDue: "Follow-Up Due"
        case .drafts: "Drafts"
        case .closed: "Closed"
        }
    }

    var systemImage: String {
        switch self {
        case .all: "tray.full"
        case .open: "tray"
        case .dueSoon: "clock"
        case .overdue: "exclamationmark.circle"
        case .followUpDue: "arrowshape.turn.up.right"
        case .drafts: "pencil"
        case .closed: "archivebox"
        }
    }
}

/// One kind of criterion a filter can carry, in the order the filter bar
/// lists them.
nonisolated enum RequestFilterCriterion: String, CaseIterable, Identifiable, Sendable {
    case status
    case agency
    case law
    case tag
    case county
    case municipality
    case dateFiled
    case assignedTo
    case hasFees
    case recordsReceived

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .status: "Status"
        case .agency: "Agency"
        case .law: "Law"
        case .tag: "Tag"
        case .county: "County"
        case .municipality: "Municipality"
        case .dateFiled: "Date Filed"
        case .assignedTo: "Assigned To"
        case .hasFees: "Has Fees"
        case .recordsReceived: "Records Received"
        }
    }

    var systemImage: String {
        switch self {
        case .status: "circle.dashed"
        case .agency: "building.2"
        case .law: "building.columns"
        case .tag: "tag"
        case .county: "map"
        case .municipality: "mappin.and.ellipse"
        case .dateFiled: "calendar"
        case .assignedTo: "person"
        case .hasFees: "dollarsign.circle"
        case .recordsReceived: "tray.and.arrow.down"
        }
    }

    /// On or off, with nothing to choose.
    var isToggle: Bool {
        self == .hasFees || self == .recordsReceived
    }
}

/// What a request looks like to a filter, captured once per request by
/// `RequestFilterService` from the services that own each answer.
nonisolated struct RequestFilterValues: Sendable {
    var statusKey = ""
    var isOpen = true
    var isDueThisWeek = false
    var isOverdue = false
    var isFollowUpDue = false
    var lawID = ""
    /// `Agency.assistantID`, the key reports use; nil with no agency.
    var agencyKey: String?
    var tags: [String] = []
    var county = ""
    var municipality = ""
    var assignedTo = ""
    var submittedAt: Date?
    var hasFees = false
    var hasRecordsReceived = false
    /// Everything the search field looks through.
    var searchableText = ""
}

nonisolated struct RequestFilter: Codable, Hashable, Sendable {
    var show: RequestListFilter = .all
    /// Empty lists mean "any".
    var statusKeys: [String] = []
    /// `Agency.assistantID` values.
    var agencyKeys: [String] = []
    var lawIDs: [String] = []
    /// Tag names, compared without regard to case.
    var tags: [String] = []
    /// Part of the county or municipality name, any case.
    var county = ""
    var municipality = ""
    var assignedTo = ""
    /// When the request was filed, by calendar day, both ends included.
    var dateFiled: ReportDateRange = .allTime
    var hasFees = false
    var hasRecordsReceived = false
    /// The search field's text.
    var text = ""

    init() {}

    init(show: RequestListFilter) {
        self.show = show
    }

    // Saved in the settings and carried in backups, so anything missing
    // or unknown (a filter saved by a newer build) falls back to "any".
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        show = (try? container.decodeIfPresent(RequestListFilter.self, forKey: .show)) ?? .all
        statusKeys = try container.decodeIfPresent([String].self, forKey: .statusKeys) ?? []
        agencyKeys = try container.decodeIfPresent([String].self, forKey: .agencyKeys) ?? []
        lawIDs = try container.decodeIfPresent([String].self, forKey: .lawIDs) ?? []
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        county = try container.decodeIfPresent(String.self, forKey: .county) ?? ""
        municipality = try container.decodeIfPresent(String.self, forKey: .municipality) ?? ""
        assignedTo = try container.decodeIfPresent(String.self, forKey: .assignedTo) ?? ""
        dateFiled = (try? container.decodeIfPresent(ReportDateRange.self, forKey: .dateFiled)) ?? .allTime
        hasFees = try container.decodeIfPresent(Bool.self, forKey: .hasFees) ?? false
        hasRecordsReceived = try container.decodeIfPresent(Bool.self, forKey: .hasRecordsReceived) ?? false
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
    }

    // MARK: What is set

    private static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The words to look for, without surrounding space.
    var searchText: String { Self.trimmed(text) }

    func isSet(_ criterion: RequestFilterCriterion) -> Bool {
        switch criterion {
        case .status: !statusKeys.isEmpty
        case .agency: !agencyKeys.isEmpty
        case .law: !lawIDs.isEmpty
        case .tag: !tags.isEmpty
        case .county: !Self.trimmed(county).isEmpty
        case .municipality: !Self.trimmed(municipality).isEmpty
        case .dateFiled: dateFiled != .allTime
        case .assignedTo: !Self.trimmed(assignedTo).isEmpty
        case .hasFees: hasFees
        case .recordsReceived: hasRecordsReceived
        }
    }

    /// The criteria that narrow the list, in filter-bar order.
    var activeCriteria: [RequestFilterCriterion] {
        RequestFilterCriterion.allCases.filter(isSet)
    }

    /// Nothing narrows the list: no quick filter, criterion or search.
    var isEmpty: Bool {
        show == .all && activeCriteria.isEmpty && searchText.isEmpty
    }

    /// Takes one criterion back to "any".
    mutating func clear(_ criterion: RequestFilterCriterion) {
        switch criterion {
        case .status: statusKeys = []
        case .agency: agencyKeys = []
        case .law: lawIDs = []
        case .tag: tags = []
        case .county: county = ""
        case .municipality: municipality = ""
        case .dateFiled: dateFiled = .allTime
        case .assignedTo: assignedTo = ""
        case .hasFees: hasFees = false
        case .recordsReceived: hasRecordsReceived = false
        }
    }

    /// The same filter with lists in a fixed order and text trimmed, so
    /// two filters that select the same requests compare equal.
    var normalized: RequestFilter {
        var copy = self
        copy.statusKeys = Array(Set(statusKeys)).sorted()
        copy.agencyKeys = Array(Set(agencyKeys)).sorted()
        copy.lawIDs = Array(Set(lawIDs)).sorted()
        copy.tags = Array(Set(tags.map { $0.lowercased() })).sorted()
        copy.county = Self.trimmed(county)
        copy.municipality = Self.trimmed(municipality)
        copy.assignedTo = Self.trimmed(assignedTo)
        copy.text = searchText
        return copy
    }

    // MARK: Matching

    /// Whether a request with these values belongs in the list.
    func matches(_ values: RequestFilterValues, asOf now: Date, calendar: Calendar) -> Bool {
        switch show {
        case .all:
            break
        case .open:
            guard values.isOpen else { return false }
        case .drafts:
            guard values.statusKey == BuiltInStatus.draft.rawValue
                || values.statusKey == BuiltInStatus.readyToSubmit.rawValue else { return false }
        case .closed:
            guard !values.isOpen else { return false }
        case .dueSoon:
            guard values.isDueThisWeek else { return false }
        case .overdue:
            guard values.isOverdue else { return false }
        case .followUpDue:
            guard values.isFollowUpDue else { return false }
        }

        if !statusKeys.isEmpty, !statusKeys.contains(values.statusKey) { return false }
        if !lawIDs.isEmpty, !lawIDs.contains(values.lawID) { return false }
        if !agencyKeys.isEmpty {
            guard let key = values.agencyKey, agencyKeys.contains(key) else { return false }
        }
        if !tags.isEmpty {
            let wanted = Set(tags.map { $0.lowercased() })
            guard values.tags.contains(where: { wanted.contains($0.lowercased()) }) else { return false }
        }
        if isSet(.county), !values.county.localizedCaseInsensitiveContains(Self.trimmed(county)) { return false }
        if isSet(.municipality), !values.municipality.localizedCaseInsensitiveContains(Self.trimmed(municipality)) { return false }
        if isSet(.assignedTo), !values.assignedTo.localizedCaseInsensitiveContains(Self.trimmed(assignedTo)) { return false }
        if let interval = dateFiled.interval(asOf: now, calendar: calendar) {
            guard let filed = values.submittedAt, filed >= interval.start, filed < interval.endExclusive else { return false }
        }
        if hasFees, !values.hasFees { return false }
        if hasRecordsReceived, !values.hasRecordsReceived { return false }
        if !searchText.isEmpty, !values.searchableText.localizedCaseInsensitiveContains(searchText) { return false }
        return true
    }
}

// MARK: - Smart lists

/// A filter saved under a name; it shows in the sidebar and always lists
/// whatever matches now, as a smart mailbox does in Mail.
nonisolated struct SmartList: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var filter: RequestFilter

    static let untitledName = "Untitled List"

    init(id: UUID = UUID(), name: String, filter: RequestFilter) {
        self.id = id
        self.name = name
        self.filter = filter
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? Self.untitledName
        filter = try container.decodeIfPresent(RequestFilter.self, forKey: .filter) ?? RequestFilter()
    }

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.untitledName : trimmed
    }

    // MARK: Storage

    /// The lists in a settings string; anything unreadable is no lists.
    static func decode(_ json: String) -> [SmartList] {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([SmartList].self, from: data)) ?? []
    }

    static func encode(_ lists: [SmartList]) -> String {
        guard !lists.isEmpty else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(lists) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}
