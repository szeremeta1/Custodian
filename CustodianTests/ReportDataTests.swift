//
//  ReportDataTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The rows behind By Agency, Fee Ledger, Monthly and the summary
//  export: grouped by identity, stable on ties, reconciled with the
//  dashboard's fee rule, and written for spreadsheets.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Report data")
@MainActor
struct ReportDataTests {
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

    private func agency(_ name: String, in municipality: String, _ environment: AppEnvironment) -> Agency {
        let agency = Agency(name: name)
        agency.municipality = municipality
        environment.modelContainer.mainContext.insert(agency)
        return agency
    }

    private func requests(_ count: Int, for agency: Agency?, municipality: String = "", in environment: AppEnvironment) -> [RecordsRequest] {
        (0..<count).map { index in
            let request = environment.workflow.createRequest(
                title: "\(agency?.name ?? municipality) \(index)", in: nil, agency: agency,
                context: environment.modelContainer.mainContext
            )
            if agency == nil { request.municipality = municipality }
            return request
        }
    }

    @Test("By Agency keeps same-named agencies apart and breaks ties by name")
    func agencyRowsByIdentity() {
        let environment = makeTestEnvironment()
        let newark = agency("Police Department", in: "Newark", environment)
        let trenton = agency("Police Department", in: "Trenton", environment)
        let city = agency("Trenton", in: "Trenton", environment)
        let all = requests(3, for: newark, in: environment)
            + requests(2, for: trenton, in: environment)
            + requests(2, for: city, in: environment)
            + requests(2, for: nil, municipality: "Trenton", in: environment)
            + requests(1, for: nil, in: environment)

        let rows = AgencyReportRow.rows(for: all, statusCatalog: environment.statusCatalog)
        #expect(rows.map(\.name) == [
            "Police Department (Newark)",
            "Police Department (Trenton)",
            "Trenton",
            "Trenton (no agency on file)",
            "Unassigned",
        ])
        #expect(rows.map(\.total) == [3, 2, 2, 2, 1])
        let again = AgencyReportRow.rows(for: all.reversed(), statusCatalog: environment.statusCatalog)
        #expect(again.map(\.name) == rows.map(\.name))
    }

    @Test("Fee Ledger signs refunds, leaves estimates out, and keeps same-day entries in order")
    func feeLedger() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(title: "Overcharged", in: nil, agency: nil, context: context)
        let quoted = environment.workflow.createRequest(title: "Quoted", in: nil, agency: nil, context: context)
        let sameDay = try day(2026, 11, 2)
        for (amount, kind) in [(Decimal(50), FeeKind.charged), (50, .paid), (10, .refunded)] {
            let fee = environment.workflow.addFee(amount: amount, kind: kind, note: "", to: request, context: context)
            fee.incurredAt = sameDay
        }
        environment.workflow.addFee(amount: 200, kind: .estimated, note: "", to: quoted, context: context)

        let entries = FeeLedgerEntry.entries(for: [request, quoted])
        let again = FeeLedgerEntry.entries(for: [quoted, request])
        #expect(entries.map(\.id) == again.map(\.id))
        let counted = entries.filter(\.countsTowardTotals).reduce(Decimal.zero) { $0 + ($1.kind == .paid || $1.kind == .refunded ? $1.signedAmount : 0) }
        #expect(counted == request.feeSettlement.paid)
        #expect(entries.first { $0.kind == .refunded }?.signedAmount == -10)
        #expect(entries.first { $0.kind == .estimated }?.countsTowardTotals == false)

        let report = ReportContent(kind: .fees, requests: [request, quoted], summaryOrder: [], statusCatalog: environment.statusCatalog)
        #expect(report.csvRows.contains(["Paid (net of refunds)", "40.00"]))
        #expect(report.csvRows.contains(["Outstanding", "0.00"]))
    }

    @Test("Monthly says what it leaves out and writes months as yyyy-MM")
    func monthlyExclusions() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let now = try day(2026, 11, 29)
        let recent = environment.workflow.createRequest(title: "Recent", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(recent, on: try day(2026, 11, 2), method: .email, context: context)
        let old = environment.workflow.createRequest(title: "Old", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(old, on: try day(2024, 6, 3), method: .email, context: context)
        _ = environment.workflow.createRequest(title: "Draft", in: nil, agency: nil, context: context)
        let all = try context.fetch(FetchDescriptor<RecordsRequest>())

        let report = MonthlyReport(requests: all, now: now)
        #expect(report.countedTotal == 1)
        #expect(report.unsubmittedCount == 1)
        #expect(report.olderCount == 1)
        #expect(report.exclusionNote?.contains("1 not yet submitted") == true)
        #expect(ReportCSV.month(try day(2026, 11, 2)) == "2026-11")
    }

    @Test("Spreadsheet numbers are plain and two-place")
    func csvNumbers() throws {
        #expect(ReportCSV.money(try #require(Decimal(string: "12.5"))) == "12.50")
        #expect(ReportCSV.money(1000) == "1000.00")
        #expect(ReportCSV.money(-10) == "-10.00")
        #expect(ReportCSV.oneDecimal(3.25) == "3.2" || ReportCSV.oneDecimal(3.25) == "3.3")
    }

    @Test("The summary export follows the table's sort order")
    func summaryExportOrder() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let late = environment.workflow.createRequest(title: "Late", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(late, on: try day(2026, 11, 2), method: .email, context: context)
        let early = environment.workflow.createRequest(title: "Early", in: nil, agency: nil, context: context)
        environment.workflow.markSubmitted(early, on: try day(2026, 9, 1), method: .email, context: context)

        let report = ReportContent(
            kind: .summary,
            requests: [late, early],
            summaryOrder: [KeyPathComparator(\RequestSummaryRow.dueSortKey)],
            statusCatalog: environment.statusCatalog
        )
        #expect(report.summaryRequests.map(\.title) == ["Early", "Late"])
        #expect(report.table.rows.map(\.first) == ["Early", "Late"])
    }

    @Test("The No Workspace scope covers exactly the requests outside every workspace")
    func noWorkspaceScope() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let workspace = Workspace(name: "Maple Township")
        context.insert(workspace)
        let filed = environment.workflow.createRequest(title: "Filed", in: workspace, agency: nil, context: context)
        let loose = environment.workflow.createRequest(title: "Loose", in: nil, agency: nil, context: context)
        let all = [filed, loose]

        #expect(all.filter(ReportScope.noWorkspace.includes).map(\.title) == ["Loose"])
        #expect(all.filter(ReportScope.workspace(workspace).includes).map(\.title) == ["Filed"])
        #expect(all.filter(ReportScope.all.includes).count == 2)
    }
}
