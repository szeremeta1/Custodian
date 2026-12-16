//
//  ReportFact.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One request as the reports see it: every figure a report can show,
//  captured once from the request and the services that own each number
//  (the deadline agenda for overdue and due this week, the deadline
//  engine for business days and follow-ups, the status catalog, the fee
//  settlement rule). The report engine works only on these values, so
//  it never recomputes a deadline and runs without SwiftData.
//

import Foundation

/// Where a request ended up, in the words people use to compare agencies:
/// did the records come out or not.
nonisolated enum ReportOutcome: String, Codable, CaseIterable, Sendable, Identifiable {
    case draft
    case pending
    case partial
    case released
    case noRecords = "no-records"
    case denied
    case contested
    case withdrawn
    case closed

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .draft: "Not Yet Filed"
        case .pending: "Waiting on Agency"
        case .partial: "Partly Released"
        case .released: "Records Released"
        case .noRecords: "No Records"
        case .denied: "Denied"
        case .contested: "In Appeal or Litigation"
        case .withdrawn: "Withdrawn"
        case .closed: "Closed"
        }
    }

    /// Fixed colors per outcome, so every chart agrees.
    var colorHex: String {
        switch self {
        case .draft: "#8E8E93"
        case .pending: "#5E5CE6"
        case .partial: "#BF5AF2"
        case .released: "#30D158"
        case .noRecords: "#66D4CF"
        case .denied: "#FF453A"
        case .contested: "#FF375F"
        case .withdrawn: "#98989D"
        case .closed: "#AC8E68"
        }
    }

    /// The outcome a status key stands for. Custom statuses fall back on
    /// whether the catalog counts them as open.
    static func outcome(forStatusKey key: String, isOpen: Bool) -> ReportOutcome {
        switch BuiltInStatus(rawValue: key) {
        case .draft, .readyToSubmit: .draft
        case .submitted, .acknowledged, .extensionGranted, .awaitingResponse, .referred: .pending
        case .partialResponse: .partial
        case .completed: .released
        case .noResponsiveRecords: .noRecords
        case .denied: .denied
        case .appealed, .litigation: .contested
        case .withdrawn: .withdrawn
        case .closed: .closed
        case nil: isOpen ? .pending : .closed
        }
    }
}

/// Whether the agency answered by the deadline in force (extensions
/// included), measured against the response date.
nonisolated enum ReportCompliance: Sendable, Hashable {
    /// Answered on or before the due date.
    case onTime
    /// Answered after the due date, this many business days late.
    case late(businessDays: Int)
    /// No answer yet and the deadline has passed (the agenda's figure).
    case overdue(businessDays: Int)
    /// No answer yet and the deadline hasn't passed.
    case notYetDue
    /// No deadline to measure against: a draft, a law with no fixed
    /// clock, a stopped clock, or a request closed without an answer.
    case notMeasured

    var displayName: String {
        switch self {
        case .onTime: "On Time"
        case .late: "Answered Late"
        case .overdue: "Overdue"
        case .notYetDue: "Not Yet Due"
        case .notMeasured: "No Deadline"
        }
    }

    /// Counts toward the on-time rate.
    var isMeasured: Bool {
        switch self {
        case .onTime, .late, .overdue: true
        case .notYetDue, .notMeasured: false
        }
    }

    var isMiss: Bool {
        switch self {
        case .late, .overdue: true
        default: false
        }
    }

    /// Ordering for grouped reports and charts.
    var order: Int {
        switch self {
        case .onTime: 0
        case .late: 1
        case .overdue: 2
        case .notYetDue: 3
        case .notMeasured: 4
        }
    }

    var colorHex: String {
        switch self {
        case .onTime: "#30D158"
        case .late: "#FF9F0A"
        case .overdue: "#FF453A"
        case .notYetDue: "#0A84FF"
        case .notMeasured: "#8E8E93"
        }
    }
}

/// One exemption an agency claimed on the request.
nonisolated struct ReportExemption: Sendable, Hashable {
    var code: String
    var name: String
    var outcome: ExemptionOutcome
}

/// What kind of line a chronology entry is.
nonisolated enum ReportEventCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case milestone
    case correspondence
    case fee
    case appeal

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .milestone: "Milestones"
        case .correspondence: "Correspondence"
        case .fee: "Fees"
        case .appeal: "Appeals"
        }
    }
}

/// One dated entry in a request's history, for chronologies and the fee
/// ledger.
nonisolated struct ReportEvent: Sendable, Hashable, Identifiable {
    var id: String
    var date: Date
    /// When it was recorded, to keep same-day entries in a fixed order.
    var recordedAt: Date
    var category: ReportEventCategory
    var kindName: String
    var detail: String
    /// Fees only: the effect on money that changed hands (refunds are
    /// negative).
    var amount: Decimal?
    /// Fees only: estimates are a quote, not money owed, and count toward
    /// no total.
    var countsTowardTotals: Bool = true
    /// Fees only: what kind of entry it is.
    var feeKind: FeeKind?
}

nonisolated struct ReportFact: Identifiable, Sendable {
    let id: UUID
    var title: String
    var referenceNumber: String
    var confirmationNumber: String

    var workspaceID: String?
    var workspaceName: String
    var agencyKey: String
    var agencyName: String
    var lawID: String
    var lawName: String
    var jurisdictionName: String
    var statusKey: String
    var statusName: String
    var statusColorHex: String
    var isOpen: Bool
    var outcome: ReportOutcome
    var submissionMethod: String
    var municipality: String
    var county: String
    var tags: [String]

    var createdAt: Date
    var submittedAt: Date?
    var acknowledgedAt: Date?
    /// The agency's first substantive answer: records, a partial release,
    /// no records, or a denial.
    var firstResponseAt: Date?
    /// Set only when the request is resolved (a closed status and a
    /// completion date not in the future), the Dashboard's rule.
    var completedAt: Date?
    var dueDate: Date?
    var lastActivityAt: Date?

    /// Calendar days from filing to acknowledgement.
    var daysToAcknowledge: Int?
    /// Calendar days from filing to the first substantive answer.
    var daysToFirstResponse: Int?
    /// Business days, on the request's own holiday calendar.
    var businessDaysToFirstResponse: Int?
    /// Calendar days from filing to resolution (the Dashboard's response
    /// time).
    var daysToComplete: Int?
    /// Calendar days from filing until resolution or today.
    var daysOpen: Int?

    var compliance: ReportCompliance
    /// Business days past due right now (the agenda's figure), or nil.
    var overdueBusinessDays: Int?
    var isDueThisWeek: Bool
    var isFollowUpDue: Bool
    /// Where the request stands beside its legal clock, in words: "Chased, waiting to Dec 22", "No legal deadline", "Overdue, your move"; blank when nothing needs saying.
    var standing: String
    var wasExtended: Bool

    var fees: FeeSettlement
    var feesEstimated: Decimal

    var documentCount: Int
    var documentBytes: Int64
    var recordsReleasedDocuments: Int
    var emailsSent: Int
    var emailsReceived: Int

    var appealCount: Int
    var appealVenues: [String]
    var appealsDecided: Int
    var latestAppealOutcome: AppealOutcome?
    /// Any decided appeal came out with access granted, partly granted, or
    /// settled.
    var appealWon: Bool

    var exemptions: [ReportExemption]
    var events: [ReportEvent]

    var isArchived: Bool

    var isOverdue: Bool { overdueBusinessDays != nil }
    var isSubmitted: Bool { submittedAt != nil }
    var isAppealed: Bool { appealCount > 0 || outcome == .contested }
    var hasFees: Bool { fees.billed > 0 || feesEstimated > 0 }

    /// "Decided" in the Dashboard's sense: the agency made a substantive
    /// call (records, no records, or a denial).
    var isDecided: Bool {
        outcome == .released || outcome == .noRecords || outcome == .denied
    }
}
