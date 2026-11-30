//
//  FederalFOIATests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Federal FOIA end to end: the OPM holiday calendar, the 20-working-day
//  clock, provider rules and validation, the three appeal venues, the
//  agency directory, and a full workflow alongside OPRA.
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

// MARK: - Federal holiday calendar

@Suite("Federal holiday calendar")
struct FederalHolidayTests {
    let provider = FederalHolidayProvider()

    private func holidayDates(_ year: Int) -> Set<Date> {
        Set(provider.holidays(observedIn: year, calendar: calendar).map(\.date))
    }

    @Test("The 2026 calendar has all eleven holidays, correctly placed")
    func year2026() {
        let dates = holidayDates(2026)
        #expect(dates.count == 11)
        #expect(dates.contains(date(2026, 1, 1)))    // New Year's (Thursday)
        #expect(dates.contains(date(2026, 1, 19)))   // MLK: third Monday
        #expect(dates.contains(date(2026, 2, 16)))   // Washington's Birthday
        #expect(dates.contains(date(2026, 5, 25)))   // Memorial Day
        #expect(dates.contains(date(2026, 6, 19)))   // Juneteenth (Friday)
        #expect(dates.contains(date(2026, 7, 3)))    // July 4 is Saturday → observed Friday
        #expect(dates.contains(date(2026, 9, 7)))    // Labor Day
        #expect(dates.contains(date(2026, 10, 12)))  // Columbus Day
        #expect(dates.contains(date(2026, 11, 11)))  // Veterans Day (Wednesday)
        #expect(dates.contains(date(2026, 11, 26)))  // Thanksgiving
        #expect(dates.contains(date(2026, 12, 25)))  // Christmas (Friday)
    }

    @Test("No New Jersey specials: Good Friday and Election Day are not federal")
    func noStateSpecials() {
        let dates = holidayDates(2026)
        #expect(!dates.contains(date(2026, 4, 3)))   // Good Friday 2026
        #expect(!dates.contains(date(2026, 11, 3)))  // Election Day 2026
    }

    @Test("Federal Juneteenth is June 19 itself — unlike NJ's third Friday")
    func juneteenthDiffersFromNJ() {
        // 2025: June 19 is a Thursday; NJ observes the third Friday (June 20).
        let federal = holidayDates(2025)
        #expect(federal.contains(date(2025, 6, 19)))
        #expect(!federal.contains(date(2025, 6, 20)))

        let nj = Set(NewJerseyHolidayProvider().holidays(observedIn: 2025, calendar: calendar).map(\.date))
        #expect(nj.contains(date(2025, 6, 20)))
        #expect(!nj.contains(date(2025, 6, 19)))
    }

    @Test("Saturday holidays shift to Friday across the calendar")
    func saturdayObservation() {
        // Juneteenth 2027 falls on Saturday → observed Friday June 18.
        let dates2027 = holidayDates(2027)
        #expect(dates2027.contains(date(2027, 6, 18)))
        #expect(!dates2027.contains(date(2027, 6, 19)))
        // Christmas 2027 falls on Saturday → observed Friday December 24.
        #expect(dates2027.contains(date(2027, 12, 24)))
    }

    @Test("New Year's observation can cross the year boundary")
    func yearBoundary() {
        // January 1, 2022 was a Saturday → observed December 31, 2021.
        #expect(holidayDates(2021).contains(date(2021, 12, 31)))
    }
}

// MARK: - The 20-working-day clock

@Suite("FOIA response deadline")
@MainActor
struct FOIADeadlineTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    @Test("Twenty working days, skipping weekends and Juneteenth")
    func standardClock() {
        // Submitted Monday, June 1, 2026. Juneteenth (Friday June 19) is
        // skipped → the twentieth working day is Tuesday, June 30, 2026.
        let due = engine.statutoryDueDate(forSubmissionOn: date(2026, 6, 1), lawID: FederalFOIA.lawID)
        #expect(due == date(2026, 6, 30))
    }

    @Test("The observed Independence Day pauses the clock")
    func observedHoliday() {
        // Submitted Friday, June 26, 2026; July 3 (observed July 4) is
        // skipped → due Monday, July 27, 2026.
        let due = engine.statutoryDueDate(forSubmissionOn: date(2026, 6, 26), lawID: FederalFOIA.lawID)
        #expect(due == date(2026, 7, 27))
    }

    @Test("OPRA and FOIA clocks diverge for the same submission date")
    func lawsDiverge() {
        let submitted = date(2026, 6, 1)
        let opra = engine.statutoryDueDate(forSubmissionOn: submitted, lawID: NewJerseyOPRA.lawID)
        let foia = engine.statutoryDueDate(forSubmissionOn: submitted, lawID: FederalFOIA.lawID)
        #expect(opra == date(2026, 6, 10))   // 7 business days, NJ calendar
        #expect(foia == date(2026, 6, 30))   // 20 working days, federal calendar
    }
}

// MARK: - Provider rules

@Suite("Federal FOIA provider")
struct FederalFOIAProviderTests {
    let law = FederalFOIA()

    @Test("Statutory parameters")
    func parameters() {
        #expect(law.responsePeriod == .businessDays(20))
        #expect(law.jurisdiction.level == .federal)
        #expect(law.terminology.custodianTitle == "FOIA Officer")
        #expect(law.terminology.statuteShortName == "FOIA")
        #expect(law.submissionMethods.first == .portal)
        #expect(law.forms.contains { $0.id == "foia-doj-361" })
    }

    @Test("Three appeal venues: agency (90 calendar days), OGIS, district court")
    func appealVenues() {
        let venues = law.appealOptions
        #expect(venues.count == 3)

        let agency = venues.first { $0.id == "foia-agency-appeal" }
        #expect(agency?.filingWindow == .calendarDays(90))

        let ogis = venues.first { $0.id == "foia-ogis" }
        #expect(ogis != nil)
        #expect(ogis?.filingWindow == nil)

        let court = venues.first { $0.id == "foia-district-court" }
        #expect(court != nil)
        #expect(court?.filingWindow == nil)
        // The court venue must flag the unsettled limitations question,
        // not assert a hard deadline.
        #expect(court?.practiceNote.contains("unsettled") == true)
    }

    @Test("The 90-day administrative appeal window computes correctly")
    @MainActor
    func appealWindowMath() {
        let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
        let deadline = engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 1),
            window: .calendarDays(90),
            lawID: FederalFOIA.lawID
        )
        // Day 90 is Sunday, August 30; FRCP 6(a)(1)(C)'s last-day rule
        // extends the period to Monday, August 31.
        #expect(deadline == date(2026, 8, 31))
    }

    @Test("Validation: empty drafts, overbreadth, first-party requests")
    func validation() {
        #expect(law.validate(RequestDraft()).contains { $0.severity == .error })

        let overbroad = RequestDraft(
            title: "Everything",
            bodyText: "Any and all records about drones from 2024.",
            agencyName: "Federal Aviation Administration"
        )
        #expect(law.validate(overbroad).contains { $0.severity == .warning })

        let firstParty = RequestDraft(
            title: "My file",
            bodyText: "All records about me maintained in FBI systems, 2020 to 2026.",
            agencyName: "Federal Bureau of Investigation"
        )
        #expect(law.validate(firstParty).contains { $0.message.contains("first-party") })
    }

    @Test("Fee categories carry the right statutory statements")
    func feeCategories() {
        #expect(FOIAFeeCategory.allCases.count == 4)
        #expect(FOIAFeeCategory.newsMedia.letterStatement.contains("news media"))
        #expect(FOIAFeeCategory.other.letterStatement.contains("100 pages"))
    }
}

// MARK: - Workflow & integration

@Suite("FOIA workflow integration")
@MainActor
struct FOIAWorkflowTests {
    @Test("The registry serves both laws without cross-contamination")
    func registry() {
        let registry = LawRegistry.standard()
        #expect(registry.law(id: FederalFOIA.lawID) != nil)
        #expect(registry.law(id: NewJerseyOPRA.lawID)?.responsePeriod == .businessDays(7))
        #expect(registry.all.count >= 2)
    }

    @Test("Picking a FOIA agency makes the request a FOIA request")
    func agencyLawAdoption() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let fbi = Agency(name: "Federal Bureau of Investigation")
        fbi.parentOrganization = "U.S. Department of Justice"
        fbi.defaultLawID = FederalFOIA.lawID
        context.insert(fbi)

        // The workspace default stays OPRA; the agency wins.
        let workspace = Workspace(name: "Mixed Matters")
        context.insert(workspace)

        let request = environment.workflow.createRequest(
            title: "FBI file", in: workspace, agency: fbi, context: context
        )
        #expect(request.lawID == FederalFOIA.lawID)

        environment.workflow.markSubmitted(request, on: date(2026, 6, 1), method: .portal, context: context)
        #expect(request.statutoryDueAt == date(2026, 6, 30)) // federal clock
    }

    @Test("A denied FOIA request appeals to the agency with a 90-day window")
    func foiaAppealFlow() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext

        let request = environment.workflow.createRequest(
            title: "Drone records", in: nil, agency: nil, context: context
        )
        request.lawID = FederalFOIA.lawID
        environment.workflow.markSubmitted(request, on: date(2026, 5, 1), method: .portal, context: context)
        environment.workflow.recordResponse(
            request, outcome: .denied, summary: "Withheld under (b)(7)(A).",
            on: date(2026, 6, 1), context: context
        )

        let venue = environment.lawRegistry.law(id: FederalFOIA.lawID)!
            .appealOptions.first { $0.id == "foia-agency-appeal" }!
        let appeal = environment.workflow.startAppeal(
            for: request, venue: venue, deniedOn: date(2026, 6, 1), context: context
        )
        // Sunday, August 30 rolls to Monday, August 31 (last-day rule).
        #expect(appeal.filingDeadline == date(2026, 8, 31))
    }

    @Test("Referred status: open, clock paused, seeded, logged")
    func referredStatus() {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let catalog = environment.statusCatalog

        #expect(catalog.definition(for: BuiltInStatus.referred.rawValue) != nil)
        #expect(catalog.isOpen(BuiltInStatus.referred.rawValue))
        #expect(!catalog.deadlineApplies(to: BuiltInStatus.referred.rawValue))

        let request = environment.workflow.createRequest(
            title: "Referred matter", in: nil, agency: nil, context: context
        )
        environment.workflow.changeStatus(
            request, to: BuiltInStatus.referred.rawValue,
            note: "Referred to Department of State.", context: context
        )
        #expect(request.eventList.contains { $0.kind == .referred })
    }

    @Test("FOIA templates are seeded with identifiers and the right law")
    func foiaTemplates() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())

        let request = templates.first { $0.builtInIdentifier == "us-foia-standard-request" }
        #expect(request?.lawID == FederalFOIA.lawID)
        #expect(request?.bodyText.contains("5 U.S.C. § 552") == true)

        let appeal = templates.first { $0.builtInIdentifier == "us-foia-admin-appeal" }
        #expect(appeal?.kind == .appeal)

        #expect(templates.contains { $0.builtInIdentifier == "us-foia-fee-waiver" })
    }

    @Test("The generator renders fee category and expedited sections from stored facts")
    func generatorSections() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        environment.settings.requesterName = "Jordan Rivera"
        environment.settings.requesterAddress = "1 Main St"
        environment.settings.requesterEmail = "jordan@example.org"
        environment.settings.requesterPhone = "555-0100"

        let agency = Agency(name: "Central Intelligence Agency")
        agency.mailingAddress = "Information and Privacy Coordinator\nWashington, DC 20505"
        context.insert(agency)

        let request = environment.workflow.createRequest(
            title: "Cold War records", in: nil, agency: agency, context: context
        )
        request.lawID = FederalFOIA.lawID
        request.requestText = "All finished intelligence assessments concerning X, 1960 to 1970."
        request.foiaFeeCategory = .newsMedia
        request.expeditedRequested = true

        let templates = try context.fetch(FetchDescriptor<RequestTemplate>())
        let template = templates.first { $0.builtInIdentifier == "us-foia-standard-request" }!

        let document = environment.generator.generate(
            from: template,
            request: request,
            agency: agency,
            settings: environment.settings,
            overrides: [TemplateToken.expeditedJustification.rawValue: "Ongoing national reporting on declassification policy."]
        )

        #expect(document.body.contains("news media"))
        #expect(document.body.contains("expedited processing under 5 U.S.C. § 552(a)(6)(E)"))
        #expect(document.body.contains("Ongoing national reporting"))
        #expect(document.unresolvedTokens.isEmpty)

        // Without the FOIA facts, both sections vanish silently.
        request.foiaFeeCategory = nil
        request.expeditedRequested = false
        let plain = environment.generator.generate(
            from: template, request: request, agency: agency, settings: environment.settings
        )
        #expect(!plain.body.contains("FEE_CATEGORY"))
        #expect(!plain.body.contains("expedited processing"))
        #expect(plain.unresolvedTokens.isEmpty)
        // Removed sections must not leave stacked blank lines behind.
        #expect(!plain.body.contains("\n\n\n"))
    }
}

// MARK: - Agency directory

@Suite("Federal agency directory")
@MainActor
struct FederalAgencyDirectoryTests {
    @Test("The bundled directory loads, is versioned, and every record is sourced")
    func bundleLoads() throws {
        let directory = try #require(FederalAgencyDirectory.loadBundled())
        #expect(directory.version >= 1)
        #expect(directory.lawID == FederalFOIA.lawID)
        #expect(!directory.agencies.isEmpty)
        #expect(directory.agencies.allSatisfy { !$0.source.isEmpty })
        #expect(directory.agencies.allSatisfy { !$0.name.isEmpty })

        // Component names repeat across departments ("Office of the
        // Secretary" ×4) — record identity and import names must not.
        let ids = directory.agencies.map(\.id)
        #expect(Set(ids).count == ids.count)
        let importNames = directory.agencies.map { directory.uniqueName(for: $0).lowercased() }
        #expect(Set(importNames).count == importNames.count)
    }

    @Test("Same-named components across departments all import, distinctly named")
    func duplicateComponentNamesImport() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let directory = try #require(FederalAgencyDirectory.loadBundled())

        let secretaries = directory.agencies.filter { $0.name == "Office of the Secretary" }
        try #require(secretaries.count >= 2)

        let created = FederalAgencyImporter.importRecords(secretaries, from: directory, context: context)
        #expect(created == secretaries.count)

        let agencies = try context.fetch(FetchDescriptor<Agency>())
        let names = agencies.map(\.name)
        #expect(Set(names).count == names.count)
        // Qualified with the department so pickers stay unambiguous.
        #expect(names.allSatisfy { $0.contains("—") })
    }

    @Test("Import creates FOIA-defaulted agencies once; re-import is a no-op")
    func importIsIdempotent() throws {
        let environment = makeTestEnvironment()
        let context = environment.modelContainer.mainContext
        let directory = try #require(FederalAgencyDirectory.loadBundled())
        let sample = Array(directory.agencies.prefix(3))

        let created = FederalAgencyImporter.importRecords(sample, from: directory, context: context)
        #expect(created == sample.count)

        let again = FederalAgencyImporter.importRecords(sample, from: directory, context: context)
        #expect(again == 0)

        let agencies = try context.fetch(FetchDescriptor<Agency>())
        let imported = agencies.filter { $0.defaultLawID == FederalFOIA.lawID }
        #expect(imported.count == sample.count)
        #expect(imported.allSatisfy { $0.notes.contains("Source:") })
    }
}

@Suite("Federal FOIA official links")
struct FederalFOIAResourceTests {
    @Test("Statute, FOIA.gov, DOJ guidance and OGIS are all listed and survive the https check")
    func officialResources() {
        let resources = FederalFOIA().officialResources
        #expect(resources.count == 7)
        #expect(resources.allSatisfy { $0.url.scheme == "https" && $0.url.host() != nil })
        #expect(Set(resources.map(\.id)).count == resources.count)
        #expect(resources.allSatisfy { $0.id.hasPrefix("foia-") })
        let kinds = Set(resources.map(\.kind))
        #expect(kinds.isSuperset(of: [.statute, .portal, .guidance, .regulation, .appealBody]))
        #expect(resources.contains { $0.url.host() == "www.foia.gov" && $0.kind == .portal })
        #expect(resources.contains { $0.url.host() == "www.archives.gov" && $0.kind == .appealBody })
    }
}
