//
//  LawEngineTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The provider contract and the New Jersey OPRA implementation.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Law registry")
struct LawRegistryTests {
    @Test("Standard registry resolves New Jersey OPRA")
    func resolvesOPRA() {
        let registry = LawRegistry.standard()
        let law = registry.law(id: NewJerseyOPRA.lawID)
        #expect(law != nil)
        #expect(law?.displayName == "New Jersey OPRA")
        #expect(registry.law(id: "does-not-exist") == nil)
        #expect(!registry.all.isEmpty)
    }
}

@Suite("New Jersey OPRA provider")
struct NewJerseyOPRATests {
    let law = NewJerseyOPRA()

    @Test("Statutory parameters")
    func parameters() {
        #expect(law.responsePeriod == .businessDays(7))
        #expect(law.jurisdiction.code == "US-NJ")
        #expect(law.terminology.custodianTitle == "Records Custodian")
        #expect(law.terminology.appealVenues.contains("Government Records Council"))
    }

    @Test("Empty drafts fail validation with errors")
    func emptyDraft() {
        let issues = law.validate(RequestDraft())
        #expect(issues.contains { $0.severity == .error })
    }

    @Test("Overbroad phrasing draws a warning")
    func overbroadWarning() {
        let draft = RequestDraft(
            title: "Everything",
            bodyText: "Any and all records concerning the police department from 2024.",
            agencyName: "Township of Example"
        )
        let issues = law.validate(draft)
        #expect(issues.contains { $0.severity == .warning && $0.message.contains("Any and all") })
    }

    @Test("Commercial use draws a certification warning")
    func commercialWarning() {
        let draft = RequestDraft(
            title: "Permits",
            bodyText: "All building permits issued in 2025.",
            agencyName: "Township of Example",
            isCommercialUse: true
        )
        let issues = law.validate(draft)
        #expect(issues.contains { $0.message.contains("commercial use") })
    }

    @Test("A specific, dated request passes without errors")
    func cleanDraft() {
        let draft = RequestDraft(
            title: "Council minutes",
            bodyText: "Minutes of the township council meetings held between January 2025 and March 2025.",
            agencyName: "Township of Example"
        )
        let issues = law.validate(draft)
        #expect(!issues.contains { $0.severity == .error })
    }
}
