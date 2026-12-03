//
//  DeadlineCaseFileTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Opt-in: runs the deadline engine over a file of cases and writes what
//  it computes, so the dates of a real library can be checked against
//  this build without opening the library. Nothing is read but the case
//  file, and nothing is written but the result file.
//
//  Run with
//    TEST_RUNNER_CUSTODIAN_DEADLINE_CASES=<cases.json>
//    TEST_RUNNER_CUSTODIAN_DEADLINE_RESULTS=<results.json>
//  and -only-testing:CustodianTests/DeadlineCaseFileTests.
//
//  cases.json is an array of objects: id, law, received (YYYY-MM-DD) and,
//  optionally, closed_days, extended_due, agency_stated_due, override,
//  as_of, and expected_statutory_due / expected_due to check. Each result
//  repeats the id with statutory_due, due, due_basis, earliest_chase and,
//  with as_of, past_due.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Deadline case file", .enabled(if: ProcessInfo.processInfo.environment["CUSTODIAN_DEADLINE_CASES"] != nil))
@MainActor
struct DeadlineCaseFileTests {
    struct Case: Decodable {
        var id: String
        var law: String
        var received: String?
        var closed_days: String?
        var extended_due: String?
        var agency_stated_due: String?
        var override: String?
        var as_of: String?
        var expected_statutory_due: String?
        var expected_due: String?
    }

    struct Result: Encodable {
        var id: String
        var law: String
        var received: String?
        var statutory_due: String?
        var due: String?
        var due_basis: String?
        var earliest_chase: String?
        var past_due: Bool?
    }

    @Test("Every case computes, and matches where an expected date is given")
    func run() throws {
        let environment = ProcessInfo.processInfo.environment
        let casesURL = URL(filePath: try #require(environment["CUSTODIAN_DEADLINE_CASES"]))
        let resultsURL = URL(filePath: try #require(environment["CUSTODIAN_DEADLINE_RESULTS"]))
        let cases = try JSONDecoder().decode([Case].self, from: Data(contentsOf: casesURL))
        let calendar = Calendar(identifier: .gregorian)
        let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
        let catalog = StatusCatalog()

        func day(_ text: String?) -> Date? {
            guard let text, let parsed = AssistantDates.parse(String(text.prefix(10))) else { return nil }
            return calendar.startOfDay(for: parsed)
        }
        func text(_ date: Date?) -> String? {
            date.map(AssistantDates.dayString)
        }

        var results: [Result] = []
        for item in cases {
            let agency = Agency(name: item.id)
            agency.closedDays = item.closed_days ?? ""
            let request = RecordsRequest(title: item.id, agency: agency)
            request.lawID = item.law
            request.statusKey = BuiltInStatus.submitted.rawValue
            request.submittedAt = day(item.received)
            request.statutoryDueAt = engine.statutoryDueDate(for: request)
            request.extendedDueAt = day(item.extended_due)
            request.agencyStatedDueAt = day(item.agency_stated_due)
            request.overrideDueAt = day(item.override)

            let pastDue = day(item.as_of).map { engine.isPastDue(request, statusCatalog: catalog, asOf: $0.addingTimeInterval(12 * 3600)) }
            results.append(Result(
                id: item.id, law: item.law, received: item.received,
                statutory_due: text(request.statutoryDueAt), due: text(request.effectiveDueDate),
                due_basis: request.dueDateBasis?.rawValue, earliest_chase: text(engine.earliestChaseDate(for: request)),
                past_due: pastDue
            ))
            if let expected = item.expected_statutory_due {
                #expect(text(request.statutoryDueAt) == expected, "\(item.id): statutory due")
            }
            if let expected = item.expected_due {
                #expect(text(request.effectiveDueDate) == expected, "\(item.id): due")
            }
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(results).write(to: resultsURL)
        #expect(results.count == cases.count)
    }
}
