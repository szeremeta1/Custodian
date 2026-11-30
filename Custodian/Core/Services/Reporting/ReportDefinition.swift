//
//  ReportDefinition.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A report as data: what it lists or groups, which requests it covers,
//  how it sorts, and how it charts. The prebuilt library, the user's
//  saved reports and the reports assistants ask for are all one of these,
//  run by the same engine. Saved as JSON in the settings (and carried in
//  backups), so every field decodes with a default when it's missing.
//

import Foundation

// MARK: - Date range

nonisolated enum ReportDateField: String, Codable, CaseIterable, Sendable, Identifiable {
    case submitted
    case resolved
    case due
    case created

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .submitted: "Filed"
        case .resolved: "Resolved"
        case .due: "Due"
        case .created: "Created"
        }
    }

    func date(of fact: ReportFact) -> Date? {
        switch self {
        case .submitted: fact.submittedAt
        case .resolved: fact.completedAt
        case .due: fact.dueDate
        case .created: fact.createdAt
        }
    }
}

nonisolated enum ReportDateRange: Codable, Hashable, Sendable {
    case allTime
    case last30Days
    case last90Days
    case last12Months
    case thisYear
    case lastYear
    /// Both days included.
    case custom(start: Date, end: Date)

    static let presets: [ReportDateRange] = [.allTime, .last30Days, .last90Days, .last12Months, .thisYear, .lastYear]

    var displayName: String {
        switch self {
        case .allTime: "All Time"
        case .last30Days: "Last 30 Days"
        case .last90Days: "Last 90 Days"
        case .last12Months: "Last 12 Months"
        case .thisYear: "This Year"
        case .lastYear: "Last Year"
        case .custom(let start, let end): "\(ReportFormat.date(start)) – \(ReportFormat.date(end))"
        }
    }

    var key: String {
        switch self {
        case .allTime: "all-time"
        case .last30Days: "last-30-days"
        case .last90Days: "last-90-days"
        case .last12Months: "last-12-months"
        case .thisYear: "this-year"
        case .lastYear: "last-year"
        case .custom: "custom"
        }
    }

    static func preset(key: String) -> ReportDateRange? {
        presets.first { $0.key == key }
    }

    /// The first day and the day after the last, by calendar day in the
    /// user's time zone; nil for all time.
    func interval(asOf now: Date, calendar: Calendar) -> (start: Date, endExclusive: Date)? {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        func daysBack(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -(days - 1), to: today) ?? today }
        switch self {
        case .allTime:
            return nil
        case .last30Days:
            return (daysBack(30), tomorrow)
        case .last90Days:
            return (daysBack(90), tomorrow)
        case .last12Months:
            let start = calendar.date(byAdding: .month, value: -11, to: today).flatMap { calendar.dateInterval(of: .month, for: $0)?.start } ?? today
            return (start, tomorrow)
        case .thisYear:
            return (calendar.dateInterval(of: .year, for: today)?.start ?? today, tomorrow)
        case .lastYear:
            guard let thisYear = calendar.dateInterval(of: .year, for: today),
                  let lastYear = calendar.date(byAdding: .year, value: -1, to: thisYear.start) else { return nil }
            return (lastYear, thisYear.start)
        case .custom(let start, let end):
            let first = calendar.startOfDay(for: min(start, end))
            let last = calendar.startOfDay(for: max(start, end))
            return (first, calendar.date(byAdding: .day, value: 1, to: last) ?? last)
        }
    }
}

// MARK: - Filter

nonisolated enum ReportStateFilter: String, Codable, CaseIterable, Sendable, Identifiable {
    case all
    case filed
    case open
    case resolved
    case drafts

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .all: "All Requests"
        case .filed: "Filed Requests"
        case .open: "Open Requests"
        case .resolved: "Resolved Requests"
        case .drafts: "Drafts"
        }
    }
}

/// Which requests a report covers. Empty lists mean "any".
nonisolated struct ReportFilter: Codable, Hashable, Sendable {
    /// Workspace ids (`Workspace.assistantID`); `ReportFilter.noWorkspace`
    /// stands for requests filed in none.
    var workspaceIDs: [String] = []
    var lawIDs: [String] = []
    var statusKeys: [String] = []
    var outcomes: [ReportOutcome] = []
    var agencyKeys: [String] = []
    var tags: [String] = []
    var state: ReportStateFilter = .all
    var dateField: ReportDateField = .submitted
    var dateRange: ReportDateRange = .allTime
    var onlyOverdue = false
    var onlyWithFees = false
    var onlyAppealed = false
    var onlyFollowUpDue = false
    /// Answered late, or unanswered past the due date.
    var onlyMissedDeadlines = false
    /// Words that must appear in the title, agency, reference or
    /// confirmation number.
    var text = ""
    var includeArchived = false
    /// Exactly these requests (by uid), for drilling into a group. Not
    /// offered in the builder.
    var requestIDs: [UUID] = []

    static let noWorkspace = "none"

    init() {}

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        workspaceIDs = try container.decodeIfPresent([String].self, forKey: .workspaceIDs) ?? []
        lawIDs = try container.decodeIfPresent([String].self, forKey: .lawIDs) ?? []
        statusKeys = try container.decodeIfPresent([String].self, forKey: .statusKeys) ?? []
        outcomes = try container.decodeIfPresent([ReportOutcome].self, forKey: .outcomes) ?? []
        agencyKeys = try container.decodeIfPresent([String].self, forKey: .agencyKeys) ?? []
        tags = try container.decodeIfPresent([String].self, forKey: .tags) ?? []
        state = try container.decodeIfPresent(ReportStateFilter.self, forKey: .state) ?? .all
        dateField = try container.decodeIfPresent(ReportDateField.self, forKey: .dateField) ?? .submitted
        dateRange = try container.decodeIfPresent(ReportDateRange.self, forKey: .dateRange) ?? .allTime
        onlyOverdue = try container.decodeIfPresent(Bool.self, forKey: .onlyOverdue) ?? false
        onlyWithFees = try container.decodeIfPresent(Bool.self, forKey: .onlyWithFees) ?? false
        onlyAppealed = try container.decodeIfPresent(Bool.self, forKey: .onlyAppealed) ?? false
        onlyFollowUpDue = try container.decodeIfPresent(Bool.self, forKey: .onlyFollowUpDue) ?? false
        onlyMissedDeadlines = try container.decodeIfPresent(Bool.self, forKey: .onlyMissedDeadlines) ?? false
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        includeArchived = try container.decodeIfPresent(Bool.self, forKey: .includeArchived) ?? false
        requestIDs = try container.decodeIfPresent([UUID].self, forKey: .requestIDs) ?? []
    }

    /// How many filters narrow the report beyond the defaults, for the
    /// builder's summary.
    var activeCount: Int {
        var count = 0
        for list in [workspaceIDs, lawIDs, statusKeys, agencyKeys, tags] where !list.isEmpty { count += 1 }
        if !outcomes.isEmpty { count += 1 }
        if state != .all { count += 1 }
        if dateRange != .allTime { count += 1 }
        for flag in [onlyOverdue, onlyWithFees, onlyAppealed, onlyFollowUpDue, onlyMissedDeadlines, includeArchived] where flag { count += 1 }
        if !text.trimmingCharacters(in: .whitespaces).isEmpty { count += 1 }
        return count
    }
}

// MARK: - Shape

nonisolated enum ReportLayout: String, Codable, CaseIterable, Sendable, Identifiable {
    /// One row per request.
    case requests
    /// One row per group, with figures for each.
    case grouped
    /// One row per dated event across the requests: a chronology.
    case events

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .requests: "List of Requests"
        case .grouped: "Grouped Summary"
        case .events: "Chronology"
        }
    }

    var systemImage: String {
        switch self {
        case .requests: "list.bullet.rectangle"
        case .grouped: "square.grid.3x3.topleft.filled"
        case .events: "calendar.day.timeline.left"
        }
    }
}

nonisolated enum ReportChartStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case none
    case bars
    case columns
    case line
    case donut

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .none: "No Chart"
        case .bars: "Bars"
        case .columns: "Columns"
        case .line: "Line"
        case .donut: "Donut"
        }
    }

    var systemImage: String {
        switch self {
        case .none: "tablecells"
        case .bars: "chart.bar.xaxis"
        case .columns: "chart.bar"
        case .line: "chart.xyaxis.line"
        case .donut: "chart.pie"
        }
    }
}

nonisolated enum ReportCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case overview
    case deadlines
    case agencies
    case outcomes
    case fees
    case appeals
    case activity
    case legal
    case custom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .overview: "Overview"
        case .deadlines: "Deadlines & Compliance"
        case .agencies: "Agencies"
        case .outcomes: "Outcomes"
        case .fees: "Fees"
        case .appeals: "Appeals & Exemptions"
        case .activity: "Activity & Workload"
        case .legal: "Chronologies & Evidence"
        case .custom: "My Reports"
        }
    }
}

// MARK: - Definition

nonisolated struct ReportDefinition: Codable, Hashable, Sendable, Identifiable {
    var id: String
    var name: String
    var summary: String = ""
    var category: ReportCategory = .custom
    var systemImage: String = "doc.text"
    var layout: ReportLayout = .requests
    /// Columns of a request list.
    var fields: [ReportField] = []
    /// Grouped reports: what to group by, and the figures per group.
    var groupBy: ReportDimension?
    var measures: [ReportMeasure] = []
    /// Chronologies: which kinds of entries, and the columns.
    var eventCategories: [ReportEventCategory] = []
    var eventFields: [ReportEventField] = []
    var filter = ReportFilter()
    /// A field, measure or event-field raw value, or "group" for the
    /// group's own label; nil keeps the report's natural order.
    var sortColumn: String?
    var sortAscending = false
    /// Show only the first rows after sorting (a top-ten list).
    var limit: Int?
    var chart: ReportChartStyle = .none
    /// The figure the chart plots; the first measure when nil.
    var chartMeasure: ReportMeasure?

    /// Saved reports get new ids; library reports keep theirs.
    var isBuiltIn: Bool { id.hasPrefix(Self.builtInPrefix) }

    static let builtInPrefix = "builtin."

    init(
        id: String,
        name: String,
        summary: String = "",
        category: ReportCategory = .custom,
        systemImage: String = "doc.text",
        layout: ReportLayout = .requests,
        fields: [ReportField] = [],
        groupBy: ReportDimension? = nil,
        measures: [ReportMeasure] = [],
        eventCategories: [ReportEventCategory] = [],
        eventFields: [ReportEventField] = [],
        filter: ReportFilter = ReportFilter(),
        sortColumn: String? = nil,
        sortAscending: Bool = false,
        limit: Int? = nil,
        chart: ReportChartStyle = .none,
        chartMeasure: ReportMeasure? = nil
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.category = category
        self.systemImage = systemImage
        self.layout = layout
        self.fields = fields
        self.groupBy = groupBy
        self.measures = measures
        self.eventCategories = eventCategories
        self.eventFields = eventFields
        self.filter = filter
        self.sortColumn = sortColumn
        self.sortAscending = sortAscending
        self.limit = limit
        self.chart = chart
        self.chartMeasure = chartMeasure
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, summary, category, systemImage, layout, fields, groupBy, measures
        case eventCategories, eventFields, filter, sortColumn, sortAscending, limit, chart, chartMeasure
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Untitled Report"
        summary = try container.decodeIfPresent(String.self, forKey: .summary) ?? ""
        category = try container.decodeIfPresent(ReportCategory.self, forKey: .category) ?? .custom
        systemImage = try container.decodeIfPresent(String.self, forKey: .systemImage) ?? "doc.text"
        layout = try container.decodeIfPresent(ReportLayout.self, forKey: .layout) ?? .requests
        // Unknown values (from a newer build) are dropped, not fatal.
        fields = Self.decodeKnown(ReportField.self, container, .fields)
        groupBy = (try? container.decodeIfPresent(String.self, forKey: .groupBy)).flatMap { $0.flatMap(ReportDimension.init(rawValue:)) }
        measures = Self.decodeKnown(ReportMeasure.self, container, .measures)
        eventCategories = Self.decodeKnown(ReportEventCategory.self, container, .eventCategories)
        eventFields = Self.decodeKnown(ReportEventField.self, container, .eventFields)
        filter = (try? container.decodeIfPresent(ReportFilter.self, forKey: .filter)) ?? ReportFilter()
        sortColumn = try container.decodeIfPresent(String.self, forKey: .sortColumn)
        sortAscending = try container.decodeIfPresent(Bool.self, forKey: .sortAscending) ?? false
        limit = try container.decodeIfPresent(Int.self, forKey: .limit)
        chart = (try? container.decodeIfPresent(ReportChartStyle.self, forKey: .chart)) ?? ReportChartStyle.none
        chartMeasure = (try? container.decodeIfPresent(String.self, forKey: .chartMeasure)).flatMap { $0.flatMap(ReportMeasure.init(rawValue:)) }
    }

    private static func decodeKnown<Value: RawRepresentable>(
        _ type: Value.Type,
        _ container: KeyedDecodingContainer<CodingKeys>,
        _ key: CodingKeys
    ) -> [Value] where Value.RawValue == String {
        let raw = (try? container.decodeIfPresent([String].self, forKey: key)) ?? nil
        return (raw ?? []).compactMap(Value.init(rawValue:))
    }

    /// A new, empty report to start building from.
    static func blank(id: String = UUID().uuidString) -> ReportDefinition {
        ReportDefinition(
            id: id,
            name: "New Report",
            category: .custom,
            systemImage: "doc.badge.gearshape",
            layout: .grouped,
            fields: [.reference, .title, .agency, .status, .submitted, .due],
            groupBy: .agency,
            measures: [.requests, .open, .medianDaysToFirstResponse, .onTimeRate],
            eventCategories: ReportEventCategory.allCases,
            eventFields: [.date, .request, .agency, .event, .detail],
            sortColumn: ReportMeasure.requests.rawValue,
            chart: .bars
        )
    }

    /// The figure charted.
    var effectiveChartMeasure: ReportMeasure? {
        if let chartMeasure, measures.contains(chartMeasure) { return chartMeasure }
        return measures.first
    }

    /// This report saved under a new id and name, as the user's own.
    func savedCopy(named name: String, id: String = UUID().uuidString) -> ReportDefinition {
        var copy = self
        copy.id = id
        copy.name = name
        copy.category = .custom
        return copy
    }
}
