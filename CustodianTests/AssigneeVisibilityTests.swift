//
//  AssigneeVisibilityTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  "Assigned to" is offered only in a library that uses it. Hiding the
//  field never touches the value: it still exports and imports.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@Suite("Assigned to")
@MainActor
struct AssigneeVisibilityTests {
    @Test("A library with no assignees doesn't offer the field; one assignee brings it back")
    func fieldFollowsTheLibrary() throws {
        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        context.insert(RecordsRequest(title: "Council minutes"))
        let payroll = RecordsRequest(title: "Payroll")
        context.insert(payroll)
        try context.save()

        #expect(try context.fetch(RecordsRequest.assignedDescriptor).isEmpty)

        payroll.assignedTo = "Dana"
        try context.save()
        #expect(try context.fetch(RecordsRequest.assignedDescriptor).map(\.title) == ["Payroll"])

        payroll.assignedTo = ""
        try context.save()
        #expect(try context.fetch(RecordsRequest.assignedDescriptor).isEmpty)
    }

    @Test("A hidden assignee still exports")
    func hiddenValueStillExports() throws {
        let container = PersistenceController.makeInMemoryContainer()
        let catalog = StatusCatalog()
        catalog.load(from: container.mainContext)
        let request = RecordsRequest(title: "Payroll")
        request.assignedTo = "Dana"
        container.mainContext.insert(request)

        #expect(ExportService.record(from: request, statusCatalog: catalog).assignedTo == "Dana")
    }
}
