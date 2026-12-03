//
//  AgencyScorecard.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  How one agency has treated the user's requests so far: how long it
//  takes to answer, how often it meets the deadline, how often it denies,
//  which exemptions it reaches for and what it usually charges. Every
//  figure is the report engine's own measure over that agency's report
//  facts, so the agency page, Statistics and the By Agency reports print
//  the same numbers. Each figure carries how many requests it rests on,
//  because a rate from two requests is not a rate from forty.
//

import Foundation

nonisolated struct AgencyScorecard: Sendable, Equatable {
    /// Requests counted: the agency's, less archived ones (as in every
    /// report).
    var requestCount: Int
    var filedCount: Int
    /// Filed and still open.
    var openCount: Int
    /// Overdue today (the deadline agenda's figure).
    var overdueCount: Int

    /// Requests the agency has given a substantive answer to.
    var answeredCount: Int
    /// Calendar days from filing to the first substantive answer.
    var medianDaysToFirstResponse: Double?

    /// Requests whose deadline could be judged: answered, or overdue.
    var measuredDeadlines: Int
    var onTimeRate: Double?

    /// Requests the agency decided: records, no records, or a denial.
    var decidedCount: Int
    var denialRate: Double?
    var releaseRate: Double?

    /// The exemptions the agency cited, the most cited first.
    var exemptions: [ReportStatistics.ExemptionRow]

    /// Requests the agency charged for (estimates are quotes, not
    /// charges).
    var feeCount: Int
    /// The median charged across those requests.
    var typicalFee: Decimal?
    var feesPaid: Decimal

    init(facts: [ReportFact]) {
        func count(_ measure: ReportMeasure) -> Int {
            ReportEngine.measure(measure, over: facts).number.map { Int($0) } ?? 0
        }
        func number(_ measure: ReportMeasure) -> Double? {
            ReportEngine.measure(measure, over: facts).number
        }

        requestCount = facts.count
        filedCount = count(.submitted)
        openCount = facts.count(where: { $0.isOpen && $0.outcome != .draft })
        overdueCount = count(.overdue)

        answeredCount = facts.count(where: { $0.daysToFirstResponse != nil })
        medianDaysToFirstResponse = number(.medianDaysToFirstResponse)

        measuredDeadlines = facts.count(where: \.compliance.isMeasured)
        onTimeRate = number(.onTimeRate)

        decidedCount = facts.count(where: \.isDecided)
        denialRate = number(.denialRate)
        releaseRate = number(.releaseRate)

        exemptions = ReportStatistics.exemptionRows(for: facts)

        let charged = facts.map(\.fees.billed).filter { $0 > 0 }
        feeCount = charged.count
        typicalFee = ReportEngine.median(charged)
        feesPaid = facts.reduce(Decimal.zero) { $0 + $1.fees.paid }
    }

    /// Something was filed with this agency, so there is a record to show.
    var hasHistory: Bool { filedCount > 0 }

    /// One line for the moment of choosing an agency: "Usually answers in
    /// 31 days, on time 60% of the time (12 requests answered)." Nil until
    /// the agency has answered something.
    var summary: String? {
        guard let median = medianDaysToFirstResponse, answeredCount > 0 else { return nil }
        var line = "Usually answers in \(Self.daysText(median))"
        if let onTimeRate {
            line += ", on time \(Self.percentText(onTimeRate)) of the time"
        }
        return line + " (\(answeredCount) request\(answeredCount == 1 ? "" : "s") answered)."
    }

    // MARK: Wording

    /// "1 day", "24 days", "3.5 days".
    static func daysText(_ days: Double) -> String {
        "\(ReportValue.days(days).displayText) day\(days == 1 ? "" : "s")"
    }

    static func percentText(_ fraction: Double) -> String {
        ReportValue.percent(fraction).displayText
    }
}
