//
//  ReportDataTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Dashboard's agency rows, grouped by identity and stable on ties,
//  and report values written for spreadsheets. The reports themselves
//  are covered in ReportEngineTests.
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

    @Test("Spreadsheet numbers are plain and two-place")
    func csvNumbers() throws {
        #expect(ReportCSV.money(try #require(Decimal(string: "12.5"))) == "12.50")
        #expect(ReportCSV.money(1000) == "1000.00")
        #expect(ReportCSV.money(-10) == "-10.00")
        #expect(ReportCSV.oneDecimal(3.25) == "3.2" || ReportCSV.oneDecimal(3.25) == "3.3")
    }
}
