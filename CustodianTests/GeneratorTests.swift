//
//  GeneratorTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The generator addresses a letter and its email to the same agency.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Generator")
@MainActor
struct GeneratorTests {
    @Test("One agency answers both 'who is the letter to' and 'who is the email to'")
    func recipientAgencyPrecedence() {
        let generator = RequestGeneratorService()
        let tailored = Agency(name: "Borough of Example")
        let filedWith = Agency(name: "Example County Prosecutor")
        let picked = Agency(name: "State Police")
        let template = RequestTemplate(name: "Borough OPRA form letter")
        template.agency = tailored

        let bare = RecordsRequest(title: "Zoning board minutes")
        #expect(generator.recipientAgency(selected: nil, request: nil, template: template) === tailored)
        #expect(generator.recipientAgency(selected: nil, request: bare, template: template) === tailored)

        let filed = RecordsRequest(title: "Use-of-force reports")
        filed.agency = filedWith
        #expect(generator.recipientAgency(selected: nil, request: filed, template: template) === filedWith)
        #expect(generator.recipientAgency(selected: picked, request: filed, template: template) === picked)
    }
}
