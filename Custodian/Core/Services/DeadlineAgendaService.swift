//
//  DeadlineAgendaService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The single source of truth for "what is due and what is late". The
//  dashboard tiles, Up Next, Needs Attention, and the request list's
//  Overdue / Due This Week filters all read the same agenda, so their counts
//  and day figures can never disagree. The Dock badge, the menu bar item
//  and follow-up reminders read it too. Archived requests are left out
//  here, once, so none of those places ever counts one. All day counting
//  is delegated to the deadline engine.
//

import Foundation

/// One dated obligation: a response the agency owes, or an appeal the
/// requester still has to file.
@MainActor
struct AgendaEntry: Identifiable {
    enum Kind: Equatable {
        case response
        case appealFiling
    }

    let request: RecordsRequest
    let kind: Kind
    let dueDate: Date
    /// The response-deadline assessment (inactive for appeal entries,
    /// whose clock is calendar-day and rendered by `AppealFilingBadge`).
    let assessment: DeadlineAssessment
    let appeal: Appeal?
    /// An appeal's filing deadline has passed while it was still being
    /// prepared — the one deadline the requester owns.
    var isAppealWindowClosed = false

    var id: String {
        "\(request.uid.uuidString)-\(kind == .response ? "response" : "appeal")"
    }

    /// Overdue and ours to act on (see `DeadlineAssessment.isOverdue`).
    var isOverdue: Bool {
        kind == .response && assessment.isOverdue
    }

    /// Past due, chased after the due date, and waiting for the answer.
    var isChasedWaiting: Bool {
        kind == .response && assessment.isChasedWaiting
    }

    /// The next follow-up date of a chased request: what it waits until.
    var waitingUntil: Date? {
        if case .chased(_, let until, _) = assessment.standing { return until }
        return nil
    }

    /// Late, whoever owes it: an agency's overdue response or a missed
    /// appeal filing.
    var isPastDue: Bool {
        isOverdue || isAppealWindowClosed
    }

    /// Business days past due, as counted by the deadline engine.
    var businessDaysOverdue: Int? {
        if case .overdue(let days) = assessment.phase { return days }
        return nil
    }
}

/// A request whose follow-up date has arrived: it is the requester's
/// turn to chase the agency.
@MainActor
struct FollowUpEntry: Identifiable {
    let request: RecordsRequest
    /// The follow-up date (computed, set by hand, or snoozed to).
    let date: Date
    /// Business days since that date, on the request's own holiday
    /// calendar: 0 on the day itself.
    let businessDaysLate: Int

    var id: UUID { request.uid }
}

/// A snapshot of every running deadline at one moment.
@MainActor
struct DeadlineAgenda {
    /// Responses past due, most overdue first.
    let overdue: [AgendaEntry]
    /// Responses due from today through the next seven calendar days,
    /// soonest first.
    let dueThisWeek: [AgendaEntry]
    /// Every running obligation (responses and appeal filings) in date
    /// order — the Up Next column.
    let upNext: [AgendaEntry]
    /// Requests whose follow-up date is today or earlier, longest
    /// waiting first.
    let followUpsDue: [FollowUpEntry]
    /// Responses past due that we chased after the due date and are
    /// waiting on, soonest follow-up first. Not overdue: they return to
    /// `overdue` when their follow-up date comes with no answer.
    var chasedWaiting: [AgendaEntry] = []

    var overdueRequests: [RecordsRequest] { overdue.map(\.request) }
    var dueThisWeekRequests: [RecordsRequest] { dueThisWeek.map(\.request) }

    /// The earliest deadline among the requests due this week.
    var nextDueDate: Date? { dueThisWeek.first?.dueDate }

    /// How late the most-overdue request is, in the same business days
    /// every overdue badge shows.
    var oldestOverdueBusinessDays: Int? { overdue.first?.businessDaysOverdue }

    /// The first `limit` Up Next entries, and what was left out (and how
    /// much of that is past due, missed appeal filings included), so a
    /// shortened list can say so instead of silently stopping.
    func upNextPage(limit: Int) -> (shown: [AgendaEntry], hiddenCount: Int, hiddenOverdueCount: Int) {
        let shown = Array(upNext.prefix(limit))
        let hidden = upNext.dropFirst(limit)
        return (shown, hidden.count, hidden.count(where: \.isPastDue))
    }
}

@MainActor
final class DeadlineAgendaService {
    private let deadlineEngine: DeadlineEngine
    private let statusCatalog: StatusCatalog

    init(deadlineEngine: DeadlineEngine, statusCatalog: StatusCatalog) {
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
    }

    /// The assessment every badge and filter renders for a request.
    func assessment(for request: RecordsRequest, asOf now: Date = .now) -> DeadlineAssessment {
        deadlineEngine.assessment(for: request, statusCatalog: statusCatalog, asOf: now)
    }

    /// Whether a response falls due from today through the next seven
    /// calendar days and isn't already late — the Due This Week tile and
    /// the list filter of the same name.
    func isDueThisWeek(_ request: RecordsRequest, asOf now: Date = .now) -> Bool {
        guard !request.isArchived else { return false }
        let assessment = assessment(for: request, asOf: now)
        guard let due = assessment.dueDate else { return false }
        return isDueThisWeek(dueDate: due, assessment: assessment, asOf: now)
    }

    /// Whether it is time to chase a request: its follow-up date is today
    /// or earlier and it isn't archived. The rule behind every Follow up
    /// badge, the Follow-Up Due filter, reports and reminders.
    func isFollowUpDue(_ request: RecordsRequest, asOf now: Date = .now) -> Bool {
        !request.isArchived && deadlineEngine.isFollowUpDue(for: request, statusCatalog: statusCatalog, asOf: now)
    }

    private func isDueThisWeek(dueDate: Date, assessment: DeadlineAssessment, asOf now: Date) -> Bool {
        let calendar = deadlineEngine.calendar
        let today = calendar.startOfDay(for: now)
        let weekAhead = calendar.date(byAdding: .day, value: 7, to: today) ?? today
        // Only a deadline still to come: a past-due request we chased
        // isn't overdue, but it isn't due this week either.
        guard assessment.phase != .inactive, !assessment.isPastDue else { return false }
        return calendar.startOfDay(for: dueDate) <= weekAhead
    }

    /// Every running deadline among `requests`. Archived requests have none.
    func agenda(for requests: [RecordsRequest], asOf now: Date = .now) -> DeadlineAgenda {
        let calendar = deadlineEngine.calendar
        let today = calendar.startOfDay(for: now)

        var responses: [AgendaEntry] = []
        var appeals: [AgendaEntry] = []
        var followUps: [FollowUpEntry] = []
        for request in requests.unarchived {
            if isFollowUpDue(request, asOf: now),
               let date = deadlineEngine.followUpDate(for: request, statusCatalog: statusCatalog) {
                followUps.append(FollowUpEntry(
                    request: request,
                    date: date,
                    businessDaysLate: -deadlineEngine.businessDaysUntilFollowUp(date, lawID: request.lawID, asOf: now)
                ))
            }
            // A request no law gives a deadline has no response entry: a
            // date its agency gave is an estimate, followed up, not due.
            let assessment = assessment(for: request, asOf: now)
            if let due = assessment.dueDate {
                responses.append(AgendaEntry(
                    request: request,
                    kind: .response,
                    dueDate: due,
                    assessment: assessment,
                    appeal: nil
                ))
            }
            if let appeal = request.currentAppeal,
               appeal.status == .preparing,
               let deadline = appeal.filingDeadline {
                appeals.append(AgendaEntry(
                    request: request,
                    kind: .appealFiling,
                    dueDate: deadline,
                    assessment: .inactive,
                    appeal: appeal,
                    isAppealWindowClosed: calendar.startOfDay(for: deadline) < today
                ))
            }
        }

        let overdue = responses
            .filter(\.isOverdue)
            .sorted { lhs, rhs in
                let left = lhs.businessDaysOverdue ?? 0
                let right = rhs.businessDaysOverdue ?? 0
                return left != right ? left > right : lhs.dueDate < rhs.dueDate
            }
        let dueThisWeek = responses
            .filter { isDueThisWeek(dueDate: $0.dueDate, assessment: $0.assessment, asOf: now) }
            .sorted { $0.dueDate < $1.dueDate }
        let upNext = (responses + appeals).sorted { $0.dueDate < $1.dueDate }

        let followUpsDue = followUps.sorted { $0.date < $1.date }
        let chasedWaiting = responses
            .filter(\.isChasedWaiting)
            .sorted { ($0.waitingUntil ?? .distantFuture, $0.dueDate) < ($1.waitingUntil ?? .distantFuture, $1.dueDate) }

        return DeadlineAgenda(
            overdue: overdue,
            dueThisWeek: dueThisWeek,
            upNext: upNext,
            followUpsDue: followUpsDue,
            chasedWaiting: chasedWaiting
        )
    }
}
