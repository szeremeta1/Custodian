//
//  AgencyScorecardTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The agency scorecard: every figure is the report engine's own for that
//  agency's requests (so the agency page, Statistics and the By Agency
//  reports can't disagree), archived requests are left out as they are in
//  every report, the typical fee is a median of what was actually
//  charged, and the one-line summary only speaks when there is an answer
//  to go on. All records are invented.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Agency scorecard")
@MainActor
struct AgencyScorecardTests {
    // MARK: One source of truth

    @Test("Scorecard figures are the report engine's for the agency's requests")
    func figuresMatchEngine() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting
        for agency in [fixture.borough, fixture.sheriff] {
            let card = reporting.scorecard(for: agency, asOf: fixture.now)
            let facts = ReportEngine.filter(fixture.facts, with: ReportFilter(), asOf: fixture.now, calendar: reporting.calendar)
                .filter { $0.agencyKey == agency.assistantID }

            #expect(card.requestCount == facts.count)
            #expect(ReportValue.count(card.filedCount) == ReportEngine.measure(.submitted, over: facts))
            #expect(ReportValue.count(card.overdueCount) == ReportEngine.measure(.overdue, over: facts))
            #expect(card.medianDaysToFirstResponse == ReportEngine.measure(.medianDaysToFirstResponse, over: facts).number)
            #expect(card.onTimeRate == ReportEngine.measure(.onTimeRate, over: facts).number)
            #expect(card.denialRate == ReportEngine.measure(.denialRate, over: facts).number)
            #expect(card.releaseRate == ReportEngine.measure(.releaseRate, over: facts).number)
        }
    }

    @Test("Scorecard agrees with the Statistics agency table")
    func figuresMatchStatistics() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting
        let statistics = reporting.statistics(for: fixture.requests, filter: ReportFilter(), asOf: fixture.now)
        for agency in [fixture.borough, fixture.sheriff] {
            let card = reporting.scorecard(for: agency, asOf: fixture.now)
            let row = try #require(statistics.agencies.first { $0.id == agency.assistantID })
            #expect(card.requestCount == row.requests)
            #expect(card.openCount == row.open)
            #expect(card.overdueCount == row.overdue)
            #expect(card.medianDaysToFirstResponse == row.medianDaysToFirstResponse)
            #expect(card.onTimeRate == row.onTimeRate)
            #expect(card.releaseRate == row.releaseRate)
            #expect(card.feesPaid == row.paid)
        }
    }

    // MARK: Known histories

    @Test("Known histories give the expected figures and sample sizes")
    func knownFigures() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting

        // Borough: answered in 4 days (on time) and in 44 days (late).
        let borough = reporting.scorecard(for: fixture.borough, asOf: fixture.now)
        #expect(borough.requestCount == 2)
        #expect(borough.answeredCount == 2)
        #expect(borough.medianDaysToFirstResponse == 24)
        #expect(borough.measuredDeadlines == 2)
        #expect(borough.onTimeRate == 0.5)
        #expect(borough.decidedCount == 2)
        #expect(borough.denialRate == 0)
        #expect(borough.overdueCount == 0)

        // Sheriff: one denied in 3 days, one never answered and overdue.
        // The archived request is not counted, as in every report.
        let sheriff = reporting.scorecard(for: fixture.sheriff, asOf: fixture.now)
        #expect(sheriff.requestCount == 2)
        #expect(sheriff.answeredCount == 1)
        #expect(sheriff.medianDaysToFirstResponse == 3)
        #expect(sheriff.onTimeRate == 0.5)
        #expect(sheriff.decidedCount == 1)
        #expect(sheriff.denialRate == 1)
        #expect(sheriff.overdueCount == 1)
        #expect(sheriff.openCount == 1)
    }

    @Test("An agency with nothing filed has no history and no summary")
    func emptyAgency() throws {
        let fixture = ReportFixture()
        let quiet = Agency(name: "Quiet Township")
        fixture.context.insert(quiet)
        _ = fixture.workflow.createRequest(title: "Unfiled draft", in: nil, agency: quiet, context: fixture.context)

        let card = fixture.environment.reporting.scorecard(for: quiet, asOf: fixture.now)
        #expect(card.requestCount == 1)
        #expect(card.filedCount == 0)
        #expect(!card.hasHistory)
        #expect(card.medianDaysToFirstResponse == nil)
        #expect(card.onTimeRate == nil)
        #expect(card.denialRate == nil)
        #expect(card.typicalFee == nil)
        #expect(card.exemptions.isEmpty)
        #expect(card.summary == nil)
    }

    // MARK: Fees

    @Test("The typical fee is the median charged across requests that carried a fee")
    func typicalFee() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting
        #expect(reporting.scorecard(for: fixture.borough, asOf: fixture.now).typicalFee == nil)

        // An estimate is a quote, not a charge: still no typical fee.
        fixture.workflow.addFee(amount: 99, kind: .estimated, note: "", to: fixture.onTime, context: fixture.context)
        var card = reporting.scorecard(for: fixture.borough, asOf: fixture.now)
        #expect(card.typicalFee == nil)
        #expect(card.feeCount == 0)

        fixture.workflow.addFee(amount: 10, kind: .charged, note: "", to: fixture.onTime, context: fixture.context)
        fixture.workflow.addFee(amount: 10, kind: .paid, note: "", to: fixture.onTime, context: fixture.context)
        card = reporting.scorecard(for: fixture.borough, asOf: fixture.now)
        #expect(card.typicalFee == 10)
        #expect(card.feeCount == 1)
        #expect(card.feesPaid == 10)

        // Two fee-bearing requests: the median is the midpoint, to the cent.
        fixture.workflow.addFee(amount: Decimal(string: "25.25") ?? 0, kind: .charged, note: "", to: fixture.late, context: fixture.context)
        card = reporting.scorecard(for: fixture.borough, asOf: fixture.now)
        #expect(card.feeCount == 2)
        #expect(card.typicalFee == Decimal(string: "17.62"))
        #expect(card.feesPaid == 10)
    }

    @Test("Median of money values")
    func decimalMedian() {
        #expect(ReportEngine.median([Decimal]()) == nil)
        #expect(ReportEngine.median([Decimal(5)]) == 5)
        #expect(ReportEngine.median([Decimal(30), 5, 10]) == 10)
        #expect(ReportEngine.median([Decimal(1), 2, 3, 100]) == Decimal(string: "2.5"))
    }

    // MARK: Exemptions

    @Test("Usual exemptions are ranked by how often the agency cited them")
    func exemptions() throws {
        let fixture = ReportFixture()
        let workflow = fixture.workflow
        workflow.recordExemption(code: "sample-privacy", name: "Privacy", on: fixture.denied, context: fixture.context)
        workflow.recordExemption(code: "sample-privacy", name: "Privacy", on: fixture.overdue, context: fixture.context)
        workflow.recordExemption(code: "sample-security", name: "Security", on: fixture.denied, context: fixture.context)
        // Another agency's claims and an archived request's don't count.
        workflow.recordExemption(code: "sample-drafts", name: "Drafts", on: fixture.onTime, context: fixture.context)
        workflow.recordExemption(code: "sample-old", name: "Old", on: fixture.archived, context: fixture.context)

        let card = fixture.environment.reporting.scorecard(for: fixture.sheriff, asOf: fixture.now)
        #expect(card.exemptions.map(\.id) == ["sample-privacy", "sample-security"])
        #expect(card.exemptions.map(\.claims) == [2, 1])
        #expect(card.exemptions.first?.name == "Privacy")

        // The same rows Statistics lists for the same requests.
        let facts = ReportEngine.filter(fixture.facts, with: ReportFilter(), asOf: fixture.now, calendar: .current)
            .filter { $0.agencyKey == fixture.sheriff.assistantID }
        #expect(card.exemptions == ReportStatistics(facts: facts, asOf: fixture.now, calendar: .current).exemptions)
    }

    // MARK: Summary line

    @Test("The summary speaks only from answers, and says how many")
    func summary() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting

        let borough = reporting.scorecard(for: fixture.borough, asOf: fixture.now)
        #expect(borough.summary == "Usually answers in 24 days, on time 50% of the time (2 requests answered).")

        let sheriff = reporting.scorecard(for: fixture.sheriff, asOf: fixture.now)
        #expect(sheriff.summary == "Usually answers in 3 days, on time 50% of the time (1 request answered).")

        // Filed but never answered: nothing to go on yet.
        let silent = Agency(name: "Silent Authority")
        fixture.context.insert(silent)
        let request = fixture.workflow.createRequest(title: "Unanswered", in: nil, agency: silent, context: fixture.context)
        fixture.workflow.markSubmitted(request, on: ReportFixture.day(2026, 11, 13), method: .email, context: fixture.context)
        let card = reporting.scorecard(for: silent, asOf: fixture.now)
        #expect(card.hasHistory)
        #expect(card.summary == nil)
    }

    @Test("Day counts read naturally")
    func dayText() {
        #expect(AgencyScorecard.daysText(1) == "1 day")
        #expect(AgencyScorecard.daysText(0) == "0 days")
        #expect(AgencyScorecard.daysText(24) == "24 days")
        #expect(AgencyScorecard.daysText(3.5) == "3.5 days")
    }

    @Test("The agency page says what each figure rests on")
    func pageWording() throws {
        let fixture = ReportFixture()
        let reporting = fixture.environment.reporting
        let borough = reporting.scorecard(for: fixture.borough, asOf: fixture.now)
        #expect(AgencyScorecardSection.deadlineDetail(borough) == "Of 2 measured")
        #expect(AgencyScorecardSection.footnote(borough) == "From 2 requests filed with this agency. Archived requests aren't counted.")

        let sheriff = reporting.scorecard(for: fixture.sheriff, asOf: fixture.now)
        #expect(AgencyScorecardSection.deadlineDetail(sheriff) == "Of 2 measured, 1 overdue now")
        #expect(AgencyScorecardSection.footnote(sheriff) == "From 2 requests filed with this agency, 1 still open. Archived requests aren't counted.")
    }

    // MARK: Scope

    @Test("A scorecard over a narrower set of requests counts only those")
    func narrowedRequests() throws {
        let fixture = ReportFixture()
        let card = fixture.environment.reporting.scorecard(for: fixture.borough, among: [fixture.onTime, fixture.denied], asOf: fixture.now)
        // The denied request belongs to another agency.
        #expect(card.requestCount == 1)
        #expect(card.medianDaysToFirstResponse == 4)
        #expect(card.onTimeRate == 1)
    }
}
