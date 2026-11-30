//
//  AppealTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The appeals module end to end: venue rules from the law engine, filing
//  deadline math, workflow transitions, template seeding, generation
//  context, export columns, and metrics.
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

// MARK: - Law engine venues

@Suite("Appeal venues (NJ OPRA)")
struct AppealVenueTests {
    let law = NewJerseyOPRA()

    @Test("OPRA offers the GRC and Superior Court, both within 45 calendar days")
    func venues() {
        let venues = law.appealOptions
        #expect(venues.count == 2)

        let grc = venues.first { $0.id == "nj-grc" }
        #expect(grc != nil)
        #expect(grc?.filingWindow == .calendarDays(45))

        let court = venues.first { $0.id == "nj-superior-court" }
        #expect(court != nil)
        #expect(court?.filingWindow == .calendarDays(45))
    }
}

// MARK: - Deadline math

@Suite("Appeal filing deadlines")
@MainActor
struct AppealDeadlineTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("45 calendar days runs straight through weekends and holidays")
    func calendarWindow() {
        // Denied Monday, June 1, 2026 → 45 calendar days → July 16, 2026.
        let deadline = engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 1),
            window: .calendarDays(45),
            lawID: NewJerseyOPRA.lawID
        )
        #expect(deadline == date(2026, 7, 16))
    }

    @Test("A last day landing on a weekend extends to the next business day")
    func lastDayRule() {
        // Denied Wednesday, June 3, 2026 → 45 calendar days → Saturday,
        // July 18. Under NJ R. 1:3-1 the period runs to Monday, July 20.
        let deadline = engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 3),
            window: .calendarDays(45),
            lawID: NewJerseyOPRA.lawID
        )
        #expect(deadline == date(2026, 7, 20))
    }

    @Test("No window means no deadline")
    func noWindow() {
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 1),
            window: nil,
            lawID: NewJerseyOPRA.lawID
        ) == nil)
    }

    @Test("Business-day windows honor the jurisdiction's holiday calendar")
    func businessDayWindow() {
        // Denied Thursday, July 2, 2026. Friday July 3 is the observed
        // Independence Day, so 5 business days = July 6–10 → July 10.
        let deadline = engine.appealFilingDeadline(
            deniedOn: date(2026, 7, 2),
            window: .businessDays(5),
            lawID: NewJerseyOPRA.lawID
        )
        #expect(deadline == date(2026, 7, 10))
    }
}

// MARK: - Workflow

@Suite("Appeal workflow")
@MainActor
struct AppealWorkflowTests {
    private func courtVenue(_ environment: AppEnvironment) -> AppealVenue {
        environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!
            .appealOptions.first { $0.id == "nj-superior-court" }!
    }

    private func grcVenue(_ environment: AppEnvironment) -> AppealVenue {
        environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!
            .appealOptions.first { $0.id == "nj-grc" }!
    }

    @Test("Starting a court appeal computes the 45-day deadline and logs it")
    func startCourtAppeal() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Bodycam footage", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(
            request, outcome: .denied, summary: "Exemption claimed.",
            on: date(2026, 6, 1), context: context
        )

        let appeal = environment.workflow.startAppeal(
            for: request,
            venue: courtVenue(environment),
            deniedOn: date(2026, 6, 1),
            notes: "Consult counsel first.",
            context: context
        )

        #expect(appeal.status == .preparing)
        #expect(appeal.filingDeadline == date(2026, 7, 16))
        #expect(appeal.venueID == "nj-superior-court")
        #expect(appeal.notes == "Consult counsel first.")
        #expect(request.currentAppeal === appeal)
        #expect(request.activeAppeal === appeal)
        #expect(request.eventList.contains { $0.title == "Appeal Started" })
        // Starting an appeal does not change the request status by itself.
        #expect(request.statusKey == BuiltInStatus.denied.rawValue)
    }

    @Test("GRC appeals have the 45-day statutory deadline (N.J.S.A. 47:1A-6)")
    func startGRCAppeal() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Blotter", in: nil, agency: nil, context: context
        )
        let appeal = environment.workflow.startAppeal(
            for: request,
            venue: grcVenue(environment),
            deniedOn: date(2026, 6, 1),
            context: context
        )
        #expect(appeal.filingDeadline == date(2026, 7, 16))
        // A venue with no fixed window still gets no deadline.
        #expect(environment.deadlineEngine.appealFilingDeadline(
            deniedOn: date(2026, 6, 1), window: nil, lawID: NewJerseyOPRA.lawID
        ) == nil)
    }

    @Test("Filing moves the request to Appealed with a backdated event")
    func markFiled() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "IA reports", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(
            request, outcome: .denied, summary: "", context: context
        )
        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment),
            deniedOn: .now, context: context
        )

        let filedDate = date(2026, 7, 1)
        environment.workflow.markAppealFiled(
            appeal, on: filedDate, docketNumber: "GRC 2026-123", context: context
        )

        #expect(appeal.status == .filed)
        #expect(appeal.filedOn == filedDate)
        #expect(appeal.docketNumber == "GRC 2026-123")
        #expect(request.statusKey == BuiltInStatus.appealed.rawValue)
        // The matter is live again, so the resolution date clears.
        #expect(request.completedAt == nil)

        let filedEvent = request.eventList.first { $0.kind == .appealed }
        #expect(filedEvent != nil)
        #expect(filedEvent?.occurredAt == filedDate)
        #expect(filedEvent?.detail.contains("GRC 2026-123") == true)
    }

    @Test("A decision records the outcome and moves the request forward")
    func recordDecision() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Contracts", in: nil, agency: nil, context: context
        )
        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: .now, context: context
        )
        environment.workflow.markAppealFiled(appeal, on: .now, context: context)

        let decisionDate = date(2026, 9, 15)
        environment.workflow.recordAppealDecision(
            appeal,
            outcome: .accessGranted,
            on: decisionDate,
            summary: "Council ordered disclosure within 10 business days.",
            newRequestStatusKey: BuiltInStatus.awaitingResponse.rawValue,
            context: context
        )

        #expect(appeal.status == .decided)
        #expect(appeal.outcome == .accessGranted)
        #expect(appeal.decidedOn == decisionDate)
        #expect(request.statusKey == BuiltInStatus.awaitingResponse.rawValue)
        #expect(request.activeAppeal == nil)
        #expect(request.eventList.contains { $0.title == "Appeal Decided" })
    }

    @Test("A decision can leave the request status untouched")
    func decisionWithoutStatusChange() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Permits", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(request, outcome: .denied, summary: "", context: context)
        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: .now, context: context
        )
        environment.workflow.markAppealFiled(appeal, on: .now, context: context)

        environment.workflow.recordAppealDecision(
            appeal, outcome: .accessDenied, on: .now,
            newRequestStatusKey: nil, context: context
        )
        #expect(request.statusKey == BuiltInStatus.appealed.rawValue)
        #expect(appeal.outcome == .accessDenied)
    }

    @Test("Withdrawal deactivates the appeal so a new one can begin")
    func withdraw() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Budget", in: nil, agency: nil, context: context
        )
        let first = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: .now, context: context
        )
        environment.workflow.withdrawAppeal(first, context: context)

        #expect(first.status == .withdrawn)
        #expect(request.activeAppeal == nil)

        let second = environment.workflow.startAppeal(
            for: request, venue: courtVenue(environment), deniedOn: .now, context: context
        )
        #expect(request.currentAppeal === second)
        #expect(request.appealList.count == 2)
    }

    @Test("Withdrawing a filed appeal restores the pre-filing status and resolution date")
    func withdrawAfterFilingRestoresState() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Vouchers", in: nil, agency: nil, context: context
        )
        let deniedDate = date(2026, 5, 1)
        environment.workflow.recordResponse(
            request, outcome: .denied, summary: "", on: deniedDate, context: context
        )

        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: deniedDate, context: context
        )
        environment.workflow.markAppealFiled(appeal, on: date(2026, 5, 10), context: context)
        #expect(request.statusKey == BuiltInStatus.appealed.rawValue)
        #expect(request.completedAt == nil)

        environment.workflow.withdrawAppeal(appeal, context: context)
        #expect(request.statusKey == BuiltInStatus.denied.rawValue)
        #expect(request.completedAt == deniedDate)
    }

    @Test("Manual status changes are never clobbered by a later withdrawal")
    func withdrawRespectsManualStatus() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Logs", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(request, outcome: .denied, summary: "", context: context)
        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: .now, context: context
        )
        environment.workflow.markAppealFiled(appeal, on: .now, context: context)

        // The user moves the request somewhere else by hand…
        environment.workflow.changeStatus(request, to: BuiltInStatus.litigation.rawValue, context: context)
        // …so withdrawal must not touch it.
        environment.workflow.withdrawAppeal(appeal, context: context)
        #expect(request.statusKey == BuiltInStatus.litigation.rawValue)
    }

    @Test("Backdated decisions stamp the resolution on the decision date")
    func backdatedDecisionStampsCorrectly() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Old appeal", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(request, outcome: .denied, summary: "", context: context)
        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: .now, context: context
        )
        environment.workflow.markAppealFiled(appeal, on: .now, context: context)

        let decisionDate = date(2026, 3, 2)
        environment.workflow.recordAppealDecision(
            appeal, outcome: .accessDenied, on: decisionDate,
            newRequestStatusKey: BuiltInStatus.closed.rawValue, context: context
        )
        #expect(request.completedAt == decisionDate)
        let closedEvent = request.eventList.first { $0.kind == .closed }
        #expect(closedEvent?.occurredAt == decisionDate)
    }

    @Test("A won appeal restarts the compliance clock instead of reviving the old deadline")
    func wonAppealRestartsDeadline() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "ALPR data", in: nil, agency: nil, context: context
        )
        // Submitted long ago — the original statutory deadline is far past.
        environment.workflow.markSubmitted(request, on: date(2026, 1, 5), method: .email, context: context)
        environment.workflow.recordResponse(
            request, outcome: .denied, summary: "", on: date(2026, 1, 20), context: context
        )
        let appeal = environment.workflow.startAppeal(
            for: request, venue: grcVenue(environment), deniedOn: date(2026, 1, 20), context: context
        )
        environment.workflow.markAppealFiled(appeal, on: date(2026, 2, 2), context: context)

        // Decided Monday, June 1, 2026: compliance due one fresh OPRA
        // window later — seven business days → June 10, 2026.
        environment.workflow.recordAppealDecision(
            appeal, outcome: .accessGranted, on: date(2026, 6, 1),
            newRequestStatusKey: BuiltInStatus.awaitingResponse.rawValue, context: context
        )
        #expect(request.overrideDueAt == date(2026, 6, 10))
        #expect(request.effectiveDueDate == date(2026, 6, 10))

        let assessment = environment.deadlineEngine.assessment(
            for: request, statusCatalog: environment.statusCatalog, asOf: date(2026, 6, 2)
        )
        #expect(!assessment.isOverdue)
    }

    @Test("Filing countdown counts calendar days and goes negative when missed")
    func filingCountdown() {
        let appeal = Appeal(venueID: "nj-superior-court", venueName: "Superior Court")
        let today = calendar.startOfDay(for: .now)

        appeal.filingDeadline = calendar.date(byAdding: .day, value: 10, to: today)
        #expect(appeal.calendarDaysUntilFilingDeadline() == 10)

        appeal.filingDeadline = today
        #expect(appeal.calendarDaysUntilFilingDeadline() == 0)

        appeal.filingDeadline = calendar.date(byAdding: .day, value: -3, to: today)
        #expect(appeal.calendarDaysUntilFilingDeadline() == -3)

        // Once filed, the countdown is moot.
        appeal.status = .filed
        #expect(appeal.calendarDaysUntilFilingDeadline() == nil)
    }

    @Test("Outcomes suggest sensible next statuses")
    func suggestedStatuses() {
        #expect(AppealOutcome.accessGranted.suggestedRequestStatus == .awaitingResponse)
        #expect(AppealOutcome.accessDenied.suggestedRequestStatus == .closed)
        #expect(AppealOutcome.settled.suggestedRequestStatus == .completed)
    }
}

// MARK: - Integration surfaces

@Suite("Appeal integration")
@MainActor
struct AppealIntegrationTests {
    @Test("The GRC complaint template is seeded with a stable identifier")
    func grcTemplateSeeded() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())

        let grc = templates.first { $0.builtInIdentifier == "nj-grc-complaint" }
        #expect(grc != nil)
        #expect(grc?.kind == .appeal)
        #expect(grc?.bodyText.contains("N.J.S.A. 47:1A-6") == true)
        // Every built-in carries its identifier.
        #expect(templates.filter(\.isBuiltIn).allSatisfy { !$0.builtInIdentifier.isEmpty })
    }

    @Test("Re-seeding adopts legacy built-ins by name instead of duplicating")
    func legacyTemplateAdoption() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        // Simulate a pre-1.2 store: a built-in without an identifier.
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())
        let standard = templates.first { $0.builtInIdentifier == "nj-opra-standard-request" }!
        standard.builtInIdentifier = ""
        try context.save()

        SeedService.seedIfNeeded(context: context, defaults: UserDefaults(suiteName: "CustodianTests-\(UUID())")!)

        let after = try context.fetch(FetchDescriptor<RequestTemplate>())
        #expect(after.count == templates.count)  // no duplicate
        #expect(standard.builtInIdentifier == "nj-opra-standard-request")  // re-adopted
    }

    @Test("A renamed legacy built-in is adopted by its unedited body, not duplicated")
    func renamedLegacyTemplateAdoption() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        // Pre-1.2 store where the user renamed a built-in template.
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())
        let standard = templates.first { $0.builtInIdentifier == "nj-opra-standard-request" }!
        standard.builtInIdentifier = ""
        standard.name = "My OPRA Letter"
        try context.save()

        SeedService.seedIfNeeded(context: context, defaults: UserDefaults(suiteName: "CustodianTests-\(UUID())")!)

        let after = try context.fetch(FetchDescriptor<RequestTemplate>())
        #expect(after.count == templates.count)  // no duplicate
        #expect(standard.builtInIdentifier == "nj-opra-standard-request")
        #expect(standard.name == "My OPRA Letter")  // rename preserved
    }

    @Test("Generator context carries the denial date and stated basis")
    func generatorContext() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "CAD reports", in: nil, agency: nil, context: context
        )
        environment.workflow.recordResponse(
            request, outcome: .denied,
            summary: "Claimed criminal investigatory exemption.",
            on: date(2026, 6, 5), context: context
        )
        let venue = environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!
            .appealOptions.first { $0.id == "nj-grc" }!
        environment.workflow.startAppeal(
            for: request, venue: venue, deniedOn: date(2026, 6, 5), context: context
        )

        let values = environment.generator.contextValues(
            request: request, agency: nil, settings: environment.settings
        )
        #expect(values[TemplateToken.denialDate.rawValue]?.contains("2026") == true)
        #expect(values[TemplateToken.denialReason.rawValue] == "Claimed criminal investigatory exemption.")
    }

    @Test("Exports carry the current appeal's venue, filing date, and outcome")
    func exportColumns() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Salaries", in: nil, agency: nil, context: context
        )
        let venue = environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!
            .appealOptions.first { $0.id == "nj-grc" }!
        let appeal = environment.workflow.startAppeal(
            for: request, venue: venue, deniedOn: .now, context: context
        )
        environment.workflow.markAppealFiled(appeal, on: date(2026, 7, 1), context: context)
        environment.workflow.recordAppealDecision(
            appeal, outcome: .accessGranted, on: date(2026, 8, 1),
            newRequestStatusKey: nil, context: context
        )

        let record = ExportService.record(from: request, statusCatalog: environment.statusCatalog)
        #expect(record.appealVenue == "Government Records Council")
        #expect(record.appealFiled == "2026-07-01")
        #expect(record.appealOutcome == "Access Granted")
        #expect(ExportService.csvHeaders.contains("Appeal Venue"))
    }

    @Test("Appeal rate counts requests with appeal records")
    func appealRateMetric() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let appealed = environment.workflow.createRequest(
            title: "A", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(appealed, on: .now, method: .email, context: context)
        let venue = environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!.appealOptions[0]
        environment.workflow.startAppeal(for: appealed, venue: venue, deniedOn: .now, context: context)

        let plain = environment.workflow.createRequest(
            title: "B", in: nil, agency: nil, context: context
        )
        environment.workflow.markSubmitted(plain, on: .now, method: .email, context: context)

        let metrics = DashboardMetrics(
            requests: [appealed, plain],
            statusCatalog: environment.statusCatalog,
            agenda: environment.agenda.agenda(for: [appealed, plain])
        )
        #expect(metrics.appealRate == 0.5)
    }

    @Test("Deleting an appeal keeps the request and reschedules cleanly")
    func deleteAppeal() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let request = environment.workflow.createRequest(
            title: "Minutes", in: nil, agency: nil, context: context
        )
        let venue = environment.lawRegistry.law(id: NewJerseyOPRA.lawID)!.appealOptions[0]
        let appeal = environment.workflow.startAppeal(
            for: request, venue: venue, deniedOn: .now, context: context
        )
        environment.workflow.deleteAppeal(appeal, context: context)

        #expect(request.appealList.isEmpty)
        #expect(request.eventList.contains { $0.title == "Appeal Removed" })
    }
}
