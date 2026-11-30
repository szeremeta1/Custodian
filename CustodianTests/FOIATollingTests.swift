//
//  FOIATollingTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Tolling the FOIA clock (5 U.S.C. § 552(a)(6)(A)(ii)): the business
//  days left when the agency stops the clock run again from the day it
//  receives the requester's answer.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

@MainActor
private func makeTestEnvironment() -> AppEnvironment {
    let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
    let settings = AppSettings(store: store)
    settings.notificationsEnabled = false
    return AppEnvironment(
        settings: settings,
        modelContainer: PersistenceController.makeInMemoryContainer(),
        attachmentStore: .makeEphemeral(),
        defaults: store
    )
}

@Suite("FOIA tolling")
struct DeadlineTollingTests {
    let calculator = BusinessDayCalculator(calendar: calendar, holidayProvider: FederalHolidayProvider())

    @Test("The days left when the clock stops run again from the restart")
    func remainingDaysResume() {
        // Due Friday March 20, 2026. Tolled Monday March 9 with nine
        // business days left (March 10–13, 16–20). The answer arrives
        // Monday March 23, so the nine days run March 24 – April 3.
        let due = DeadlineTolling.resumedDueDate(
            dueDate: date(2026, 3, 20), tolledOn: date(2026, 3, 9),
            resumedOn: date(2026, 3, 23), calculator: calculator
        )
        #expect(due == date(2026, 4, 3))
        #expect(DeadlineTolling.tolledBusinessDays(
            tolledOn: date(2026, 3, 9), resumedOn: date(2026, 3, 23), calculator: calculator
        ) == 10)
    }

    @Test("Federal holidays don't count while the clock runs again")
    func holidaysSkipped() {
        // Due Monday November 23, 2026; tolled Wednesday November 18 with
        // three days left (Nov 19, 20, 23). Restarted Monday November 23:
        // Nov 24, 25, then Thanksgiving (26) is skipped, so Friday the 27th.
        let due = DeadlineTolling.resumedDueDate(
            dueDate: date(2026, 11, 23), tolledOn: date(2026, 11, 18),
            resumedOn: date(2026, 11, 23), calculator: calculator
        )
        #expect(due == date(2026, 11, 27))
    }

    @Test("Tolling after the deadline passed, or an answer before the stop, changes nothing")
    func noEffect() {
        let lateStop = DeadlineTolling.resumedDueDate(
            dueDate: date(2026, 3, 20), tolledOn: date(2026, 3, 20),
            resumedOn: date(2026, 4, 1), calculator: calculator
        )
        #expect(lateStop == date(2026, 3, 20))

        let reversed = DeadlineTolling.resumedDueDate(
            dueDate: date(2026, 3, 20), tolledOn: date(2026, 3, 9),
            resumedOn: date(2026, 3, 9), calculator: calculator
        )
        #expect(reversed == date(2026, 3, 20))
        #expect(DeadlineTolling.tolledBusinessDays(
            tolledOn: date(2026, 3, 9), resumedOn: date(2026, 3, 2), calculator: calculator
        ) == 0)
    }

    @Test("FOIA publishes both tolling grounds with their subclauses; OPRA has none")
    func tollingRules() {
        let rules = FederalFOIA().tollingRules
        #expect(rules.map(\.id) == ["foia-information-request", "foia-fee-clarification"])
        #expect(rules.map(\.citation) == ["5 U.S.C. § 552(a)(6)(A)(ii)(I)", "5 U.S.C. § 552(a)(6)(A)(ii)(II)"])
        #expect(NewJerseyOPRA().tollingRules.isEmpty)
    }
}

@Suite("FOIA tolling workflow")
@MainActor
struct TollingWorkflowTests {
    @Test("Recording tolling moves the effective deadline and logs it")
    func recordTolling() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let agency = Agency(name: "Example Federal Agency")
        agency.defaultLawID = FederalFOIA.lawID
        context.insert(agency)

        let request = environment.workflow.createRequest(
            title: "Contracts", in: nil, agency: agency, context: context
        )
        // Submitted Monday Feb 23, 2026: twenty working days → March 23.
        environment.workflow.markSubmitted(request, on: date(2026, 2, 23), method: .portal, context: context)
        #expect(request.statutoryDueAt == date(2026, 3, 23))

        // Tolled Friday March 13 (six days left: 16–20, 23), answered
        // Wednesday March 18: the six days run March 19 – 26.
        let newDue = environment.workflow.recordTolling(
            request, rule: FederalFOIA().tollingRules[0],
            tolledOn: date(2026, 3, 13), resumedOn: date(2026, 3, 18),
            context: context
        )
        #expect(newDue == date(2026, 3, 26))
        #expect(request.effectiveDueDate == date(2026, 3, 26))
        #expect(request.statutoryDueAt == date(2026, 3, 23))

        let event = request.eventList.first { $0.title == "Clock Tolled" }
        #expect(event != nil)
        #expect(event?.detail.contains("3 business days tolled") == true)
    }

    @Test("A request with no deadline isn't changed")
    func noDeadline() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Draft", in: nil, agency: nil, context: context
        )
        let result = environment.workflow.recordTolling(
            request, rule: FederalFOIA().tollingRules[1],
            tolledOn: date(2026, 3, 13), resumedOn: date(2026, 3, 18),
            context: context
        )
        #expect(result == nil)
        #expect(request.overrideDueAt == nil)
    }
}
