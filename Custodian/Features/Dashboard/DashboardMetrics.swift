//
//  DashboardMetrics.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Pure metric computation for the dashboard — testable without views.
//  The Dashboard shows today's work (what is late, due, waiting on a
//  follow-up or a payment); the rates and breakdowns here also answer an
//  assistant's `get_dashboard`. Trends and analysis are Statistics'.
//

import Foundation

/// A request with a fee still to pay.
@MainActor
struct FeeOwed: Identifiable {
    let request: RecordsRequest
    /// Charged and neither paid nor waived.
    let amount: Decimal

    var id: UUID { request.uid }
}

@MainActor
struct DashboardMetrics {
    let totalCount: Int
    let openCount: Int
    let dueThisWeek: [RecordsRequest]
    let overdue: [RecordsRequest]
    /// Past due, chased after the due date and waiting for the answer,
    /// soonest follow-up first: shown, not counted as overdue.
    let chasedWaiting: [RecordsRequest]
    /// Requests whose follow-up date has arrived, longest waiting first:
    /// the agenda's own list.
    let followUpsDue: [FollowUpEntry]
    /// Requests with a fee outstanding, largest first. Their amounts sum
    /// to `feesOutstanding`.
    let feesOwed: [FeeOwed]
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
    let statusBreakdown: [(key: String, name: String, colorHex: String, count: Int)]
    /// The five most-requested agencies.
    let topAgencies: [AgencyReportRow]

    /// Nothing is overdue, due for a follow-up or unpaid.
    var isCaughtUp: Bool {
        overdue.isEmpty && followUpsDue.isEmpty && feesOwed.isEmpty
    }

    /// Deadline figures (overdue, due this week, oldest overdue, follow-ups
    /// due) come from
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
        chasedWaiting = agenda.chasedWaiting.map(\.request)
        nextDueDate = agenda.nextDueDate
        oldestOverdueDays = agenda.oldestOverdueBusinessDays
        followUpsDue = agenda.followUpsDue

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
        feesOwed = requests
            .map { FeeOwed(request: $0, amount: $0.feeSettlement.outstanding) }
            .filter { $0.amount > 0 }
            .sorted { lhs, rhs in
                lhs.amount != rhs.amount
                    ? lhs.amount > rhs.amount
                    : lhs.request.displayTitle.localizedStandardCompare(rhs.request.displayTitle) == .orderedAscending
            }

        // Grouped by the requests' own status keys, so a request in a status
        // the catalog no longer defines still counts (under its fallback
        // name) and the breakdown always adds up to the request total.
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
        topAgencies = Array(AgencyReportRow.rows(for: requests, statusCatalog: statusCatalog).prefix(5))
    }
}
