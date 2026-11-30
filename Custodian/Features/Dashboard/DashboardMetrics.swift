//
//  DashboardMetrics.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Pure metric computation for the dashboard — testable without views.
//

import Foundation

/// One row of the exemption ledger rollup: how often an exemption has been
/// claimed against this user, and how they've fared challenging it.
nonisolated struct ExemptionStat: Identifiable, Equatable {
    var code: String
    var name: String
    /// Times agencies claimed it.
    var claims: Int
    /// Claims resolved after a challenge (sustained, released, withdrawn).
    var challenged: Int
    /// Resolved in the requester's favor (released or withdrawn).
    var wins: Int

    var id: String { code }

    /// Personal win rate over resolved challenges; nil until one resolves.
    var winRate: Double? {
        challenged > 0 ? Double(wins) / Double(challenged) : nil
    }
}

@MainActor
struct DashboardMetrics {
    let totalCount: Int
    let openCount: Int
    let dueThisWeek: [RecordsRequest]
    let overdue: [RecordsRequest]
    let recentlyCompleted: [RecordsRequest]
    let averageResponseDays: Double?
    let medianResponseDays: Double?
    /// How many completed requests the response-time stats are computed over.
    let responseSampleCount: Int
    let denialRate: Double?
    let deniedCount: Int
    let decidedCount: Int
    let appealRate: Double?
    let appealedCount: Int
    let submittedCount: Int
    /// Paid, less refunds.
    let feesPaid: Decimal
    /// Charged and neither paid nor waived, summed request by request.
    let feesOutstanding: Decimal
    let feesWaived: Decimal
    /// Everything billed: on every request, the larger of what was charged
    /// and what was settled (a payment logged without a charge still
    /// counts). Always equals paid + outstanding + waived.
    let feesBilled: Decimal
    /// Earliest deadline among the requests due this week.
    let nextDueDate: Date?
    /// How far past due the most-overdue request is, in business days —
    /// the same figure that request's overdue badge shows.
    let oldestOverdueDays: Int?
    /// Requests filed per month over the trailing twelve months, by the
    /// date each was submitted — never the date it was created or imported.
    let perMonth: [(month: Date, count: Int)]
    /// Requests with no submission date (drafts, undated imports), which
    /// the monthly chart leaves out rather than guess a month for.
    let unsubmittedCount: Int
    let statusBreakdown: [(key: String, name: String, colorHex: String, count: Int)]
    let topAgencies: [AgencyReportRow]
    /// Distinct agencies across all requests (topAgencies is capped at 5).
    let agencyCount: Int
    /// Every exemption claimed, most often first.
    let exemptionStats: [ExemptionStat]

    /// Deadline figures (overdue, due this week, oldest overdue) come from
    /// `agenda` — the same `DeadlineAgendaService` snapshot Up Next and the
    /// request list read — never from a second calculation here. Archived
    /// requests count toward nothing.
    init(
        requests allRequests: [RecordsRequest],
        statusCatalog: StatusCatalog,
        agenda: DeadlineAgenda,
        now: Date = .now
    ) {
        let requests = allRequests.unarchived
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        // Thirty calendar days, today included.
        let windowStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        // Only a closed status makes a completion date mean anything: an
        // import can carry a completed date on a request still awaiting a
        // response, and a mistyped future date isn't "recent".
        let resolved = requests.filter { request in
            guard let completedAt = request.completedAt else { return false }
            return !statusCatalog.isOpen(request.statusKey) && completedAt <= now
        }

        totalCount = requests.count
        openCount = requests.count(where: { statusCatalog.isOpen($0.statusKey) })

        dueThisWeek = agenda.dueThisWeekRequests
        overdue = agenda.overdueRequests
        nextDueDate = agenda.nextDueDate
        oldestOverdueDays = agenda.oldestOverdueBusinessDays

        recentlyCompleted = resolved
            .filter { ($0.completedAt ?? .distantPast) >= windowStart }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }

        let durations = resolved.compactMap(\.responseDurationDays).sorted()
        responseSampleCount = durations.count
        averageResponseDays = durations.isEmpty
            ? nil
            : Double(durations.reduce(0, +)) / Double(durations.count)
        if durations.isEmpty {
            medianResponseDays = nil
        } else if durations.count.isMultiple(of: 2) {
            medianResponseDays = Double(durations[durations.count / 2 - 1] + durations[durations.count / 2]) / 2
        } else {
            medianResponseDays = Double(durations[durations.count / 2])
        }

        // "Decided" = every substantive agency outcome: records provided,
        // no responsive records, or denial. Withdrawn/closed are excluded —
        // the agency never decided anything.
        deniedCount = requests.count(where: { $0.statusKey == BuiltInStatus.denied.rawValue })
        decidedCount = requests.count(where: {
            $0.statusKey == BuiltInStatus.completed.rawValue
                || $0.statusKey == BuiltInStatus.noResponsiveRecords.rawValue
                || $0.statusKey == BuiltInStatus.denied.rawValue
        })
        denialRate = decidedCount > 0 ? Double(deniedCount) / Double(decidedCount) : nil

        // Appeals are entities now; a request counts once no matter how many
        // rounds it went (GRC then court), and history survives status moves.
        // Out of submitted requests, so the rate can never pass 100%.
        appealedCount = requests.count(where: {
            $0.submittedAt != nil && (
                !$0.appealList.isEmpty
                    || $0.statusKey == BuiltInStatus.appealed.rawValue
                    || $0.statusKey == BuiltInStatus.litigation.rawValue
            )
        })
        submittedCount = requests.count(where: { $0.submittedAt != nil })
        appealRate = submittedCount > 0 ? Double(appealedCount) / Double(submittedCount) : nil

        // Settled per request (see FeeSettlement), then summed.
        let fees = requests.map(\.feeSettlement).reduce(FeeSettlement.zero, +)
        feesPaid = fees.paid
        feesOutstanding = fees.outstanding
        feesWaived = fees.waived
        feesBilled = fees.billed

        perMonth = Self.perMonth(requests, endingAt: now, calendar: calendar)
        unsubmittedCount = requests.count(where: { $0.submittedAt == nil })

        // Grouped by the requests' own status keys, so a request in a status
        // the catalog no longer defines still counts (under its fallback
        // name) and the donut's total always matches Open Requests' total.
        let catalogOrder = Dictionary(
            statusCatalog.definitions.enumerated().map { ($0.element.key, $0.offset) },
            uniquingKeysWith: { first, _ in first }
        )
        statusBreakdown = Dictionary(grouping: requests, by: \.statusKey)
            .map { key, items in
                (key: key, name: statusCatalog.name(for: key), colorHex: statusCatalog.colorHex(for: key), count: items.count)
            }
            .sorted { lhs, rhs in
                let left = catalogOrder[lhs.key] ?? Int.max
                let right = catalogOrder[rhs.key] ?? Int.max
                return left != right ? left < right : lhs.key < rhs.key
            }

        // The By Agency report's rows: grouped by agency identity (two
        // agencies that share a name stay apart), ties broken by name.
        let agencyRows = AgencyReportRow.rows(for: requests, statusCatalog: statusCatalog)
        agencyCount = agencyRows.count
        topAgencies = Array(agencyRows.prefix(5))

        // The exemption ledger rollup: what agencies claim, and how those
        // claims fared when challenged.
        var statsByCode: [String: ExemptionStat] = [:]
        for claim in requests.flatMap(\.exemptionList) {
            var stat = statsByCode[claim.code] ?? ExemptionStat(
                code: claim.code, name: claim.displayName, claims: 0, challenged: 0, wins: 0
            )
            stat.claims += 1
            if claim.outcome.isResolved { stat.challenged += 1 }
            if claim.outcome.isWin { stat.wins += 1 }
            statsByCode[claim.code] = stat
        }
        exemptionStats = statsByCode.values
            .sorted { $0.claims != $1.claims ? $0.claims > $1.claims : $0.code < $1.code }
    }
}

extension DashboardMetrics {
    /// Requests filed in each of the twelve months ending with `now`'s
    /// month, zero-filled and oldest first. Counts the submitted date only:
    /// an import or creation date says nothing about when a request was
    /// filed.
    static func perMonth(_ requests: [RecordsRequest], endingAt now: Date, calendar: Calendar = .current) -> [(month: Date, count: Int)] {
        let today = calendar.startOfDay(for: now)
        var counts: [Date: Int] = [:]
        var months: [Date] = []
        for offset in stride(from: 11, through: 0, by: -1) {
            if let month = calendar.date(byAdding: .month, value: -offset, to: today),
               let start = calendar.dateInterval(of: .month, for: month)?.start {
                months.append(start)
                counts[start] = 0
            }
        }
        for request in requests {
            guard let submitted = request.submittedAt else { continue }
            if let start = calendar.dateInterval(of: .month, for: submitted)?.start, counts[start] != nil {
                counts[start, default: 0] += 1
            }
        }
        return months.map { (month: $0, count: counts[$0] ?? 0) }
    }
}
