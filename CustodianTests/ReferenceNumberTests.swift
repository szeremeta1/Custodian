//
//  ReferenceNumberTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A request's own reference number: the next-number rule, uniqueness,
//  and what the workflow does with both.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Reference numbers: the rule")
struct ReferenceNumberingTests {
    @Test("Splits a number into prefix, value and width")
    func parts() {
        #expect(ReferenceNumbering.parts(of: "R-042") == ReferenceNumbering.Parts(prefix: "R-", number: 42, width: 3))
        #expect(ReferenceNumbering.parts(of: " 2026-17 ") == ReferenceNumbering.Parts(prefix: "2026-", number: 17, width: 2))
        #expect(ReferenceNumbering.parts(of: "17") == ReferenceNumbering.Parts(prefix: "", number: 17, width: 2))
        #expect(ReferenceNumbering.parts(of: "Draft") == nil)
        #expect(ReferenceNumbering.parts(of: "") == nil)
    }

    @Test("The next number continues the most used prefix at its widest width")
    func next() {
        #expect(ReferenceNumbering.next(after: ["R-001", "R-009", "R-002"]) == "R-010")
        #expect(ReferenceNumbering.next(after: ["R-9", "R-010"]) == "R-011")
        #expect(ReferenceNumbering.next(after: ["R-099"]) == "R-100")
        #expect(ReferenceNumbering.next(after: ["R-1", "R-2", "PD-40", "", "notes"]) == "R-3")
        #expect(ReferenceNumbering.next(after: ["r-5", "R-6"]) == "R-7")
    }

    @Test("A library that doesn't number its requests gets no number")
    func noneWithoutAPattern() {
        #expect(ReferenceNumbering.next(after: []) == nil)
        #expect(ReferenceNumbering.next(after: ["", "", "Minutes"]) == nil)
    }

    @Test("Taken ignores case and spaces; empty is never taken")
    func taken() {
        #expect(ReferenceNumbering.isTaken("r-042 ", among: ["R-042"]))
        #expect(!ReferenceNumbering.isTaken("R-043", among: ["R-042"]))
        #expect(!ReferenceNumbering.isTaken("", among: ["", "R-042"]))
    }
}

@Suite("Reference numbers: workflow")
@MainActor
struct ReferenceNumberWorkflowTests {
    let environment: AppEnvironment
    var context: ModelContext { environment.modelContainer.mainContext }
    var workflow: RequestWorkflowService { environment.workflow }

    init() throws {
        let store = try #require(UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)"))
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        environment = AppEnvironment(
            settings: settings,
            modelContainer: PersistenceController.makeInMemoryContainer(),
            attachmentStore: .makeEphemeral(),
            defaults: store
        )
    }

    @Test("New requests take the next number only once the library numbers its requests")
    func autoAssign() throws {
        let first = workflow.createRequest(title: "Minutes", in: nil, agency: nil, context: context)
        #expect(first.registerID.isEmpty)

        try workflow.setReferenceNumber(first, to: "R-041", context: context)
        let second = workflow.createRequest(title: "Budget", in: nil, agency: nil, context: context)
        #expect(second.registerID == "R-042")
        let copy = workflow.duplicate(second, context: context)
        #expect(copy.registerID == "R-043")

        let given = workflow.createRequest(title: "Payroll", in: nil, agency: nil, referenceNumber: " PD-7 ", context: context)
        #expect(given.registerID == "PD-7")
        let none = workflow.createRequest(title: "Snow", in: nil, agency: nil, referenceNumber: "", context: context)
        #expect(none.registerID.isEmpty)
    }

    @Test("A number another request uses is refused; clearing and keeping one's own are fine")
    func uniqueness() throws {
        let first = workflow.createRequest(title: "Minutes", in: nil, agency: nil, referenceNumber: "R-1", context: context)
        let second = workflow.createRequest(title: "Budget", in: nil, agency: nil, referenceNumber: "R-2", context: context)

        #expect(throws: RecordCorrectionError.self) { try workflow.setReferenceNumber(second, to: "r-1", context: context) }
        #expect(second.registerID == "R-2")
        #expect(workflow.requestUsing(referenceNumber: "R-1", context: context) === first)
        #expect(workflow.requestUsing(referenceNumber: "R-1", except: first, context: context) == nil)

        try workflow.setReferenceNumber(second, to: "R-2", context: context)
        try workflow.setReferenceNumber(second, to: "", context: context)
        #expect(second.registerID.isEmpty)
    }

    @Test("Search finds a request by its reference number")
    func searchable() {
        let request = workflow.createRequest(title: "Minutes", in: nil, agency: nil, referenceNumber: "R-777", context: context)
        #expect(request.searchableText.contains("R-777"))
    }
}
