//
//  PersistenceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Seeding, the status catalog, and the request workflow against an
//  in-memory store — the same wiring as the app, minus the disk.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

/// Builds an isolated environment: in-memory store, scratch preferences,
/// ephemeral attachment directory. Notifications stay disabled so tests
/// never touch UNUserNotificationCenter authorization.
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

@Suite("Seeding & status catalog")
@MainActor
struct SeedingTests {
    @Test("First launch seeds every built-in status, idempotently")
    func seedsStatuses() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        // AppEnvironment.init already seeded; run again to prove idempotence.
        SeedService.seedIfNeeded(context: context)

        let definitions = try context.fetch(FetchDescriptor<StatusDefinition>())
        #expect(definitions.count == BuiltInStatus.allCases.count)
        #expect(Set(definitions.map(\.key)) == Set(BuiltInStatus.allCases.map(\.rawValue)))
    }

    @Test("Built-in templates and a starter workspace exist")
    func seedsTemplatesAndWorkspace() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())
        #expect(templates.contains { $0.isBuiltIn && $0.kind == .requestLetter })
        #expect(templates.contains { $0.isBuiltIn && $0.kind == .certification })

        let workspaces = try context.fetch(FetchDescriptor<Workspace>())
        #expect(!workspaces.isEmpty)
    }

    @Test("The status catalog resolves names, colors, and openness")
    func catalogResolves() {
        let environment = makeTestEnvironment()
        let catalog = environment.statusCatalog

        #expect(catalog.name(for: "draft") == "Draft")
        #expect(catalog.isOpen("draft"))
        #expect(!catalog.isOpen("completed"))
        #expect(!catalog.isOpen("no-responsive-records"))
        #expect(!catalog.isOpen("withdrawn"))
        #expect(catalog.deadlineApplies(to: "submitted"))
        #expect(!catalog.deadlineApplies(to: "draft"))
        // Unknown keys fall back gracefully.
        #expect(catalog.name(for: "no-such-key") == "no-such-key")
    }

    @Test("The 1.1 fixup moves legacy agency phone values into the fax field, once")
    func agencyPhoneToFaxMigration() throws {
        let store = UserDefaults(suiteName: "CustodianTests-\(UUID().uuidString)")!
        let settings = AppSettings(store: store)
        settings.notificationsEnabled = false
        let container = PersistenceController.makeInMemoryContainer()

        // Simulate a pre-1.1 store: a fax number living in the phone field.
        let agency = Agency(name: "Borough of Harbor Point")
        agency.phone = "(732) 555-0100"
        container.mainContext.insert(agency)
        try container.mainContext.save()

        SeedService.seedIfNeeded(context: container.mainContext, defaults: store)
        #expect(agency.fax == "(732) 555-0100")
        #expect(agency.phone.isEmpty)

        // After the flag is set, newly entered phone numbers stay put.
        agency.phone = "(732) 555-0199"
        SeedService.seedIfNeeded(context: container.mainContext, defaults: store)
        #expect(agency.phone == "(732) 555-0199")
        #expect(agency.fax == "(732) 555-0100")
    }
}

@Suite("Request workflow")
@MainActor
struct RequestWorkflowTests {
    @Test("Creating a request logs a Created timeline event")
    func createLogsEvent() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Council minutes",
            in: nil,
            agency: nil,
            context: context
        )
        #expect(request.eventList.contains { $0.kind == .created })
        #expect(request.statusKey == BuiltInStatus.draft.rawValue)
    }

    @Test("Backdated submissions keep Created first on the timeline")
    func backdatedSubmissionKeepsCreatedFirst() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Old fax request", in: nil, agency: nil, context: context
        )
        let lastMonth = Calendar.current.date(byAdding: .day, value: -30, to: .now)!
        environment.workflow.markSubmitted(request, on: lastMonth, method: .fax, context: context)

        let ordered = request.eventsByDate
        #expect(ordered.first?.kind == .created)
        #expect(ordered.first!.occurredAt < lastMonth)
    }

    @Test("Marking submitted computes the statutory due date and logs it")
    func submitComputesDeadline() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let calendar = Calendar(identifier: .gregorian)
        let submitted = calendar.date(from: DateComponents(year: 2026, month: 6, day: 1))!

        let request = environment.workflow.createRequest(
            title: "CAD reports", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(
            request, on: submitted, method: .email,
            confirmationNumber: "W-100", context: context
        )

        let expectedDue = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10))!
        #expect(request.statutoryDueAt == expectedDue)
        #expect(request.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(request.confirmationNumber == "W-100")
        #expect(request.eventList.contains { $0.kind == .submitted })
    }

    @Test("Extensions move the effective due date; overrides beat both")
    func deadlinePrecedence() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Budget", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(request, on: .now, method: .portal, context: context)
        let statutory = request.statutoryDueAt
        #expect(request.effectiveDueDate == statutory)

        let extended = Calendar.current.date(byAdding: .day, value: 10, to: .now)!
        environment.workflow.grantExtension(request, until: extended, context: context)
        #expect(request.effectiveDueDate == extended)
        #expect(request.statusKey == BuiltInStatus.extensionGranted.rawValue)

        let override = Calendar.current.date(byAdding: .day, value: 20, to: .now)!
        environment.workflow.overrideDeadline(request, to: override, context: context)
        #expect(request.effectiveDueDate == override)

        environment.workflow.overrideDeadline(request, to: nil, context: context)
        #expect(request.effectiveDueDate == extended)
    }

    @Test("Granting an extension supersedes a stale manual override")
    func extensionClearsOverride() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Body-cam footage", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(request, on: .now, method: .email, context: context)

        let override = Calendar.current.date(byAdding: .day, value: 5, to: .now)!
        environment.workflow.overrideDeadline(request, to: override, context: context)
        #expect(request.effectiveDueDate == override)

        // The newly granted extension must actually move the effective
        // deadline rather than being masked by the older override.
        let extended = Calendar.current.date(byAdding: .day, value: 15, to: .now)!
        environment.workflow.grantExtension(request, until: extended, context: context)
        #expect(request.overrideDueAt == nil)
        #expect(request.effectiveDueDate == extended)
    }

    @Test("Response outcomes resolve requests with the right status and date")
    func responseOutcomes() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let receivedOn = Calendar.current.date(byAdding: .day, value: -5, to: .now)!

        let completed = environment.workflow.createRequest(
            title: "Permits", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(completed, on: .now, method: .email, context: context)
        environment.workflow.recordResponse(
            completed, outcome: .complete, summary: "Records received by email.",
            on: receivedOn, context: context
        )
        #expect(completed.statusKey == BuiltInStatus.completed.rawValue)
        #expect(completed.completedAt == receivedOn)
        #expect(completed.recordsReceivedSummary == "Records received by email.")

        let noRecords = environment.workflow.createRequest(
            title: "Blotter", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(
            noRecords, outcome: .noRecords, summary: "Custodian certified none exist.", context: context
        )
        #expect(noRecords.statusKey == BuiltInStatus.noResponsiveRecords.rawValue)
        #expect(noRecords.completedAt != nil)
        #expect(noRecords.eventList.contains { $0.kind == .noResponsiveRecords })

        let partial = environment.workflow.createRequest(
            title: "CAD", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(partial, outcome: .partial, summary: "First batch.", context: context)
        #expect(partial.statusKey == BuiltInStatus.partialResponse.rawValue)
        #expect(partial.completedAt == nil)
    }

    @Test("Status changes stamp milestones and log events")
    func statusSideEffects() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "IA reports", in: nil, agency: nil, context: context
        )
        environment.workflow.changeStatus(request, to: BuiltInStatus.acknowledged.rawValue, context: context)
        #expect(request.acknowledgedAt != nil)
        #expect(request.eventList.contains { $0.kind == .acknowledged })

        environment.workflow.changeStatus(request, to: BuiltInStatus.denied.rawValue, context: context)
        #expect(request.completedAt != nil)
        #expect(request.eventList.contains { $0.kind == .denied })

        let withdrawn = environment.workflow.createRequest(
            title: "Old matter", in: nil, agency: nil, context: context
        )
        environment.workflow.changeStatus(withdrawn, to: BuiltInStatus.withdrawn.rawValue, context: context)
        #expect(withdrawn.completedAt != nil)
        #expect(!environment.statusCatalog.isOpen(withdrawn.statusKey))
    }

    @Test("Reopening a resolved request clears its resolution date")
    func reopenClearsCompletedAt() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Bodycam footage", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(
            request, outcome: .complete, summary: "Received.", context: context
        )
        #expect(request.completedAt != nil)

        // More records turn out to be owed — the request goes active again.
        environment.workflow.changeStatus(
            request, to: BuiltInStatus.awaitingResponse.rawValue, context: context
        )
        #expect(request.completedAt == nil)
        #expect(request.responseDurationDays == nil)

        // A partial response after completion also reopens it.
        environment.workflow.recordResponse(
            request, outcome: .complete, summary: "Received again.", context: context
        )
        environment.workflow.recordResponse(
            request, outcome: .partial, summary: "Second batch owed.", context: context
        )
        #expect(request.completedAt == nil)
    }

    @Test("Fees aggregate by kind")
    func feeTotals() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Contracts", in: nil, agency: nil, context: context
        )
        environment.workflow.addFee(amount: 10, kind: .charged, note: "", to: request, context: context)
        environment.workflow.addFee(amount: 7.50, kind: .paid, note: "", to: request, context: context)
        environment.workflow.addFee(amount: 2.50, kind: .paid, note: "", to: request, context: context)

        #expect(request.feeTotal(.paid) == 10)
        #expect(request.feeTotal(.charged) == 10)
        #expect(request.feeTotal(.refunded) == 0)
    }
}
