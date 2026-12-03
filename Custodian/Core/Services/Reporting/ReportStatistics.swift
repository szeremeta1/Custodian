//
//  ReportStatistics.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Everything the Statistics page charts, worked out once from the
//  report facts in scope with the report engine's own figures, so a
//  number on a chart is the number the matching report prints.
//

import Foundation

nonisolated struct ReportStatistics: Sendable {
    nonisolated struct Slice: Sendable, Identifiable, Hashable {
        var id: String
        var label: String
        var count: Int
        /// The group's own color (a status, an outcome); nil when it has
        /// none and the chart should pick from its palette.
        var colorHex: String?
    }

    nonisolated struct MonthPoint: Sendable, Identifiable, Hashable {
        var month: Date
        var filed: Int
        var resolved: Int
        /// Requests open at the end of the month (filed by then, not yet
        /// resolved by then).
        var openAtEnd: Int
        var paid: Decimal
        var id: Date { month }
    }

    nonisolated struct Bucket: Sendable, Identifiable, Hashable {
        var label: String
        var count: Int
        var id: String { label }
    }

    nonisolated struct ComplianceRow: Sendable, Identifiable, Hashable {
        var id: String
        var label: String
        var onTime: Int
        var late: Int
        var overdue: Int
        var measured: Int { onTime + late + overdue }
        var onTimeRate: Double? { measured > 0 ? Double(onTime) / Double(measured) : nil }
    }

    nonisolated struct AgencyRow: Sendable, Identifiable, Hashable {
        var id: String
        var name: String
        var requests: Int
        var open: Int
        var overdue: Int
        var medianDaysToFirstResponse: Double?
        var onTimeRate: Double?
        var releaseRate: Double?
        var paid: Decimal
    }

    nonisolated struct ExemptionRow: Sendable, Identifiable, Hashable {
        var id: String
        var name: String
        var claims: Int
        var wins: Int
        var challenged: Int
    }

    // MARK: Headline figures

    var requestCount: Int
    var filedCount: Int
    var openCount: Int
    var overdueCount: Int
    var dueThisWeekCount: Int
    var followUpsDueCount: Int
    var onTimeRate: Double?
    var measuredDeadlines: Int
    var medianDaysToFirstResponse: Double?
    var medianBusinessDaysToFirstResponse: Double?
    var medianDaysToComplete: Double?
    var medianDaysToAcknowledge: Double?
    var releaseRate: Double?
    var denialRate: Double?
    var appealRate: Double?
    var appealWinRate: Double?
    var fees: FeeSettlement
    var paidPerRelease: Decimal
    var documentCount: Int
    var recordsReleasedDocuments: Int
    var emailsSent: Int
    var emailsReceived: Int
    var oldestOverdueDays: Int?

    // MARK: Series

    var months: [MonthPoint]
    var outcomes: [Slice]
    var statuses: [Slice]
    var compliance: [Slice]
    var responseTimes: [Bucket]
    var overdueAging: [Bucket]
    var complianceByLaw: [ComplianceRow]
    var agencies: [AgencyRow]
    var exemptions: [ExemptionRow]
    var methods: [Slice]

    var isEmpty: Bool { requestCount == 0 }

    init(facts: [ReportFact], asOf now: Date, calendar: Calendar, monthCount: Int = 12) {
        func int(_ value: ReportValue) -> Int { value.number.map { Int($0) } ?? 0 }
        func double(_ value: ReportValue) -> Double? { value.number }
        func money(_ value: ReportValue) -> Decimal {
            if case .money(let amount) = value { return amount }
            return .zero
        }
        let measure = { (measure: ReportMeasure) in ReportEngine.measure(measure, over: facts) }

        requestCount = facts.count
        filedCount = int(measure(.submitted))
        openCount = facts.count(where: { $0.isOpen && $0.outcome != .draft })
        overdueCount = int(measure(.overdue))
        dueThisWeekCount = int(measure(.dueThisWeek))
        followUpsDueCount = int(measure(.followUpsDue))
        onTimeRate = double(measure(.onTimeRate))
        measuredDeadlines = facts.count(where: \.compliance.isMeasured)
        medianDaysToFirstResponse = double(measure(.medianDaysToFirstResponse))
        medianBusinessDaysToFirstResponse = double(measure(.medianBusinessDaysToFirstResponse))
        medianDaysToComplete = double(measure(.medianDaysToComplete))
        medianDaysToAcknowledge = double(measure(.medianDaysToAcknowledge))
        releaseRate = double(measure(.releaseRate))
        denialRate = double(measure(.denialRate))
        appealRate = double(measure(.appealRate))
        appealWinRate = double(measure(.appealWinRate))
        fees = facts.map(\.fees).reduce(FeeSettlement.zero, +)
        paidPerRelease = money(measure(.paidPerRelease))
        documentCount = int(measure(.documents))
        recordsReleasedDocuments = int(measure(.recordsReleased))
        emailsSent = int(measure(.emailsSent))
        emailsReceived = int(measure(.emailsReceived))
        oldestOverdueDays = facts.compactMap(\.overdueBusinessDays).max()

        months = Self.months(facts, asOf: now, calendar: calendar, count: monthCount)

        func slices(_ dimension: ReportDimension) -> [Slice] {
            ReportEngine.groups(of: facts, by: dimension, calendar: calendar)
                .filter { !$0.facts.isEmpty }
                .sorted { ($0.order ?? 0, $1.facts.count, $0.label) < ($1.order ?? 0, $0.facts.count, $1.label) }
                .map { Slice(id: $0.key, label: $0.label, count: $0.facts.count, colorHex: $0.colorHex) }
        }
        outcomes = slices(.outcome)
        statuses = slices(.status)
        compliance = slices(.deadline).filter { $0.id != ReportCompliance.notMeasured.displayName }
        methods = slices(.submissionMethod)

        func buckets(_ dimension: ReportDimension) -> [Bucket] {
            ReportEngine.groups(of: facts, by: dimension, calendar: calendar)
                .sorted { ($0.order ?? 0) < ($1.order ?? 0) }
                .map { Bucket(label: $0.label, count: $0.facts.count) }
        }
        responseTimes = buckets(.responseTime).filter { $0.label != "Not Filed" }
        overdueAging = buckets(.overdueAge)

        complianceByLaw = ReportEngine.groups(of: facts, by: .law, calendar: calendar)
            .map { group in
                ComplianceRow(
                    id: group.key,
                    label: group.label,
                    onTime: group.facts.count(where: { $0.compliance == .onTime }),
                    late: group.facts.count(where: { if case .late = $0.compliance { return true }; return false }),
                    overdue: group.facts.count(where: \.isOverdue)
                )
            }
            .filter { $0.measured > 0 }
            .sorted { $0.measured != $1.measured ? $0.measured > $1.measured : $0.label < $1.label }

        agencies = ReportEngine.groups(of: facts, by: .agency, calendar: calendar)
            .map { group in
                AgencyRow(
                    id: group.key,
                    name: group.label,
                    requests: group.facts.count,
                    open: group.facts.count(where: { $0.isOpen && $0.outcome != .draft }),
                    overdue: group.facts.count(where: \.isOverdue),
                    medianDaysToFirstResponse: ReportEngine.measure(.medianDaysToFirstResponse, over: group.facts).number,
                    onTimeRate: ReportEngine.measure(.onTimeRate, over: group.facts).number,
                    releaseRate: ReportEngine.measure(.releaseRate, over: group.facts).number,
                    paid: group.facts.reduce(Decimal.zero) { $0 + $1.fees.paid }
                )
            }
            .sorted { $0.requests != $1.requests ? $0.requests > $1.requests : $0.name.localizedStandardCompare($1.name) == .orderedAscending }

        exemptions = Self.exemptionRows(for: facts)
    }

    /// Every exemption claimed on these requests, the most claimed first.
    static func exemptionRows(for facts: [ReportFact]) -> [ExemptionRow] {
        var rows: [String: ExemptionRow] = [:]
        for exemption in facts.flatMap(\.exemptions) {
            var row = rows[exemption.code] ?? ExemptionRow(
                id: exemption.code, name: exemption.name.isEmpty ? exemption.code : exemption.name, claims: 0, wins: 0, challenged: 0
            )
            row.claims += 1
            if exemption.outcome.isResolved { row.challenged += 1 }
            if exemption.outcome.isWin { row.wins += 1 }
            rows[exemption.code] = row
        }
        return rows.values.sorted { $0.claims != $1.claims ? $0.claims > $1.claims : $0.id < $1.id }
    }

    /// The trailing months ending with `now`'s, oldest first, zero-filled.
    /// Counted by the real filed and resolved dates, never by when a
    /// record was created or imported.
    static func months(_ facts: [ReportFact], asOf now: Date, calendar: Calendar, count: Int) -> [MonthPoint] {
        let today = calendar.startOfDay(for: now)
        var starts: [Date] = []
        for offset in stride(from: count - 1, through: 0, by: -1) {
            if let month = calendar.date(byAdding: .month, value: -offset, to: today),
               let start = calendar.dateInterval(of: .month, for: month)?.start {
                starts.append(start)
            }
        }
        func monthStart(_ date: Date?) -> Date? {
            date.flatMap { calendar.dateInterval(of: .month, for: $0)?.start }
        }
        var filed: [Date: Int] = [:]
        var resolved: [Date: Int] = [:]
        var paid: [Date: Decimal] = [:]
        for fact in facts {
            if let start = monthStart(fact.submittedAt) { filed[start, default: 0] += 1 }
            if let start = monthStart(fact.completedAt) { resolved[start, default: 0] += 1 }
            for event in fact.events where event.category == .fee && event.countsTowardTotals {
                guard let amount = event.amount, event.feeKind == .paid || event.feeKind == .refunded,
                      let start = monthStart(event.date) else { continue }
                paid[start, default: .zero] += amount
            }
        }
        return starts.map { start in
            let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
            let openAtEnd = facts.count { fact in
                guard let submitted = fact.submittedAt, submitted < end else { return false }
                guard let completed = fact.completedAt else { return fact.isOpen }
                return completed >= end
            }
            return MonthPoint(month: start, filed: filed[start] ?? 0, resolved: resolved[start] ?? 0, openAtEnd: openAtEnd, paid: paid[start] ?? .zero)
        }
    }
}
