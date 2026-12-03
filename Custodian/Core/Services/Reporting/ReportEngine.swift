//
//  ReportEngine.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Runs a report definition over report facts: filters them, lists,
//  groups or lays out a chronology, works out every figure, sorts, and
//  builds the chart. Pure functions over values, with no SwiftData,
//  SwiftUI or deadline arithmetic of its own: every date figure was
//  worked out by the services when the facts were made.
//

import Foundation

/// One group of a grouped report.
nonisolated struct ReportGroup: Sendable {
    var key: String
    var label: String
    /// Natural position (time, bucket order); groups without one sort by
    /// their figures.
    var order: Double?
    var colorHex: String?
    var facts: [ReportFact]
}

nonisolated enum ReportEngine {
    // MARK: Filtering

    static func filter(
        _ facts: [ReportFact],
        with filter: ReportFilter,
        layout: ReportLayout = .requests,
        asOf now: Date,
        calendar: Calendar
    ) -> [ReportFact] {
        let interval = filter.dateRange.interval(asOf: now, calendar: calendar)
        let words = filter.text
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        let workspaces = Set(filter.workspaceIDs)
        let laws = Set(filter.lawIDs)
        let statuses = Set(filter.statusKeys)
        let outcomes = Set(filter.outcomes)
        let agencies = Set(filter.agencyKeys)
        let tags = Set(filter.tags.map { $0.lowercased() })
        let ids = Set(filter.requestIDs)

        return facts.filter { fact in
            if fact.isArchived && !filter.includeArchived { return false }
            if !ids.isEmpty && !ids.contains(fact.id) { return false }
            if !workspaces.isEmpty && !workspaces.contains(fact.workspaceID ?? ReportFilter.noWorkspace) { return false }
            if !laws.isEmpty && !laws.contains(fact.lawID) { return false }
            if !statuses.isEmpty && !statuses.contains(fact.statusKey) { return false }
            if !outcomes.isEmpty && !outcomes.contains(fact.outcome) { return false }
            if !agencies.isEmpty && !agencies.contains(fact.agencyKey) { return false }
            if !tags.isEmpty && !fact.tags.contains(where: { tags.contains($0.lowercased()) }) { return false }
            switch filter.state {
            case .all: break
            case .filed: if !fact.isSubmitted { return false }
            case .open: if !fact.isOpen || fact.outcome == .draft { return false }
            case .resolved: if fact.isOpen { return false }
            case .drafts: if fact.outcome != .draft { return false }
            }
            if filter.onlyOverdue && !fact.isOverdue { return false }
            if filter.onlyWithFees && !fact.hasFees { return false }
            if filter.onlyAppealed && !fact.isAppealed { return false }
            if filter.onlyFollowUpDue && !fact.isFollowUpDue { return false }
            if filter.onlyMissedDeadlines && !fact.compliance.isMiss { return false }
            if !words.isEmpty {
                let haystack = [fact.title, fact.agencyName, fact.referenceNumber, fact.confirmationNumber, fact.workspaceName]
                    .joined(separator: " ")
                    .lowercased()
                if !words.allSatisfy(haystack.contains) { return false }
            }
            // A chronology's date range picks events, not requests.
            if let interval, layout != .events {
                guard let date = filter.dateField.date(of: fact), date >= interval.start, date < interval.endExclusive else { return false }
            }
            return true
        }
    }

    // MARK: Running

    static func run(
        _ definition: ReportDefinition,
        facts allFacts: [ReportFact],
        asOf now: Date,
        calendar: Calendar
    ) -> ReportResult {
        let facts = filter(allFacts, with: definition.filter, layout: definition.layout, asOf: now, calendar: calendar)
        var result: ReportResult
        switch definition.layout {
        case .requests:
            result = requestList(definition, facts: facts)
        case .grouped:
            result = grouped(definition, facts: facts, calendar: calendar)
        case .events:
            result = chronology(definition, facts: facts, asOf: now, calendar: calendar)
        }
        result.generatedAt = now
        if !definition.filter.includeArchived {
            result.footnotes.append("Archived requests are left out.")
        }
        return result
    }

    // MARK: Request list

    static let defaultFields: [ReportField] = [.reference, .title, .agency, .status, .submitted, .due]

    private static func requestList(_ definition: ReportDefinition, facts: [ReportFact]) -> ReportResult {
        let fields = definition.fields.isEmpty ? defaultFields : definition.fields
        let columns = fields.map { ReportResultColumn(id: $0.rawValue, title: $0.displayName, kind: $0.kind) }
        var rows = facts.map { fact in
            ReportResultRow(
                id: fact.id.uuidString,
                values: fields.map { $0.value(for: fact) },
                requestIDs: [fact.id],
                colorHex: fact.statusColorHex
            )
        }
        // Natural order: newest filing first, then title, then identity.
        let byID = Dictionary(facts.map { ($0.id.uuidString, $0) }, uniquingKeysWith: { first, _ in first })
        let sortIndex = definition.sortColumn.flatMap { column in columns.firstIndex { $0.id == column } }
        rows.sort { lhs, rhs in
            if let sortIndex {
                let order = ReportValue.ascending(lhs.values[sortIndex], rhs.values[sortIndex])
                if order != .orderedSame {
                    // Blanks stay last whichever way the column runs.
                    if lhs.values[sortIndex].isBlank != rhs.values[sortIndex].isBlank { return !lhs.values[sortIndex].isBlank }
                    return definition.sortAscending ? order == .orderedAscending : order == .orderedDescending
                }
            } else {
                let left = byID[lhs.id]?.submittedAt ?? .distantPast
                let right = byID[rhs.id]?.submittedAt ?? .distantPast
                if left != right { return left > right }
            }
            let titleOrder = (byID[lhs.id]?.title ?? "").localizedStandardCompare(byID[rhs.id]?.title ?? "")
            if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
            return lhs.id < rhs.id
        }
        let unlimited = rows.count
        if let limit = definition.limit, limit > 0 { rows = Array(rows.prefix(limit)) }

        var totals: ReportResultRow?
        if !rows.isEmpty, fields.contains(where: \.isSummable) {
            let shown = Set(rows.map(\.id))
            let shownFacts = facts.filter { shown.contains($0.id.uuidString) }
            var values = fields.map { field -> ReportValue in
                switch field.kind {
                case .count: .count(shownFacts.reduce(0) { $0 + (field.value(for: $1).number.map { Int($0) } ?? 0) })
                case .money: .money(shownFacts.reduce(Decimal.zero) { total, fact in
                    if case .money(let amount) = field.value(for: fact) { return total + amount }
                    return total
                })
                default: .text("")
                }
            }
            if let textIndex = fields.firstIndex(where: { $0.kind == .text }) {
                values[textIndex] = .text("Total (\(shownFacts.count) request\(shownFacts.count == 1 ? "" : "s"))")
            }
            totals = ReportResultRow(id: "total", values: values, requestIDs: shownFacts.map(\.id))
        }

        var footnotes: [String] = []
        if unlimited > rows.count { footnotes.append("Showing the first \(rows.count) of \(unlimited) requests.") }
        if fields.contains(.deadline) || fields.contains(.overdueDays) {
            footnotes.append("Deadlines are the due dates in force, extensions included; overdue figures are business days, as the request badges count them.")
        }
        return ReportResult(
            definition: definition, columns: columns, rows: rows, totals: totals, footnotes: footnotes,
            chart: [], chartTitle: "", chartKind: .count,
            matchedRequestCount: facts.count, unlimitedRowCount: unlimited, generatedAt: .now
        )
    }

    // MARK: Grouped summary

    private static func grouped(_ definition: ReportDefinition, facts: [ReportFact], calendar: Calendar) -> ReportResult {
        let dimension = definition.groupBy ?? .agency
        let measures = definition.measures.isEmpty ? [ReportMeasure.requests] : definition.measures
        let groups = Self.groups(of: facts, by: dimension, calendar: calendar)

        var columns = [ReportResultColumn(id: "group", title: dimension.displayName, kind: .text)]
        columns += measures.map { ReportResultColumn(id: $0.rawValue, title: $0.displayName, kind: $0.kind, help: $0.explanation) }

        struct Built {
            var group: ReportGroup
            var row: ReportResultRow
        }
        var built = groups.map { group in
            let code = dimension == .exemption ? group.key : nil
            let values = [ReportValue.text(group.label)] + measures.map { measure($0, over: group.facts, exemptionCode: code) }
            return Built(group: group, row: ReportResultRow(
                id: group.key, values: values, requestIDs: group.facts.map(\.id), colorHex: group.colorHex
            ))
        }

        let sortIndex = definition.sortColumn.flatMap { column in columns.firstIndex { $0.id == column } }
        built.sort { lhs, rhs in
            if let sortIndex {
                let left = lhs.row.values[sortIndex]
                let right = rhs.row.values[sortIndex]
                let order = ReportValue.ascending(left, right)
                if order != .orderedSame {
                    if left.isBlank != right.isBlank { return !left.isBlank }
                    return definition.sortAscending ? order == .orderedAscending : order == .orderedDescending
                }
            } else if let left = lhs.group.order, let right = rhs.group.order, left != right {
                return left < right
            } else if lhs.group.order == nil, rhs.group.order == nil, measures.count > 0 {
                let order = ReportValue.ascending(lhs.row.values[1], rhs.row.values[1])
                if order != .orderedSame { return order == .orderedDescending }
            }
            let labelOrder = lhs.group.label.localizedStandardCompare(rhs.group.label)
            if labelOrder != .orderedSame { return labelOrder == .orderedAscending }
            return lhs.group.key < rhs.group.key
        }

        let unlimited = built.count
        if let limit = definition.limit, limit > 0 { built = Array(built.prefix(limit)) }
        let rows = built.map(\.row)

        var totals: ReportResultRow?
        if !rows.isEmpty {
            let values = [ReportValue.text("All \(facts.count) request\(facts.count == 1 ? "" : "s")")]
                + measures.map { measure($0, over: facts) }
            totals = ReportResultRow(id: "total", values: values, requestIDs: facts.map(\.id))
        }

        let chartMeasure = definition.effectiveChartMeasure ?? measures[0]
        let chartIndex = (measures.firstIndex(of: chartMeasure) ?? 0) + 1
        let chart: [ReportChartPoint] = definition.chart == .none ? [] : rows.map { row in
            let value = row.values[chartIndex]
            return ReportChartPoint(
                id: row.id, label: row.values[0].displayText, value: value.number ?? 0,
                colorHex: row.colorHex, isBlank: value.isBlank
            )
        }

        var footnotes: [String] = []
        if unlimited > rows.count { footnotes.append("Showing the top \(rows.count) of \(unlimited) groups; the totals cover them all.") }
        if dimension.isMultiValued {
            footnotes.append("A request can fall under more than one \(dimension.displayName.lowercased()), so the groups can add up to more than the total.")
        }
        switch dimension {
        case .overdueAge: footnotes.append("Only requests overdue today are grouped.")
        case .appealVenue, .appealOutcome: footnotes.append("Only appealed requests are grouped.")
        case .exemption: footnotes.append("Only requests with a claimed exemption are grouped.")
        default: break
        }
        for measure in measures where !measure.explanation.isEmpty {
            footnotes.append("\(measure.displayName): \(measure.explanation)")
        }

        return ReportResult(
            definition: definition, columns: columns, rows: rows, totals: totals, footnotes: footnotes,
            chart: chart, chartTitle: "\(chartMeasure.displayName) by \(dimension.displayName)", chartKind: chartMeasure.kind,
            matchedRequestCount: facts.count, unlimitedRowCount: unlimited, generatedAt: .now
        )
    }

    // MARK: Chronology

    static let defaultEventFields: [ReportEventField] = [.date, .request, .agency, .event, .detail]

    private static func chronology(_ definition: ReportDefinition, facts: [ReportFact], asOf now: Date, calendar: Calendar) -> ReportResult {
        let fields = definition.eventFields.isEmpty ? defaultEventFields : definition.eventFields
        let categories = Set(definition.eventCategories.isEmpty ? ReportEventCategory.allCases : definition.eventCategories)
        let interval = definition.filter.dateRange.interval(asOf: now, calendar: calendar)
        let columns = fields.map { ReportResultColumn(id: $0.rawValue, title: $0.displayName, kind: $0.kind) }

        var entries: [(event: ReportEvent, fact: ReportFact)] = []
        for fact in facts {
            for event in fact.events where categories.contains(event.category) {
                if let interval, event.date < interval.start || event.date >= interval.endExclusive { continue }
                entries.append((event, fact))
            }
        }

        let sortField = definition.sortColumn.flatMap(ReportEventField.init(rawValue:))
        entries.sort { lhs, rhs in
            if let sortField, sortField != .date {
                let order = ReportValue.ascending(sortField.value(for: lhs.event, of: lhs.fact), sortField.value(for: rhs.event, of: rhs.fact))
                if order != .orderedSame { return definition.sortAscending ? order == .orderedAscending : order == .orderedDescending }
            }
            // Date order: oldest first unless the report asks otherwise.
            let ascending = sortField == nil ? true : definition.sortAscending
            if lhs.event.date != rhs.event.date { return ascending ? lhs.event.date < rhs.event.date : lhs.event.date > rhs.event.date }
            if lhs.event.recordedAt != rhs.event.recordedAt { return ascending ? lhs.event.recordedAt < rhs.event.recordedAt : lhs.event.recordedAt > rhs.event.recordedAt }
            let titleOrder = lhs.fact.title.localizedStandardCompare(rhs.fact.title)
            if titleOrder != .orderedSame { return titleOrder == .orderedAscending }
            return lhs.event.id < rhs.event.id
        }

        let unlimited = entries.count
        if let limit = definition.limit, limit > 0 { entries = Array(entries.prefix(limit)) }
        let rows = entries.map { entry in
            ReportResultRow(
                id: entry.event.id,
                values: fields.map { field in
                    // Estimates are a quote: shown in parentheses, counted nowhere.
                    if field == .amount, let amount = entry.event.amount, !entry.event.countsTowardTotals {
                        return .text("(\(ReportFormat.money(amount)))")
                    }
                    return field.value(for: entry.event, of: entry.fact)
                },
                requestIDs: [entry.fact.id]
            )
        }

        var footnotes: [String] = []
        if unlimited > rows.count { footnotes.append("Showing the first \(rows.count) of \(unlimited) entries.") }
        if categories.contains(.fee) {
            let requestsWithFees = Set(entries.filter { $0.event.category == .fee }.map(\.fact.id))
            let settlement = facts.filter { requestsWithFees.contains($0.id) }.map(\.fees).reduce(FeeSettlement.zero, +)
            if !requestsWithFees.isEmpty {
                footnotes += [
                    "Paid (net of refunds): \(ReportFormat.money(settlement.paid))",
                    "Outstanding: \(ReportFormat.money(settlement.outstanding))",
                    "Waived: \(ReportFormat.money(settlement.waived))",
                    "Billed: \(ReportFormat.money(settlement.billed))",
                ]
            }
            if entries.contains(where: { $0.event.category == .fee && !$0.event.countsTowardTotals }) {
                footnotes.append("Estimates, shown in parentheses, aren't counted.")
            }
        }
        if interval != nil {
            footnotes.append("Entries dated \(definition.filter.dateRange.displayName.lowercased()).")
        }

        return ReportResult(
            definition: definition, columns: columns, rows: rows, totals: nil, footnotes: footnotes,
            chart: [], chartTitle: "", chartKind: .count,
            matchedRequestCount: facts.count, unlimitedRowCount: unlimited, generatedAt: .now
        )
    }

    // MARK: Groups

    static func groups(of facts: [ReportFact], by dimension: ReportDimension, calendar: Calendar) -> [ReportGroup] {
        var groups: [String: ReportGroup] = [:]
        func add(_ fact: ReportFact, key: String, label: String, order: Double? = nil, color: String? = nil) {
            if groups[key] == nil {
                groups[key] = ReportGroup(key: key, label: label, order: order, colorHex: color, facts: [])
            }
            groups[key]?.facts.append(fact)
        }

        for fact in facts {
            switch dimension {
            case .agency:
                add(fact, key: fact.agencyKey, label: fact.agencyName)
            case .workspace:
                add(fact, key: fact.workspaceID ?? ReportFilter.noWorkspace, label: fact.workspaceName)
            case .law:
                add(fact, key: fact.lawID, label: fact.lawName)
            case .jurisdiction:
                add(fact, key: fact.jurisdictionName, label: fact.jurisdictionName)
            case .status:
                add(fact, key: fact.statusKey, label: fact.statusName, color: fact.statusColorHex)
            case .outcome:
                let order = Double(ReportOutcome.allCases.firstIndex(of: fact.outcome) ?? 0)
                add(fact, key: fact.outcome.rawValue, label: fact.outcome.displayName, order: order, color: fact.outcome.colorHex)
            case .deadline:
                add(fact, key: fact.compliance.displayName, label: fact.compliance.displayName,
                    order: Double(fact.compliance.order), color: fact.compliance.colorHex)
            case .overdueAge:
                guard let days = fact.overdueBusinessDays else { continue }
                let bucket = overdueBucket(days)
                add(fact, key: bucket.label, label: bucket.label, order: Double(bucket.order), color: "#FF453A")
            case .responseTime:
                let bucket = responseBucket(fact)
                add(fact, key: bucket.label, label: bucket.label, order: Double(bucket.order))
            case .monthFiled, .quarterFiled, .yearFiled, .monthResolved:
                let date = dimension == .monthResolved ? fact.completedAt : fact.submittedAt
                if let date, let period = period(of: date, dimension, calendar) {
                    add(fact, key: period.key, label: period.label, order: period.start.timeIntervalSinceReferenceDate)
                } else {
                    add(fact, key: "none", label: dimension == .monthResolved ? "Not Resolved" : "Not Filed", order: .greatestFiniteMagnitude)
                }
            case .submissionMethod:
                let label = fact.isSubmitted ? fact.submissionMethod : "Not Filed"
                add(fact, key: label, label: label)
            case .county:
                add(fact, key: fact.county.lowercased(), label: fact.county.isEmpty ? "No County" : fact.county)
            case .municipality:
                add(fact, key: fact.municipality.lowercased(), label: fact.municipality.isEmpty ? "No Municipality" : fact.municipality)
            case .tag:
                if fact.tags.isEmpty {
                    add(fact, key: "", label: "No Tag")
                }
                for tag in Set(fact.tags) {
                    add(fact, key: tag.lowercased(), label: tag)
                }
            case .appealVenue:
                for venue in Set(fact.appealVenues) {
                    add(fact, key: venue, label: venue)
                }
            case .appealOutcome:
                guard fact.appealCount > 0 else { continue }
                if let outcome = fact.latestAppealOutcome {
                    add(fact, key: outcome.rawValue, label: outcome.displayName, color: outcome.colorHex)
                } else {
                    add(fact, key: "undecided", label: "Undecided")
                }
            case .exemption:
                var seen = Set<String>()
                for exemption in fact.exemptions where seen.insert(exemption.code).inserted {
                    add(fact, key: exemption.code, label: exemption.name.isEmpty ? exemption.code : exemption.name)
                }
            }
        }

        var result = Array(groups.values)
        if dimension.isTimeSeries {
            result = zeroFilled(result, dimension, calendar)
        }
        return result
    }

    private static func overdueBucket(_ days: Int) -> (label: String, order: Int) {
        switch days {
        case ...5: ("Up to 5 business days", 0)
        case 6...10: ("6–10 business days", 1)
        case 11...20: ("11–20 business days", 2)
        case 21...60: ("21–60 business days", 3)
        default: ("Over 60 business days", 4)
        }
    }

    private static func responseBucket(_ fact: ReportFact) -> (label: String, order: Int) {
        guard fact.isSubmitted else { return ("Not Filed", 9) }
        guard let days = fact.daysToFirstResponse else { return ("No Answer Yet", 8) }
        switch days {
        case ...7: return ("Within a week", 0)
        case 8...14: return ("8–14 days", 1)
        case 15...30: return ("15–30 days", 2)
        case 31...60: return ("31–60 days", 3)
        case 61...90: return ("61–90 days", 4)
        case 91...180: return ("91–180 days", 5)
        default: return ("Over 180 days", 6)
        }
    }

    private static func period(of date: Date, _ dimension: ReportDimension, _ calendar: Calendar) -> (key: String, label: String, start: Date)? {
        let components = calendar.dateComponents([.year, .month], from: date)
        guard let year = components.year, let month = components.month else { return nil }
        switch dimension {
        case .yearFiled:
            guard let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) else { return nil }
            return (String(year), String(year), start)
        case .quarterFiled:
            let quarter = (month - 1) / 3 + 1
            guard let start = calendar.date(from: DateComponents(year: year, month: (quarter - 1) * 3 + 1, day: 1)) else { return nil }
            return (String(format: "%04d-Q%d", year, quarter), "Q\(quarter) \(year)", start)
        default:
            guard let start = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return nil }
            return (String(format: "%04d-%02d", year, month), ReportFormat.month(start), start)
        }
    }

    /// Fills the periods between the first and last with empty groups, so
    /// a chart over time shows the quiet months too.
    private static func zeroFilled(_ groups: [ReportGroup], _ dimension: ReportDimension, _ calendar: Calendar) -> [ReportGroup] {
        let dated = groups.filter { $0.key != "none" }
        guard let first = dated.compactMap(\.order).min(), let last = dated.compactMap(\.order).max() else { return groups }
        let step: DateComponents = switch dimension {
        case .yearFiled: DateComponents(year: 1)
        case .quarterFiled: DateComponents(month: 3)
        default: DateComponents(month: 1)
        }
        var existing = Set(groups.map(\.key))
        var filled = groups
        var cursor = Date(timeIntervalSinceReferenceDate: first)
        let end = Date(timeIntervalSinceReferenceDate: last)
        var guardCount = 0
        while cursor < end, guardCount < 1200 {
            guardCount += 1
            guard let next = calendar.date(byAdding: step, to: cursor) else { break }
            cursor = next
            if let period = period(of: cursor, dimension, calendar), !existing.contains(period.key) {
                existing.insert(period.key)
                filled.append(ReportGroup(key: period.key, label: period.label, order: period.start.timeIntervalSinceReferenceDate, facts: []))
            }
        }
        return filled
    }

    // MARK: Figures

    /// Median of whole numbers; nil for none.
    static func median(_ values: [Int]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2
            : Double(sorted[middle])
    }

    /// Median of money amounts, to the cent; nil for none.
    static func median(_ values: [Decimal]) -> Decimal? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        guard sorted.count.isMultiple(of: 2) else { return sorted[middle] }
        var midpoint = (sorted[middle - 1] + sorted[middle]) / 2
        var rounded = Decimal()
        NSDecimalRound(&rounded, &midpoint, 2, .bankers)
        return rounded
    }

    static func average(_ values: [Int]) -> Double? {
        values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count)
    }

    private static func rate(_ part: Int, _ whole: Int) -> ReportValue {
        .percent(whole > 0 ? Double(part) / Double(whole) : nil)
    }

    /// One figure over a set of requests. `exemptionCode` narrows the
    /// exemption figures to one exemption (when grouping by exemption).
    static func measure(_ measure: ReportMeasure, over facts: [ReportFact], exemptionCode: String? = nil) -> ReportValue {
        switch measure {
        case .requests: return .count(facts.count)
        case .submitted: return .count(facts.count(where: \.isSubmitted))
        case .open: return .count(facts.count(where: { $0.isOpen }))
        case .resolved: return .count(facts.count(where: { !$0.isOpen }))
        case .overdue: return .count(facts.count(where: \.isOverdue))
        case .dueThisWeek: return .count(facts.count(where: \.isDueThisWeek))
        case .followUpsDue: return .count(facts.count(where: \.isFollowUpDue))
        case .released: return .count(facts.count(where: { $0.outcome == .released }))
        case .partial: return .count(facts.count(where: { $0.outcome == .partial }))
        case .noRecords: return .count(facts.count(where: { $0.outcome == .noRecords }))
        case .denied: return .count(facts.count(where: { $0.outcome == .denied }))
        case .withdrawn: return .count(facts.count(where: { $0.outcome == .withdrawn }))
        case .releaseRate:
            return rate(facts.count(where: { $0.outcome == .released }), facts.count(where: \.isDecided))
        case .denialRate:
            return rate(facts.count(where: { $0.outcome == .denied }), facts.count(where: \.isDecided))
        case .onTimeRate:
            let measured = facts.filter(\.compliance.isMeasured)
            return rate(measured.count(where: { $0.compliance == .onTime }), measured.count)
        case .missedDeadlines:
            return .count(facts.count(where: \.compliance.isMiss))
        case .extensions:
            return .count(facts.count(where: \.wasExtended))
        case .medianDaysToAcknowledge:
            return .days(median(facts.compactMap(\.daysToAcknowledge)))
        case .medianDaysToFirstResponse:
            return .days(median(facts.compactMap(\.daysToFirstResponse)))
        case .averageDaysToFirstResponse:
            return .days(average(facts.compactMap(\.daysToFirstResponse)))
        case .medianBusinessDaysToFirstResponse:
            return .days(median(facts.compactMap(\.businessDaysToFirstResponse)))
        case .medianDaysToComplete:
            return .days(median(facts.compactMap(\.daysToComplete)))
        case .averageDaysToComplete:
            return .days(average(facts.compactMap(\.daysToComplete)))
        case .longestDaysToComplete:
            return .days(facts.compactMap(\.daysToComplete).max().map(Double.init))
        case .averageDaysOverdue:
            return .days(average(facts.compactMap(\.overdueBusinessDays)))
        case .mostDaysOverdue:
            return .days(facts.compactMap(\.overdueBusinessDays).max().map(Double.init))
        case .feesBilled: return .money(facts.reduce(Decimal.zero) { $0 + $1.fees.billed })
        case .feesPaid: return .money(facts.reduce(Decimal.zero) { $0 + $1.fees.paid })
        case .feesOutstanding: return .money(facts.reduce(Decimal.zero) { $0 + $1.fees.outstanding })
        case .feesWaived: return .money(facts.reduce(Decimal.zero) { $0 + $1.fees.waived })
        case .feesEstimated: return .money(facts.reduce(Decimal.zero) { $0 + $1.feesEstimated })
        case .paidPerRelease:
            let releases = facts.count(where: { $0.outcome == .released || $0.outcome == .partial })
            guard releases > 0 else { return .money(.zero) }
            let paid = facts.reduce(Decimal.zero) { $0 + $1.fees.paid }
            var share = paid / Decimal(releases)
            var rounded = Decimal()
            NSDecimalRound(&rounded, &share, 2, .bankers)
            return .money(rounded)
        case .documents: return .count(facts.reduce(0) { $0 + $1.documentCount })
        case .recordsReleased: return .count(facts.reduce(0) { $0 + $1.recordsReleasedDocuments })
        case .emailsSent: return .count(facts.reduce(0) { $0 + $1.emailsSent })
        case .emailsReceived: return .count(facts.reduce(0) { $0 + $1.emailsReceived })
        case .appealed:
            return .count(facts.count(where: { $0.isSubmitted && $0.isAppealed }))
        case .appealRate:
            return rate(facts.count(where: { $0.isSubmitted && $0.isAppealed }), facts.count(where: \.isSubmitted))
        case .appealsDecided:
            return .count(facts.reduce(0) { $0 + $1.appealsDecided })
        case .appealWins:
            return .count(facts.count(where: \.appealWon))
        case .appealWinRate:
            return rate(facts.count(where: \.appealWon), facts.count(where: { $0.appealsDecided > 0 }))
        case .exemptionsClaimed:
            return .count(facts.reduce(0) { total, fact in
                total + fact.exemptions.count(where: { exemptionCode == nil || $0.code == exemptionCode })
            })
        case .exemptionWinRate:
            let claims = facts.flatMap(\.exemptions).filter { exemptionCode == nil || $0.code == exemptionCode }
            return rate(claims.count(where: { $0.outcome.isWin }), claims.count(where: { $0.outcome.isResolved }))
        }
    }
}
