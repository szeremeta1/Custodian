//
//  ReportLibrary.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The reports Custodian ships with, chosen from what people tracking
//  many requests actually report: the figures federal agencies publish
//  in their annual FOIA reports (requests processed, dispositions,
//  processing times, exemptions cited, fees, appeals), the per-agency
//  scorecards requester services publish (response time, success rate,
//  overdue), and the dated chronologies a GRC complaint, an
//  administrative appeal or a lawsuit is built on. Ids never change:
//  saved reports and assistants refer to them.
//

import Foundation

nonisolated enum ReportLibrary {
    static func report(id: String) -> ReportDefinition? {
        all.first { $0.id == id }
    }

    static func reports(in category: ReportCategory) -> [ReportDefinition] {
        all.filter { $0.category == category }
    }

    /// Categories in the order the sidebar lists them.
    static let categories: [ReportCategory] = [.overview, .deadlines, .agencies, .outcomes, .fees, .appeals, .activity, .legal]

    // MARK: Builders

    private static func list(
        _ id: String, _ name: String, _ summary: String, _ category: ReportCategory, _ image: String,
        fields: [ReportField], filter: ReportFilter = ReportFilter(), sort: ReportField? = nil, ascending: Bool = false, limit: Int? = nil
    ) -> ReportDefinition {
        ReportDefinition(
            id: ReportDefinition.builtInPrefix + id, name: name, summary: summary, category: category, systemImage: image,
            layout: .requests, fields: fields, filter: filter, sortColumn: sort?.rawValue, sortAscending: ascending, limit: limit
        )
    }

    private static func group(
        _ id: String, _ name: String, _ summary: String, _ category: ReportCategory, _ image: String,
        by dimension: ReportDimension, measures: [ReportMeasure], filter: ReportFilter = ReportFilter(),
        sort: ReportMeasure? = nil, ascending: Bool = false, limit: Int? = nil,
        chart: ReportChartStyle = .bars, chartMeasure: ReportMeasure? = nil
    ) -> ReportDefinition {
        ReportDefinition(
            id: ReportDefinition.builtInPrefix + id, name: name, summary: summary, category: category, systemImage: image,
            layout: .grouped, groupBy: dimension, measures: measures, filter: filter,
            sortColumn: sort?.rawValue, sortAscending: ascending, limit: limit, chart: chart, chartMeasure: chartMeasure
        )
    }

    private static func events(
        _ id: String, _ name: String, _ summary: String, _ category: ReportCategory, _ image: String,
        categories: [ReportEventCategory], fields: [ReportEventField], filter: ReportFilter = ReportFilter()
    ) -> ReportDefinition {
        ReportDefinition(
            id: ReportDefinition.builtInPrefix + id, name: name, summary: summary, category: category, systemImage: image,
            layout: .events, eventCategories: categories, eventFields: fields, filter: filter
        )
    }

    private static func filter(_ change: (inout ReportFilter) -> Void) -> ReportFilter {
        var filter = ReportFilter()
        change(&filter)
        return filter
    }

    // MARK: The library

    static let all: [ReportDefinition] = overview + deadlines + agencies + outcomes + fees + appeals + activity + legal

    static let overview: [ReportDefinition] = [
        list("request-summary", "Request Summary", "Every request with its agency, status and key dates.", .overview, "doc.text.below.ecg",
             fields: [.reference, .title, .agency, .status, .submitted, .due]),
        list("register", "Request Register", "The full log: every request with its law, dates, timings, fees, documents and appeals.", .overview, "tablecells",
             fields: [.reference, .title, .agency, .workspace, .law, .status, .submitted, .acknowledged, .firstResponse, .completed,
                      .due, .deadline, .daysToFirstResponse, .feesPaid, .documents, .appeals]),
        list("open-requests", "Open Requests", "Everything still waiting on an agency, soonest deadline first.", .overview, "tray",
             fields: [.reference, .title, .agency, .law, .status, .submitted, .due, .deadline, .daysOpen],
             filter: filter { $0.state = .open }, sort: .due, ascending: true),
        group("by-workspace", "Workspace Summary", "Volume, open and overdue requests, deadlines kept and fees for each workspace.", .overview, "folder",
              by: .workspace, measures: [.requests, .open, .overdue, .onTimeRate, .medianDaysToFirstResponse, .releaseRate, .feesPaid],
              sort: .requests),
        group("by-law", "By Law", "How each statute is working for you: volume, deadlines kept, speed and results.", .overview, "building.columns",
              by: .law, measures: [.requests, .open, .onTimeRate, .medianBusinessDaysToFirstResponse, .releaseRate, .denialRate, .appealRate],
              sort: .requests),
        group("by-jurisdiction", "By Jurisdiction", "Requests per state, federal and other jurisdictions.", .overview, "map",
              by: .jurisdiction, measures: [.requests, .open, .overdue, .onTimeRate, .medianDaysToFirstResponse], sort: .requests),
    ]

    static let deadlines: [ReportDefinition] = [
        list("overdue", "Overdue Requests", "Requests past their response deadline, the most overdue first. Standing tells the ones still waiting on you from the ones you have chased and are waiting on.", .deadlines, "exclamationmark.circle",
             fields: [.reference, .title, .agency, .law, .submitted, .due, .overdueDays, .standing, .followUpDue, .lastActivity],
             filter: filter { $0.onlyOverdue = true }, sort: .overdueDays),
        group("overdue-aging", "Overdue Aging", "How long overdue requests have been waiting, in business days.", .deadlines, "hourglass.bottomhalf.filled",
              by: .overdueAge, measures: [.requests, .averageDaysOverdue, .mostDaysOverdue], filter: filter { $0.onlyOverdue = true },
              chart: .columns),
        list("deadline-calendar", "Deadline Calendar", "Open requests by due date, with what's left on each clock.", .deadlines, "calendar",
             fields: [.due, .reference, .title, .agency, .law, .deadline, .extended],
             filter: filter { $0.state = .open }, sort: .due, ascending: true),
        list("missed-deadlines", "Missed Deadlines", "Every answer that came late and every request still unanswered past its deadline.", .deadlines, "clock.badge.exclamationmark",
             fields: [.reference, .title, .agency, .law, .submitted, .due, .firstResponse, .deadline],
             filter: filter { $0.onlyMissedDeadlines = true }, sort: .due, ascending: true),
        group("compliance-by-agency", "Deadline Compliance by Agency", "Which agencies answer on time, which miss, and how often they take extensions.", .deadlines, "checkmark.circle.trianglebadge.exclamationmark",
              by: .agency, measures: [.requests, .onTimeRate, .missedDeadlines, .extensions, .medianBusinessDaysToFirstResponse],
              sort: .requests, chartMeasure: .onTimeRate),
        group("compliance-by-law", "Deadline Compliance by Law", "On-time answers under each statute's own clock.", .deadlines, "scale.3d",
              by: .law, measures: [.requests, .onTimeRate, .missedDeadlines, .extensions, .medianBusinessDaysToFirstResponse],
              sort: .requests, chartMeasure: .onTimeRate),
        group("deadline-outcomes", "Deadlines Kept", "Answers on time, answered late, overdue and not yet due.", .deadlines, "gauge.with.needle",
              by: .deadline, measures: [.requests], chart: .donut),
        list("follow-ups", "Follow-Ups Due", "Requests it's time to chase, with when you last heard back.", .deadlines, "arrowshape.turn.up.right",
             fields: [.reference, .title, .agency, .submitted, .due, .deadline, .lastActivity, .emailsSent],
             filter: filter { $0.onlyFollowUpDue = true }, sort: .due, ascending: true),
        list("deemed-denials", "OPRA Deemed Denials", "OPRA requests not answered within the deadline in force, which N.J.S.A. 47:1A-5(i) treats as denied: the start of a GRC complaint.", .deadlines, "xmark.seal",
             fields: [.reference, .title, .agency, .submitted, .due, .firstResponse, .deadline, .appeals],
             filter: filter { $0.lawIDs = [NewJerseyOPRA.lawID]; $0.onlyMissedDeadlines = true }, sort: .due, ascending: true),
    ]

    static let agencies: [ReportDefinition] = [
        group("agency-scorecard", "Agency Scorecard", "Each agency at a glance: volume, results, speed, deadlines kept and cost.", .agencies, "rosette",
              by: .agency, measures: [.requests, .released, .denied, .releaseRate, .onTimeRate, .medianDaysToFirstResponse, .feesPaid],
              sort: .requests, chartMeasure: .requests),
        group("agency-response-times", "Agency Response Times", "How long each agency takes to acknowledge, answer and finish.", .agencies, "stopwatch",
              by: .agency, measures: [.medianDaysToAcknowledge, .medianDaysToFirstResponse, .averageDaysToFirstResponse, .medianBusinessDaysToFirstResponse, .longestDaysToComplete],
              sort: .medianDaysToFirstResponse, chartMeasure: .medianDaysToFirstResponse),
        group("slowest-agencies", "Slowest Agencies", "The ten agencies with the longest median wait for a first answer.", .agencies, "tortoise",
              by: .agency, measures: [.medianDaysToFirstResponse, .requests, .overdue], sort: .medianDaysToFirstResponse, limit: 10),
        group("most-requested", "Most-Requested Agencies", "The ten agencies you file with most.", .agencies, "building.2",
              by: .agency, measures: [.requests, .open, .overdue, .releaseRate], sort: .requests, limit: 10),
        group("agency-correspondence", "Agency Correspondence", "Emails sent and received, documents filed and follow-ups due per agency.", .agencies, "envelope.badge",
              by: .agency, measures: [.requests, .emailsSent, .emailsReceived, .documents, .followUpsDue], sort: .emailsSent, chartMeasure: .emailsSent),
        group("by-county", "By County", "Requests and results by county.", .agencies, "map.fill",
              by: .county, measures: [.requests, .open, .onTimeRate, .medianDaysToFirstResponse, .releaseRate], sort: .requests),
        group("by-municipality", "By Municipality", "Requests and results by municipality.", .agencies, "house",
              by: .municipality, measures: [.requests, .open, .onTimeRate, .medianDaysToFirstResponse, .releaseRate], sort: .requests),
    ]

    static let outcomes: [ReportDefinition] = [
        group("outcomes", "Outcomes", "Where your requests ended up: released, partly released, no records, denied, still waiting.", .outcomes, "chart.pie",
              by: .outcome, measures: [.requests, .medianDaysToComplete], chart: .donut, chartMeasure: .requests),
        group("status-breakdown", "Status Breakdown", "Requests in each status, in your status order.", .outcomes, "circle.grid.cross",
              by: .status, measures: [.requests, .overdue], chart: .donut, chartMeasure: .requests),
        group("release-rates", "Release Rates by Agency", "Records released, no records and denials per agency.", .outcomes, "tray.full",
              by: .agency, measures: [.requests, .released, .partial, .noRecords, .denied, .releaseRate, .denialRate], sort: .requests,
              chartMeasure: .releaseRate),
        list("denials", "Denials", "Every denied request, with the exemptions cited and whether you appealed.", .outcomes, "xmark.octagon",
             fields: [.reference, .title, .agency, .law, .submitted, .firstResponse, .exemptions, .appeals, .appealOutcome],
             filter: filter { $0.outcomes = [.denied, .contested] }, sort: .firstResponse),
        list("records-received", "Records Received", "Requests that produced records, with what came back and how long it took.", .outcomes, "doc.on.doc",
             fields: [.reference, .title, .agency, .completed, .daysToComplete, .recordsReleased, .documents, .feesPaid],
             filter: filter { $0.outcomes = [.released, .partial] }, sort: .completed),
        group("response-time-distribution", "Response Time Distribution", "How many requests were answered within a week, a month, or longer.", .outcomes, "chart.bar.xaxis",
              by: .responseTime, measures: [.requests], filter: filter { $0.state = .filed }, chart: .columns),
    ]

    static let fees: [ReportDefinition] = [
        events("fee-ledger", "Fee Ledger", "Every estimate, charge, payment, waiver and refund, with totals that add up.", .fees, "dollarsign.circle",
               categories: [.fee], fields: [.date, .request, .agency, .event, .amount, .detail]),
        group("fees-by-agency", "Fees by Agency", "What each agency billed, what you paid, what's outstanding and what was waived.", .fees, "banknote",
              by: .agency, measures: [.feesBilled, .feesPaid, .feesOutstanding, .feesWaived, .paidPerRelease],
              filter: filter { $0.onlyWithFees = true }, sort: .feesPaid, chartMeasure: .feesPaid),
        list("outstanding-fees", "Outstanding Fees", "Requests with money still owed, largest first.", .fees, "creditcard",
             fields: [.reference, .title, .agency, .status, .feesBilled, .feesPaid, .feesWaived, .feesOutstanding],
             filter: filter { $0.onlyWithFees = true }, sort: .feesOutstanding),
        group("fees-by-month", "Fees by Month Filed", "Fees for the requests filed each month.", .fees, "calendar.badge.plus",
              by: .monthFiled, measures: [.feesBilled, .feesPaid, .feesWaived], filter: filter { $0.onlyWithFees = true },
              chart: .columns, chartMeasure: .feesPaid),
    ]

    static let appeals: [ReportDefinition] = [
        list("appeals", "Appeals", "Every appealed request with its venue, outcome and the exemptions in dispute.", .appeals, "arrow.uturn.up",
             fields: [.reference, .title, .agency, .law, .status, .appeals, .appealOutcome, .exemptions],
             filter: filter { $0.onlyAppealed = true }),
        group("appeal-outcomes", "Appeal Outcomes", "How your appeals came out.", .appeals, "checkmark.seal",
              by: .appealOutcome, measures: [.requests], chart: .donut),
        group("appeals-by-venue", "Appeals by Venue", "Appeals filed, decided and won before each body (GRC, agency appeals, courts).", .appeals, "building.columns.fill",
              by: .appealVenue, measures: [.appealed, .appealsDecided, .appealWins, .appealWinRate], sort: .appealed, chartMeasure: .appealed),
        group("exemption-frequency", "Exemptions Cited", "Which exemptions agencies cite against you, how often, and how challenges fared.", .appeals, "hand.raised",
              by: .exemption, measures: [.exemptionsClaimed, .requests, .exemptionWinRate], sort: .exemptionsClaimed, chartMeasure: .exemptionsClaimed),
        group("exemptions-by-agency", "Exemptions by Agency", "Which agencies claim the most exemptions.", .appeals, "hand.raised.square",
              by: .agency, measures: [.exemptionsClaimed, .denied, .appealed, .exemptionWinRate], sort: .exemptionsClaimed, limit: 15,
              chartMeasure: .exemptionsClaimed),
    ]

    static let activity: [ReportDefinition] = [
        group("monthly-activity", "Monthly Activity", "Requests filed each month over the last year, by the date each was filed.", .activity, "calendar",
              by: .monthFiled, measures: [.requests, .open, .released, .denied], filter: filter { $0.dateRange = .last12Months },
              chart: .columns, chartMeasure: .requests),
        group("quarterly-activity", "Quarterly Activity", "Requests filed each quarter, with results and speed.", .activity, "calendar.badge.clock",
              by: .quarterFiled, measures: [.requests, .released, .denied, .onTimeRate, .medianDaysToFirstResponse], chart: .columns, chartMeasure: .requests),
        group("year-in-review", "Year in Review", "Each year's requests, results, deadlines kept, fees and appeals.", .activity, "calendar.circle",
              by: .yearFiled, measures: [.requests, .released, .denied, .onTimeRate, .medianDaysToFirstResponse, .feesPaid, .appealed],
              chart: .columns, chartMeasure: .requests),
        group("resolved-by-month", "Resolved by Month", "Requests resolved each month and how long they took.", .activity, "checkmark.circle",
              by: .monthResolved, measures: [.requests, .released, .medianDaysToComplete], filter: filter { $0.state = .resolved },
              chart: .columns, chartMeasure: .requests),
        group("by-method", "By Submission Method", "Email, portal, mail and the rest: which channel gets faster, better answers.", .activity, "paperplane",
              by: .submissionMethod, measures: [.requests, .medianDaysToFirstResponse, .onTimeRate, .releaseRate], filter: filter { $0.state = .filed },
              sort: .requests, chart: .donut, chartMeasure: .requests),
        group("by-tag", "By Tag", "Requests and results for each tag.", .activity, "tag",
              by: .tag, measures: [.requests, .open, .overdue, .releaseRate], sort: .requests),
        list("drafts", "Drafts", "Requests written but not yet filed.", .activity, "pencil",
             fields: [.title, .agency, .workspace, .law, .created], filter: filter { $0.state = .drafts }, sort: .created),
    ]

    static let legal: [ReportDefinition] = [
        events("chronology", "Chronology", "Every dated event across the requests in scope, oldest first: filing, acknowledgements, extensions, answers, emails, fees and appeals.", .legal, "calendar.day.timeline.left",
               categories: ReportEventCategory.allCases, fields: [.date, .reference, .request, .agency, .category, .event, .detail]),
        events("correspondence-log", "Correspondence Log", "Every email to and from agencies, in date order.", .legal, "envelope",
               categories: [.correspondence], fields: [.date, .request, .agency, .event, .detail]),
        events("denial-chronology", "Denial and Appeal Chronology", "The dated record of each denied, appealed or litigated request, ready for a GRC complaint, administrative appeal or complaint.", .legal, "scroll",
               categories: ReportEventCategory.allCases, fields: [.date, .reference, .request, .agency, .event, .detail],
               filter: filter { $0.outcomes = [.denied, .contested] }),
        list("evidence-summary", "Evidence Summary", "The key dates and facts of each overdue, denied or appealed request on one page.", .legal, "list.clipboard",
             fields: [.reference, .title, .agency, .law, .confirmationNumber, .submitted, .acknowledged, .due, .firstResponse, .deadline, .exemptions, .appealOutcome],
             filter: filter { $0.outcomes = [.denied, .contested, .pending, .partial] }, sort: .submitted, ascending: true),
    ]
}
