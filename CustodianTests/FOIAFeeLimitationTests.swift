//
//  FOIAFeeLimitationTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  5 U.S.C. § 552(a)(4)(A)(viii): a late agency may not charge search
//  fees, or duplication fees to news-media and educational requesters.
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

@Suite("FOIA late-response fee limitation")
struct FOIAFeeLimitationTests {
    @Test("An answer on or before the deadline keeps fees; after it, they're barred")
    func timing() {
        let deadline = date(2026, 3, 23)
        #expect(FOIAFeeLimitation.assess(
            feeCategory: .other, deadline: deadline, determinationOn: date(2026, 3, 23),
            asOf: date(2026, 4, 30), calendar: calendar
        ) == .notApplicable)
        #expect(FOIAFeeLimitation.assess(
            feeCategory: .other, deadline: deadline, determinationOn: date(2026, 3, 24),
            asOf: date(2026, 4, 30), calendar: calendar
        ) == .barred(fees: FOIAFeeLimitation.barredFees(for: .other), missedDeadline: deadline))
    }

    @Test("Still waiting: barred only once today is past the deadline")
    func waiting() {
        let deadline = date(2026, 3, 23)
        #expect(FOIAFeeLimitation.assess(
            feeCategory: nil, deadline: deadline, determinationOn: nil,
            asOf: date(2026, 3, 23), calendar: calendar
        ) == .notApplicable)
        #expect(FOIAFeeLimitation.assess(
            feeCategory: nil, deadline: deadline, determinationOn: nil,
            asOf: date(2026, 3, 24), calendar: calendar
        ).message != nil)
        #expect(FOIAFeeLimitation.assess(
            feeCategory: nil, deadline: nil, determinationOn: nil,
            asOf: date(2026, 3, 24), calendar: calendar
        ) == .notApplicable)
    }

    @Test("News media and educational requesters lose all fees; others lose search fees")
    func categories() {
        #expect(FOIAFeeLimitation.barredFees(for: .newsMedia).hasPrefix("all fees"))
        #expect(FOIAFeeLimitation.barredFees(for: .educational).hasPrefix("all fees"))
        #expect(FOIAFeeLimitation.barredFees(for: .commercial).hasPrefix("search fees"))
        #expect(FOIAFeeLimitation.barredFees(for: .other).hasPrefix("search fees"))
        #expect(FOIAFeeLimitation.barredFees(for: nil).hasPrefix("search fees"))
    }
}

@Suite("FOIA fee limitation on stored requests")
@MainActor
struct FOIAFeeLimitationRequestTests {
    private func submittedRequest(_ environment: AppEnvironment) -> RecordsRequest {
        let context = environment.modelContainer.mainContext
        let agency = Agency(name: "Example Federal Agency")
        agency.defaultLawID = FederalFOIA.lawID
        context.insert(agency)
        let request = environment.workflow.createRequest(title: "Contracts", in: nil, agency: agency, context: context)
        // Submitted Monday Feb 23, 2026: due March 23.
        environment.workflow.markSubmitted(request, on: date(2026, 2, 23), method: .portal, context: context)
        return request
    }

    @Test("A late answer bars fees; an OPRA request never does")
    func lateAnswer() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest(environment)
        environment.workflow.recordResponse(request, outcome: .denied, summary: "", on: date(2026, 4, 1), context: context)
        #expect(environment.deadlineEngine.foiaFeeLimitation(for: request, asOf: date(2026, 4, 2)).message != nil)

        request.lawID = NewJerseyOPRA.lawID
        #expect(environment.deadlineEngine.foiaFeeLimitation(for: request, asOf: date(2026, 4, 2)) == .notApplicable)
    }

    @Test("A timely unusual-circumstances notice excuses the delay through the extended date")
    func timelyExtension() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest(environment)
        let tier = FederalFOIA().extensionTiers[0]
        environment.workflow.grantExtension(
            request, until: date(2026, 4, 6), tier: tier, noticeOn: date(2026, 3, 10), context: context
        )
        #expect(environment.deadlineEngine.foiaFeeLimitation(for: request, asOf: date(2026, 4, 1)) == .notApplicable)
        #expect(environment.deadlineEngine.foiaFeeLimitation(for: request, asOf: date(2026, 4, 7)).message != nil)
    }

    @Test("A notice that arrives after the original deadline excuses nothing")
    func lateExtensionNotice() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = submittedRequest(environment)
        let tier = FederalFOIA().extensionTiers[0]
        environment.workflow.grantExtension(
            request, until: date(2026, 4, 6), tier: tier, noticeOn: date(2026, 3, 25), context: context
        )
        #expect(environment.deadlineEngine.foiaFeeLimitation(for: request, asOf: date(2026, 3, 30))
            == .barred(fees: FOIAFeeLimitation.barredFees(for: nil), missedDeadline: date(2026, 3, 23)))
    }
}
