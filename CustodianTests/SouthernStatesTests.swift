//
//  SouthernStatesTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Southern state records laws: each state's office-closure calendar
//  against the official 2025 and 2026 state calendars, its response clock
//  across holidays, extension tiers, appeal windows and request-linter
//  rules. Fixtures and sources are in Docs/Jurisdictions/<STATE>.md.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private func holidayDates(_ law: some PublicRecordsLaw, _ year: Int) -> Set<Date> {
    Set(law.holidayProvider.holidays(observedIn: year, calendar: calendar).map(\.date))
}

private func set(_ year: Int, _ monthDays: [(Int, Int)]) -> Set<Date> {
    Set(monthDays.map { date(year, $0.0, $0.1) })
}

private func due(_ law: some PublicRecordsLaw, _ submitted: Date) -> Date? {
    law.responseDueDate(forSubmissionOn: submitted, calendar: calendar)
}

@MainActor
private func engine() -> DeadlineEngine {
    DeadlineEngine(lawRegistry: .standard(), calendar: calendar)
}

private func tier(_ law: some PublicRecordsLaw, _ id: String) -> ExtensionTier? {
    law.extensionTiers.first { $0.id == id }
}

private func messages(_ issues: [ValidationIssue]) -> [String] {
    issues.map(\.message)
}

private func draft(
    body: String = "Copies of the 2025 purchasing card statements for the Director's office.",
    agency: String = "Department of Example",
    requester: String = "Alex Example",
    method: SubmissionMethod? = .email
) -> RequestDraft {
    var draft = RequestDraft()
    draft.bodyText = body
    draft.agencyName = agency
    draft.requesterName = requester
    draft.submissionMethod = method
    return draft
}

// MARK: - Registry

@Suite("Southern state laws: registry")
struct SouthernRegistryTests {
    @Test("The standard registry resolves every Southern law, with unique ids and holiday regions")
    func registered() {
        let registry = LawRegistry.standard()
        let ids = [
            VirginiaFOIA.lawID, NorthCarolinaPRL.lawID, SouthCarolinaFOIA.lawID,
        ]
        for id in ids {
            #expect(registry.law(id: id) != nil, "\(id)")
        }
        #expect(Set(registry.all.map { $0.id }).count == registry.all.count)
        #expect(Set(registry.all.map { $0.holidayProvider.regionName }).count == registry.all.count)
    }

    @Test("Every catalog id is prefixed with its state and unique")
    func catalogIDs() {
        let laws: [any PublicRecordsLaw] = [VirginiaFOIA(), NorthCarolinaPRL(), SouthCarolinaFOIA()]
        for law in laws {
            let prefix = law.jurisdiction.code.dropFirst(3).lowercased() + "-"
            let ids = law.exemptionCatalog.map(\.id) + law.extensionTiers.map(\.id) + law.appealOptions.map(\.id)
            #expect(Set(ids).count == ids.count, "\(law.id)")
            for id in ids {
                #expect(id.hasPrefix(prefix), "\(id)")
            }
        }
    }
}

// MARK: - Virginia

@Suite("Virginia FOIA")
struct VirginiaFOIATests {
    let law = VirginiaFOIA()

    @Test("2025 closures match the Commonwealth pay and holiday calendar")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (5, 26), (6, 19), (7, 4), (9, 1), (10, 13),
            (11, 4), (11, 11), (11, 27), (11, 28), (12, 25), (12, 26),
        ]))
    }

    @Test("2026 closures match the state calendar, with July 4 observed Friday and Christmas Eve closed")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (5, 25), (6, 19), (7, 3), (9, 7), (10, 12),
            (11, 3), (11, 11), (11, 26), (11, 27), (12, 24), (12, 25),
        ]))
    }

    @Test("Lee-Jackson Day closed offices through 2019; Election Day and Juneteenth from 2020")
    func calendarHistory() {
        let y2019 = holidayDates(law, 2019)
        #expect(y2019.contains(date(2019, 1, 18)))      // Friday before MLK Day
        #expect(!y2019.contains(date(2019, 11, 5)))     // no Election Day yet
        let y2020 = holidayDates(law, 2020)
        #expect(!y2020.contains(date(2020, 1, 17)))
        #expect(y2020.contains(date(2020, 11, 3)))
        #expect(y2020.contains(date(2020, 6, 19)))
    }

    @Test("Five working days, skipping Thanksgiving and the day after")
    func dueAcrossThanksgiving() {
        #expect(due(law, date(2025, 11, 24)) == date(2025, 12, 3))
    }

    @Test("Five working days across the 2026 Christmas closures")
    func dueAcrossChristmas() {
        #expect(due(law, date(2026, 12, 21)) == date(2026, 12, 30))
    }

    @Test("The seven-day extension gives 12 working days from receipt")
    @MainActor
    func sevenDayExtension() throws {
        let extended = try #require(tier(law, "va-seven-day"))
        #expect(extended.requiresNoticeWithinOriginalWindow)
        #expect(!extended.lateNoticeConsequence.isEmpty)
        #expect(engine().extensionDueDate(forSubmissionOn: date(2025, 11, 24), tier: extended, lawID: law.id) == date(2025, 12, 12))
    }

    @Test("No court filing deadline is invented")
    func appealVenues() {
        #expect(law.appealOptions.map(\.id) == ["va-foia-council", "va-mandamus"])
        #expect(law.appealOptions.allSatisfy { $0.filingWindow == nil })
    }

    @Test("The linter asks for Virginia citizenship unless the letter states it")
    func residency() {
        #expect(messages(law.validate(draft())).contains { $0.hasPrefix("Virginia opens records only") })
        let stated = draft(body: "I am a citizen of Virginia. Copies of the 2025 purchasing card statements.")
        #expect(!messages(law.validate(stated)).contains { $0.hasPrefix("Virginia opens records only") })
    }

    @Test("The linter warns when the request would go without a name")
    func name() {
        #expect(messages(law.validate(draft(requester: ""))).contains("This request would go out without your name."))
        #expect(!messages(law.validate(draft())).contains("This request would go out without your name."))
    }

    @Test("A complete draft from a stated citizen raises nothing")
    func clean() {
        let clean = draft(body: "As a Virginia resident, I request copies of the 2025 purchasing card statements.")
        #expect(law.validate(clean).isEmpty)
    }
}

// MARK: - North Carolina

@Suite("North Carolina Public Records Law")
struct NorthCarolinaPRLTests {
    let law = NorthCarolinaPRL()

    @Test("No fixed deadline: no statutory due date is computed")
    func noDeadline() {
        #expect(law.responsePeriod == .noFixedDeadline)
        #expect(due(law, date(2026, 3, 2)) == nil)
    }

    @Test("2025 closures match the OSHR schedule")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (4, 18), (5, 26), (7, 4), (9, 1), (11, 11),
            (11, 27), (11, 28), (12, 24), (12, 25), (12, 26),
        ]))
    }

    @Test("2026 closures match the OSHR schedule: July 3 and Christmas on December 24, 25 and 28")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (4, 3), (5, 25), (7, 3), (9, 7), (11, 11),
            (11, 26), (11, 27), (12, 24), (12, 25), (12, 28),
        ]))
    }

    @Test("Juneteenth, Presidents Day and Election Day are not office closures")
    func notClosures() {
        let y2026 = holidayDates(law, 2026)
        #expect(!y2026.contains(date(2026, 6, 19)))
        #expect(!y2026.contains(date(2026, 2, 16)))
        #expect(!y2026.contains(date(2026, 11, 3)))
    }

    @Test("Appeal venues carry no invented filing window")
    func appeals() {
        #expect(law.appealOptions.map(\.id) == ["nc-mediation", "nc-civil-action"])
        #expect(law.appealOptions.allSatisfy { $0.filingWindow == nil })
    }

    @Test("Body-camera requests are flagged as outside the Public Records Law")
    func bodycam() {
        let issues = law.validate(draft(body: "Body-worn camera footage from the March 3, 2026 traffic stop."))
        #expect(messages(issues).contains("Law-enforcement recordings are outside the Public Records Law."))
        #expect(!messages(law.validate(draft())).contains("Law-enforcement recordings are outside the Public Records Law."))
    }

    @Test("No residency check: any person may request")
    func noResidency() {
        #expect(law.validate(draft()).isEmpty)
    }
}

// MARK: - South Carolina

@Suite("South Carolina FOIA")
struct SouthCarolinaFOIATests {
    let law = SouthCarolinaFOIA()

    @Test("2025 closures match § 53-5-10 and the Treasurer's calendar")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (5, 9), (5, 26), (7, 4), (9, 1), (11, 11),
            (11, 27), (11, 28), (12, 24), (12, 25), (12, 26),
        ]))
    }

    @Test("2026 closures match the Division of State HR: December 26 observed Monday the 28th")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (5, 11), (5, 25), (7, 3), (9, 7), (11, 11),
            (11, 26), (11, 27), (12, 24), (12, 25), (12, 28),
        ]))
    }

    @Test("Ten business days across Christmas and New Year's")
    func dueAcrossYearEnd() {
        #expect(due(law, date(2025, 12, 19)) == date(2026, 1, 8))
    }

    @Test("Records over 24 months old get 20 business days, no notice needed")
    @MainActor
    func oldRecordsTier() throws {
        let old = try #require(tier(law, "sc-records-over-24-months"))
        #expect(!old.requiresNoticeWithinOriginalWindow)
        #expect(engine().extensionDueDate(forSubmissionOn: date(2025, 12, 19), tier: old, lawID: law.id) == date(2026, 1, 23))
    }

    @Test("Circuit-court action within a year of the violation")
    @MainActor
    func appealWindow() throws {
        let court = try #require(law.appealOptions.first)
        #expect(court.filingWindow == .calendarDays(365))
        #expect(engine().appealFilingDeadline(deniedOn: date(2026, 3, 2), window: court.filingWindow, lawID: law.id) == date(2027, 3, 2))
    }

    @Test("An in-person request is flagged: only a written request starts the clock")
    func inPerson() {
        let message = "Only a written request starts the 10-business-day clock."
        #expect(messages(law.validate(draft(method: .inPerson))).contains(message))
        #expect(!messages(law.validate(draft())).contains(message))
    }

    @Test("Shared basics fire: no agency, no records, any-and-all, no dates")
    func basics() {
        let empty = law.validate(draft(body: "", agency: ""))
        #expect(empty.filter { $0.severity == .error }.count == 2)
        let broad = law.validate(draft(body: "Any and all emails about the budget."))
        #expect(messages(broad).contains { $0.contains("Any and all") })
        #expect(messages(broad).contains("No date range detected."))
    }
}
