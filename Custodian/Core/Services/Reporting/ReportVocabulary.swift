//
//  ReportVocabulary.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What a report can be made of: the columns of a request list, the
//  columns of a chronology, the ways to group requests, and the figures
//  to show for each group. Raw values are stored in saved reports and
//  used by assistants: never change one, add new cases instead.
//

import Foundation

// MARK: - Request columns

nonisolated enum ReportField: String, Codable, CaseIterable, Sendable, Identifiable {
    case reference
    case title
    case agency
    case workspace
    case law
    case jurisdiction
    case status
    case outcome
    case submissionMethod = "submission-method"
    case confirmationNumber = "confirmation-number"
    case municipality
    case county
    case tags
    case created
    case submitted
    case acknowledged
    case firstResponse = "first-response"
    case completed
    case due
    case lastActivity = "last-activity"
    case daysToAcknowledge = "days-to-acknowledge"
    case daysToFirstResponse = "days-to-first-response"
    case businessDaysToFirstResponse = "business-days-to-first-response"
    case daysToComplete = "days-to-complete"
    case daysOpen = "days-open"
    case deadline
    case overdueDays = "overdue-days"
    case extended
    case followUpDue = "follow-up-due"
    case standing
    case feesBilled = "fees-billed"
    case feesPaid = "fees-paid"
    case feesOutstanding = "fees-outstanding"
    case feesWaived = "fees-waived"
    case documents
    case recordsReleased = "records-released"
    case emailsSent = "emails-sent"
    case emailsReceived = "emails-received"
    case appeals
    case appealOutcome = "appeal-outcome"
    case exemptions

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .reference: "Reference No."
        case .title: "Title"
        case .agency: "Agency"
        case .workspace: "Workspace"
        case .law: "Law"
        case .jurisdiction: "Jurisdiction"
        case .status: "Status"
        case .outcome: "Outcome"
        case .submissionMethod: "Sent By"
        case .confirmationNumber: "Confirmation No."
        case .municipality: "Municipality"
        case .county: "County"
        case .tags: "Tags"
        case .created: "Created"
        case .submitted: "Filed"
        case .acknowledged: "Acknowledged"
        case .firstResponse: "First Response"
        case .completed: "Resolved"
        case .due: "Due"
        case .lastActivity: "Last Activity"
        case .daysToAcknowledge: "Days to Acknowledge"
        case .daysToFirstResponse: "Days to First Response"
        case .businessDaysToFirstResponse: "Business Days to First Response"
        case .daysToComplete: "Days to Resolve"
        case .daysOpen: "Days Open"
        case .deadline: "Deadline Kept"
        case .overdueDays: "Business Days Overdue"
        case .extended: "Extended"
        case .followUpDue: "Follow-Up Due"
        case .standing: "Standing"
        case .feesBilled: "Billed"
        case .feesPaid: "Paid"
        case .feesOutstanding: "Outstanding"
        case .feesWaived: "Waived"
        case .documents: "Documents"
        case .recordsReleased: "Records Released"
        case .emailsSent: "Emails Sent"
        case .emailsReceived: "Emails Received"
        case .appeals: "Appeals"
        case .appealOutcome: "Appeal Outcome"
        case .exemptions: "Exemptions Claimed"
        }
    }

    var kind: ReportValueKind {
        switch self {
        case .created, .submitted, .acknowledged, .firstResponse, .completed, .due, .lastActivity: .date
        case .daysToAcknowledge, .daysToFirstResponse, .businessDaysToFirstResponse, .daysToComplete, .daysOpen: .days
        case .overdueDays, .documents, .recordsReleased, .emailsSent, .emailsReceived, .appeals: .count
        case .feesBilled, .feesPaid, .feesOutstanding, .feesWaived: .money
        case .extended, .followUpDue: .flag
        default: .text
        }
    }

    func value(for fact: ReportFact) -> ReportValue {
        switch self {
        case .reference: .text(fact.referenceNumber)
        case .title: .text(fact.title)
        case .agency: .text(fact.agencyName)
        case .workspace: .text(fact.workspaceName)
        case .law: .text(fact.lawName)
        case .jurisdiction: .text(fact.jurisdictionName)
        case .status: .text(fact.statusName)
        case .outcome: .text(fact.outcome.displayName)
        case .submissionMethod: .text(fact.isSubmitted ? fact.submissionMethod : "")
        case .confirmationNumber: .text(fact.confirmationNumber)
        case .municipality: .text(fact.municipality)
        case .county: .text(fact.county)
        case .tags: .text(fact.tags.joined(separator: ", "))
        case .created: .date(fact.createdAt)
        case .submitted: .date(fact.submittedAt)
        case .acknowledged: .date(fact.acknowledgedAt)
        case .firstResponse: .date(fact.firstResponseAt)
        case .completed: .date(fact.completedAt)
        case .due: .date(fact.dueDate)
        case .lastActivity: .date(fact.lastActivityAt)
        case .daysToAcknowledge: .days(fact.daysToAcknowledge.map(Double.init))
        case .daysToFirstResponse: .days(fact.daysToFirstResponse.map(Double.init))
        case .businessDaysToFirstResponse: .days(fact.businessDaysToFirstResponse.map(Double.init))
        case .daysToComplete: .days(fact.daysToComplete.map(Double.init))
        case .daysOpen: .days(fact.daysOpen.map(Double.init))
        case .deadline: .text(Self.deadlineText(fact.compliance))
        case .overdueDays: fact.overdueBusinessDays.map(ReportValue.count) ?? .days(nil)
        case .extended: .flag(fact.wasExtended)
        case .followUpDue: .flag(fact.isFollowUpDue)
        case .standing: .text(fact.standing)
        case .feesBilled: .money(fact.fees.billed)
        case .feesPaid: .money(fact.fees.paid)
        case .feesOutstanding: .money(fact.fees.outstanding)
        case .feesWaived: .money(fact.fees.waived)
        case .documents: .count(fact.documentCount)
        case .recordsReleased: .count(fact.recordsReleasedDocuments)
        case .emailsSent: .count(fact.emailsSent)
        case .emailsReceived: .count(fact.emailsReceived)
        case .appeals: .count(fact.appealCount)
        case .appealOutcome: .text(fact.latestAppealOutcome?.displayName ?? (fact.appealCount > 0 ? "Undecided" : ""))
        case .exemptions: .text(fact.exemptions.map(\.name).joined(separator: ", "))
        }
    }

    /// "On time", "3 business days late", "Overdue 12 business days".
    static func deadlineText(_ compliance: ReportCompliance) -> String {
        switch compliance {
        case .onTime: "On time"
        case .late(let days): days == 1 ? "1 business day late" : "\(days) business days late"
        case .overdue(let days): days == 1 ? "Overdue 1 business day" : "Overdue \(days) business days"
        case .notYetDue: "Not yet due"
        case .notMeasured: "—"
        }
    }

    /// Whether the totals row adds this column up.
    var isSummable: Bool {
        kind == .money || kind == .count
    }
}

// MARK: - Chronology columns

nonisolated enum ReportEventField: String, Codable, CaseIterable, Sendable, Identifiable {
    case date
    case request
    case reference
    case agency
    case workspace
    case category
    case event
    case detail
    case amount

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .date: "Date"
        case .request: "Request"
        case .reference: "Reference No."
        case .agency: "Agency"
        case .workspace: "Workspace"
        case .category: "Type"
        case .event: "Event"
        case .detail: "Detail"
        case .amount: "Amount"
        }
    }

    var kind: ReportValueKind {
        switch self {
        case .date: .date
        case .amount: .money
        default: .text
        }
    }

    func value(for event: ReportEvent, of fact: ReportFact) -> ReportValue {
        switch self {
        case .date: .date(event.date)
        case .request: .text(fact.title)
        case .reference: .text(fact.referenceNumber)
        case .agency: .text(fact.agencyName)
        case .workspace: .text(fact.workspaceName)
        case .category: .text(event.category.displayName)
        case .event: .text(event.kindName)
        case .detail: .text(event.detail)
        case .amount: event.amount.map(ReportValue.money) ?? .text("")
        }
    }
}

// MARK: - Grouping

nonisolated enum ReportDimension: String, Codable, CaseIterable, Sendable, Identifiable {
    case agency
    case workspace
    case law
    case jurisdiction
    case status
    case outcome
    case deadline
    case overdueAge = "overdue-age"
    case responseTime = "response-time"
    case monthFiled = "month-filed"
    case quarterFiled = "quarter-filed"
    case yearFiled = "year-filed"
    case monthResolved = "month-resolved"
    case submissionMethod = "submission-method"
    case county
    case municipality
    case tag
    case appealVenue = "appeal-venue"
    case appealOutcome = "appeal-outcome"
    case exemption

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .agency: "Agency"
        case .workspace: "Workspace"
        case .law: "Law"
        case .jurisdiction: "Jurisdiction"
        case .status: "Status"
        case .outcome: "Outcome"
        case .deadline: "Deadline Kept"
        case .overdueAge: "How Overdue"
        case .responseTime: "Time to First Response"
        case .monthFiled: "Month Filed"
        case .quarterFiled: "Quarter Filed"
        case .yearFiled: "Year Filed"
        case .monthResolved: "Month Resolved"
        case .submissionMethod: "Sent By"
        case .county: "County"
        case .municipality: "Municipality"
        case .tag: "Tag"
        case .appealVenue: "Appeal Venue"
        case .appealOutcome: "Appeal Outcome"
        case .exemption: "Exemption"
        }
    }

    /// Groups whose order is meaningful (time, buckets) keep it instead
    /// of sorting by the figures.
    var hasNaturalOrder: Bool {
        switch self {
        case .deadline, .overdueAge, .responseTime, .monthFiled, .quarterFiled, .yearFiled, .monthResolved, .outcome, .status:
            true
        default:
            false
        }
    }

    /// Time series chart best as columns or a line.
    var isTimeSeries: Bool {
        switch self {
        case .monthFiled, .quarterFiled, .yearFiled, .monthResolved: true
        default: false
        }
    }

    /// A request can fall in several groups (two tags, two exemptions),
    /// so the groups can add up to more than the total.
    var isMultiValued: Bool {
        switch self {
        case .tag, .appealVenue, .appealOutcome, .exemption: true
        default: false
        }
    }
}

// MARK: - Figures

nonisolated enum ReportMeasure: String, Codable, CaseIterable, Sendable, Identifiable {
    case requests
    case submitted
    case open
    case resolved
    case overdue
    case dueThisWeek = "due-this-week"
    case followUpsDue = "follow-ups-due"
    case released
    case partial
    case noRecords = "no-records"
    case denied
    case withdrawn
    case releaseRate = "release-rate"
    case denialRate = "denial-rate"
    case onTimeRate = "on-time-rate"
    case missedDeadlines = "missed-deadlines"
    case extensions
    case medianDaysToAcknowledge = "median-days-to-acknowledge"
    case medianDaysToFirstResponse = "median-days-to-first-response"
    case averageDaysToFirstResponse = "average-days-to-first-response"
    case medianBusinessDaysToFirstResponse = "median-business-days-to-first-response"
    case medianDaysToComplete = "median-days-to-complete"
    case averageDaysToComplete = "average-days-to-complete"
    case longestDaysToComplete = "longest-days-to-complete"
    case averageDaysOverdue = "average-days-overdue"
    case mostDaysOverdue = "most-days-overdue"
    case feesBilled = "fees-billed"
    case feesPaid = "fees-paid"
    case feesOutstanding = "fees-outstanding"
    case feesWaived = "fees-waived"
    case feesEstimated = "fees-estimated"
    case paidPerRelease = "paid-per-release"
    case documents
    case recordsReleased = "records-released"
    case emailsSent = "emails-sent"
    case emailsReceived = "emails-received"
    case appealed
    case appealRate = "appeal-rate"
    case appealsDecided = "appeals-decided"
    case appealWins = "appeal-wins"
    case appealWinRate = "appeal-win-rate"
    case exemptionsClaimed = "exemptions-claimed"
    case exemptionWinRate = "exemption-win-rate"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .requests: "Requests"
        case .submitted: "Filed"
        case .open: "Open"
        case .resolved: "Resolved"
        case .overdue: "Overdue"
        case .dueThisWeek: "Due This Week"
        case .followUpsDue: "Follow-Ups Due"
        case .released: "Records Released"
        case .partial: "Partly Released"
        case .noRecords: "No Records"
        case .denied: "Denied"
        case .withdrawn: "Withdrawn"
        case .releaseRate: "Release Rate"
        case .denialRate: "Denial Rate"
        case .onTimeRate: "On-Time Rate"
        case .missedDeadlines: "Missed Deadlines"
        case .extensions: "Extensions"
        case .medianDaysToAcknowledge: "Median Days to Acknowledge"
        case .medianDaysToFirstResponse: "Median Days to First Response"
        case .averageDaysToFirstResponse: "Average Days to First Response"
        case .medianBusinessDaysToFirstResponse: "Median Business Days to First Response"
        case .medianDaysToComplete: "Median Days to Resolve"
        case .averageDaysToComplete: "Average Days to Resolve"
        case .longestDaysToComplete: "Longest Days to Resolve"
        case .averageDaysOverdue: "Average Business Days Overdue"
        case .mostDaysOverdue: "Most Business Days Overdue"
        case .feesBilled: "Billed"
        case .feesPaid: "Paid"
        case .feesOutstanding: "Outstanding"
        case .feesWaived: "Waived"
        case .feesEstimated: "Estimated"
        case .paidPerRelease: "Paid per Release"
        case .documents: "Documents"
        case .recordsReleased: "Records Released (Documents)"
        case .emailsSent: "Emails Sent"
        case .emailsReceived: "Emails Received"
        case .appealed: "Appealed"
        case .appealRate: "Appeal Rate"
        case .appealsDecided: "Appeals Decided"
        case .appealWins: "Appeals Won"
        case .appealWinRate: "Appeal Win Rate"
        case .exemptionsClaimed: "Exemptions Claimed"
        case .exemptionWinRate: "Exemption Win Rate"
        }
    }

    /// One line on what the figure means, shown as help and footnotes.
    var explanation: String {
        switch self {
        case .releaseRate: "Requests where records were released, out of those the agency decided (released, no records, or denied)."
        case .denialRate: "Denials out of requests the agency decided (released, no records, or denied): the Dashboard's figure."
        case .onTimeRate: "Answered by the due date in force, extensions included, out of answers and overdue requests."
        case .missedDeadlines: "Answered after the due date, or still unanswered past it."
        case .medianDaysToFirstResponse, .averageDaysToFirstResponse: "Calendar days from filing to the agency's first substantive answer."
        case .medianBusinessDaysToFirstResponse: "Business days from filing to the first substantive answer, on the request's own holiday calendar."
        case .medianDaysToComplete, .averageDaysToComplete, .longestDaysToComplete: "Calendar days from filing to resolution: the Dashboard's response time."
        case .averageDaysOverdue, .mostDaysOverdue: "Business days past due, as the overdue badges count them."
        case .paidPerRelease: "Fees paid divided by requests where records were released in full or in part."
        case .appealRate: "Requests appealed out of requests filed."
        case .appealWinRate: "Requests with a decided appeal that granted access, partly granted it, or settled."
        case .exemptionWinRate: "Challenged exemptions released or withdrawn, out of those resolved."
        default: ""
        }
    }

    var kind: ReportValueKind {
        switch self {
        case .releaseRate, .denialRate, .onTimeRate, .appealRate, .appealWinRate, .exemptionWinRate: .percent
        case .medianDaysToAcknowledge, .medianDaysToFirstResponse, .averageDaysToFirstResponse, .medianBusinessDaysToFirstResponse,
             .medianDaysToComplete, .averageDaysToComplete, .longestDaysToComplete, .averageDaysOverdue, .mostDaysOverdue: .days
        case .feesBilled, .feesPaid, .feesOutstanding, .feesWaived, .feesEstimated, .paidPerRelease: .money
        default: .count
        }
    }
}
