//
//  DashboardMetricsTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Chart data and money figures behind the dashboard, at a fixed "now".
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private func makeTestEnvironment() -> AppEnvironment {
    let suite = "CustodianTests-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: suite) ?? .standard
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

private func day(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
    try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 10)))
}

@Suite("Dashboard metrics")
@MainActor
struct DashboardMetricsTests {
    private func metrics(_ requests: [RecordsRequest], in environment: AppEnvironment, now: Date) -> DashboardMetrics {
        DashboardMetrics(
            requests: requests,
            statusCatalog: environment.statusCatalog,
            agenda: environment.agenda.agenda(for: requests, asOf: now),
            now: now
        )
    }

    private func agency(_ name: String, in environment: AppEnvironment) -> Agency {
        let agency = Agency(name: name)
        environment.modelContainer.mainContext.insert(agency)
        return agency
    }

    @Test("Most-requested agencies break ties alphabetically, every time")
    func topAgencyTiesAreStable() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        var requests: [RecordsRequest] = []
        let counts = [("NJDOT", 7), ("Maple Township", 5), ("NJDEP", 4), ("NTSB", 3), ("FBI", 3), ("EPA", 3), ("Lakeview", 1)]
        for (name, count) in counts {
            let owner = agency(name, in: environment)
            for index in 0..<count {
                requests.append(environment.workflow.createRequest(title: "\(name) \(index)", in: nil, agency: owner, context: context))
            }
        }

        let names = metrics(requests, in: environment, now: try day(2026, 11, 29)).topAgencies.map(\.name)
        #expect(names == ["NJDOT", "Maple Township", "NJDEP", "EPA", "FBI"])
    }

    @Test("Requests per month counts the submitted date, never the import date")
    func perMonthUsesSubmittedDate() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try day(2026, 11, 29)
        let calendar = Calendar.current

        // Imported in November, filed in March.
        let filed = environment.workflow.createRequest(title: "Filed in March", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(filed, on: try day(2026, 3, 10), method: .email, context: context)
        filed.createdAt = now
        // Imported in November with no filing date at all.
        let undated = environment.workflow.createRequest(title: "Undated import", in: nil, agency: nil, context: context)
        undated.createdAt = now

        let result = metrics([filed, undated], in: environment, now: now)
        func count(inMonthOf date: Date) -> Int? {
            result.perMonth.first { calendar.isDate($0.month, equalTo: date, toGranularity: .month) }?.count
        }
        #expect(result.perMonth.count == 12)
        #expect(count(inMonthOf: try day(2026, 3, 1)) == 1)
        #expect(count(inMonthOf: now) == 0)
        #expect(result.perMonth.reduce(0) { $0 + $1.count } == 1)
        #expect(result.unsubmittedCount == 1)
    }

    @Test("Imports recognise common 'date filed' headers and backdate creation")
    func importRecognisesFiledDateHeaders() throws {
        for header in ["Date Filed", "Filed", "Request Date", "Date"] {
            let mapping = ImportService.guessMapping(headers: ["Title", header])
            #expect(mapping.columns[.submittedDate] == 1, "\(header) should map to Date Submitted")
        }

        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let preview = ImportPreview(headers: ["Title", "Date Filed"], rows: [["Old request", "2025-03-14"]])
        _ = ImportService.apply(
            preview: preview,
            mapping: ImportService.guessMapping(headers: preview.headers),
            workspace: nil,
            statusCatalog: environment.statusCatalog,
            deadlineEngine: environment.deadlineEngine,
            context: context
        )
        let imported = try #require(try context.fetch(FetchDescriptor<RecordsRequest>()).first)
        let filed = try #require(imported.submittedAt)
        #expect(Calendar.current.isDate(filed, inSameDayAs: try day(2025, 3, 14)))
        #expect(Calendar.current.isDate(imported.createdAt, inSameDayAs: try day(2025, 3, 14)))
    }

    private func request(_ title: String, fees: [(Decimal, FeeKind)], in environment: AppEnvironment) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: title, in: nil, agency: nil, context: context)
        for (amount, kind) in fees {
            environment.workflow.addFee(amount: amount, kind: kind, note: "", to: request, context: context)
        }
        return request
    }

    @Test("A waived charge is not outstanding")
    func waiverSettlesCharge() throws {
        let environment = makeTestEnvironment()
        let waived = request("Waived", fees: [(160, .charged), (160, .waived)], in: environment)
        let result = metrics([waived], in: environment, now: try day(2026, 11, 29))
        #expect(result.feesPaid == 0)
        #expect(result.feesWaived == 160)
        #expect(result.feesOutstanding == 0)
    }

    @Test("A payment on one request doesn't pay another request's charge")
    func outstandingIsPerRequest() throws {
        let environment = makeTestEnvironment()
        let paidOnly = request("Imported payment", fees: [(25, .paid)], in: environment)
        let unpaid = request("Unpaid invoice", fees: [(160, .charged)], in: environment)
        let result = metrics([paidOnly, unpaid], in: environment, now: try day(2026, 11, 29))
        #expect(result.feesPaid == 25)
        #expect(result.feesOutstanding == 160)
    }

    @Test("A refund reduces what was paid without creating a balance")
    func refundsNetOut() throws {
        let environment = makeTestEnvironment()
        let refunded = request("Overcharged", fees: [(40, .charged), (40, .paid), (15, .refunded)], in: environment)
        let result = metrics([refunded], in: environment, now: try day(2026, 11, 29))
        #expect(result.feesPaid == 25)
        #expect(result.feesOutstanding == 0)
        #expect(result.feesBilled == 25)
    }

    @Test("A refund shows the same net payment on the request, in exports and on the dashboard")
    func refundsNetEverywhere() throws {
        let environment = makeTestEnvironment()
        let refunded = request("Overcharged", fees: [(40, .charged), (40, .paid), (15, .refunded)], in: environment)
        let partly = request("Partly paid", fees: [(100, .charged), (60, .paid)], in: environment)

        #expect(refunded.feeSettlement.paid == 25)
        #expect(refunded.feeSettlement.outstanding == 0)
        #expect(partly.feeSettlement.outstanding == 40)
        #expect(ExportService.record(from: refunded, statusCatalog: environment.statusCatalog).feesPaid == "25")

        let result = metrics([refunded, partly], in: environment, now: try day(2026, 11, 29))
        #expect(result.feesPaid == refunded.feeSettlement.paid + partly.feeSettlement.paid)
        #expect(result.feesOutstanding == refunded.feeSettlement.outstanding + partly.feeSettlement.outstanding)
    }

    @Test("Paid + outstanding + waived always adds up to what was billed")
    func feesAddUp() throws {
        let environment = makeTestEnvironment()
        let requests = [
            request("Partly paid", fees: [(100, .charged), (60, .paid)], in: environment),
            request("Partly waived", fees: [(80, .charged), (30, .waived)], in: environment),
            request("Overpaid", fees: [(10, .charged), (12.5, .paid)], in: environment),
            request("Estimate only", fees: [(50, .estimated)], in: environment),
            request("Nothing", fees: [], in: environment),
        ]
        let result = metrics(requests, in: environment, now: try day(2026, 11, 29))
        #expect(result.feesPaid == Decimal(string: "72.5"))
        #expect(result.feesOutstanding == 90)
        #expect(result.feesWaived == 30)
        #expect(result.feesBilled == result.feesPaid + result.feesOutstanding + result.feesWaived)
        #expect(result.feesBilled == Decimal(string: "192.5"))
    }

    @Test("Every request counts once in the status donut, even in a status the catalog lost")
    func donutMatchesTotal() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let requests = (0..<3).map { environment.workflow.createRequest(title: "R\($0)", in: nil, agency: nil, context: context) }
        requests[0].statusKey = "retired-custom-status"
        let result = metrics(requests, in: environment, now: try day(2026, 11, 29))
        #expect(result.statusBreakdown.reduce(0) { $0 + $1.count } == result.totalCount)
        #expect(result.statusBreakdown.last?.key == "retired-custom-status")
    }

    @Test("Appeal rate is out of submitted requests, so it never passes 100%")
    func appealRateBounded() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let filed = environment.workflow.createRequest(title: "Filed", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(filed, on: try day(2026, 3, 2), method: .email, context: context)
        filed.statusKey = BuiltInStatus.appealed.rawValue
        let undated = environment.workflow.createRequest(title: "Imported appeal", in: nil, agency: nil, context: context)
        undated.statusKey = BuiltInStatus.litigation.rawValue

        let result = metrics([filed, undated], in: environment, now: try day(2026, 11, 29))
        #expect(result.appealedCount == 1)
        #expect(result.appealRate == 1)
    }

    @Test("Resolved and response times count closed requests only, never future dates")
    func resolvedNeedsClosedStatus() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try day(2026, 11, 29)
        let done = environment.workflow.createRequest(title: "Done", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(done, on: try day(2026, 11, 2), method: .email, context: context)
        environment.workflow.recordResponse(done, outcome: .complete, summary: "", on: try day(2026, 11, 20), context: context)
        let stillOpen = environment.workflow.createRequest(title: "Open with a stray date", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(stillOpen, on: try day(2026, 11, 2), method: .email, context: context)
        stillOpen.completedAt = try day(2026, 11, 25)
        let typo = environment.workflow.createRequest(title: "Future typo", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(typo, on: try day(2026, 11, 2), method: .email, context: context)
        environment.workflow.recordResponse(typo, outcome: .complete, summary: "", on: try day(2027, 1, 5), context: context)

        let result = metrics([done, stillOpen, typo], in: environment, now: now)
        #expect(result.recentlyCompleted.map(\.title) == ["Done"])
        #expect(result.responseSampleCount == 1)
        #expect(DashboardView.daysText(1) == "1 day")
        #expect(DashboardView.daysText(18) == "18 days")
    }
}

