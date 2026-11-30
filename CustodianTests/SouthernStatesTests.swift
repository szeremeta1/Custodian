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

/// Closures that fall on a weekday. Laws that don't move weekend holidays
/// (Texas, and Louisiana's agency-chosen substitutes) keep the Saturday or
/// Sunday date, which never affects the business-day count.
private func closures(_ law: some PublicRecordsLaw, _ year: Int) -> Set<Date> {
    holidayDates(law, year).filter { !calendar.isDateInWeekend($0) }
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

private let southernLaws: [any PublicRecordsLaw] = [
    AlabamaOpenRecordsLaw(), ArkansasFOIA(), FloridaPublicRecordsAct(), GeorgiaOpenRecordsAct(),
    KentuckyOpenRecordsAct(), LouisianaPublicRecordsLaw(), MississippiPublicRecordsAct(),
    NorthCarolinaPRL(), OklahomaOpenRecordsAct(), SouthCarolinaFOIA(), TennesseePublicRecordsAct(),
    TexasPublicInformationAct(), VirginiaFOIA(), WestVirginiaFOIA(),
]

private func messages(_ issues: [ValidationIssue]) -> [String] {
    issues.map(\.message)
}

private func draft(
    body: String = "Copies of the 2025 purchasing card statements for the Director's office.",
    agency: String = "Department of Example",
    requester: String = "Alex Example",
    method: SubmissionMethod? = .email,
    commercial: Bool = false
) -> RequestDraft {
    var draft = RequestDraft()
    draft.isCommercialUse = commercial
    draft.bodyText = body
    draft.agencyName = agency
    draft.requesterName = requester
    draft.submissionMethod = method
    return draft
}

// MARK: - Registry

@Suite("Southern state laws: registry")
struct SouthernRegistryTests {
    @Test("The standard registry resolves every Southern law, with unique ids and its own holiday region")
    func registered() {
        let registry = LawRegistry.standard()
        #expect(southernLaws.count == 14)
        for law in southernLaws {
            #expect(registry.law(id: law.id) != nil, "\(law.id)")
            #expect(law.jurisdiction.level == .state)
        }
        #expect(Set(registry.all.map { $0.id }).count == registry.all.count)
        // Region names key the holiday cache, so no other jurisdiction may
        // share one. (Laws listed twice, like Idaho's two clocks, share theirs.)
        for law in southernLaws {
            let sharing = registry.all.filter { $0.holidayProvider.regionName == law.holidayProvider.regionName }
            #expect(sharing.allSatisfy { $0.jurisdiction.code == law.jurisdiction.code }, "\(law.id)")
        }
    }

    @Test("Every catalog id is prefixed with its state and unique")
    func catalogIDs() {
        for law in southernLaws {
            let prefix = law.jurisdiction.code.dropFirst(3).lowercased() + "-"
            let ids = law.exemptionCatalog.map(\.id) + law.extensionTiers.map(\.id) + law.appealOptions.map(\.id)
            #expect(Set(ids).count == ids.count, "\(law.id)")
            for id in ids {
                #expect(id.hasPrefix(prefix), "\(id)")
            }
        }
    }

    @Test("Every official link is a valid https URL, none are dropped, and each law links its statute")
    func officialResources() {
        let expectedCounts: [String: Int] = [
            AlabamaOpenRecordsLaw.lawID: 2, ArkansasFOIA.lawID: 4, FloridaPublicRecordsAct.lawID: 5,
            GeorgiaOpenRecordsAct.lawID: 3, KentuckyOpenRecordsAct.lawID: 4, LouisianaPublicRecordsLaw.lawID: 4,
            MississippiPublicRecordsAct.lawID: 4, NorthCarolinaPRL.lawID: 3, OklahomaOpenRecordsAct.lawID: 4,
            SouthCarolinaFOIA.lawID: 2, TennesseePublicRecordsAct.lawID: 5, TexasPublicInformationAct.lawID: 4,
            VirginiaFOIA.lawID: 5, WestVirginiaFOIA.lawID: 3,
        ]
        for law in southernLaws {
            let resources = law.officialResources
            let prefix = law.jurisdiction.code.dropFirst(3).lowercased() + "-"
            #expect(resources.count == expectedCounts[law.id], "\(law.id)")
            #expect(resources.allSatisfy { $0.url.scheme == "https" && $0.url.host() != nil }, "\(law.id)")
            #expect(Set(resources.map(\.id)).count == resources.count, "\(law.id)")
            #expect(resources.allSatisfy { $0.id.hasPrefix(prefix) }, "\(law.id)")
            #expect(resources.contains { $0.kind == .statute }, "\(law.id)")
        }
    }

    @Test("Every law cites its statute and gives appeal guidance and practice notes")
    func contentPresent() {
        for law in southernLaws {
            #expect(!law.citation.isEmpty, "\(law.id)")
            #expect(!law.appealOptions.isEmpty, "\(law.id)")
            #expect(!law.appealGuidance.isEmpty, "\(law.id)")
            #expect(!law.practiceNotes.isEmpty, "\(law.id)")
            #expect(!law.exemptionCatalog.isEmpty, "\(law.id)")
            #expect(!law.submissionMethods.isEmpty, "\(law.id)")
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

// MARK: - Alabama

@Suite("Alabama Open Records Law")
struct AlabamaOpenRecordsLawTests {
    let law = AlabamaOpenRecordsLaw()

    @Test("2025 closures: § 1-3-8 holidays, Juneteenth and the Governor's November 28 and December 26")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (4, 28), (5, 26), (6, 2), (6, 19), (7, 4), (9, 1),
            (10, 13), (11, 11), (11, 27), (11, 28), (12, 25), (12, 26),
        ]))
    }

    @Test("2026 closures match the Retirement Systems of Alabama list")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (4, 27), (5, 25), (6, 1), (6, 19), (7, 3), (9, 7),
            (10, 12), (11, 11), (11, 26), (11, 27), (12, 25),
        ]))
    }

    @Test("Juneteenth is a holiday only from 2025; Mardi Gras is never statewide")
    func history() {
        #expect(!holidayDates(law, 2024).contains(date(2024, 6, 19)))
        #expect(!holidayDates(law, 2026).contains(date(2026, 2, 17)))
    }

    @Test("Ten calendar days to acknowledge; a last day on the Governor's December 26 rolls to Monday")
    func acknowledgment() {
        #expect(law.responsePeriod == .calendarDays(10))
        #expect(due(law, date(2025, 12, 16)) == date(2025, 12, 29))
    }

    @Test("The substantive response runs 15 business days from the requester's notice, past MLK Day")
    @MainActor
    func substantiveTier() throws {
        let substantive = try #require(tier(law, "al-substantive-response"))
        #expect(!substantive.requiresNoticeWithinOriginalWindow)
        let extended = engine().extensionDueDate(
            forSubmissionOn: date(2025, 12, 16), tier: substantive, lawID: law.id, noticeOn: date(2026, 1, 5)
        )
        #expect(extended == date(2026, 1, 27))
        #expect(tier(law, "al-time-intensive") != nil)
    }

    @Test("Residency reminder, and court records flagged as outside the 2024 procedures")
    func linter() {
        #expect(messages(law.validate(draft())).contains { $0.hasPrefix("Alabama gives the right of access") })
        let resident = draft(body: "I am an Alabama resident. Copies of the 2025 purchasing card statements.")
        #expect(law.validate(resident).isEmpty)
        let court = draft(body: "I am an Alabama resident. The 2025 docket of the circuit court clerk of court.")
        #expect(messages(law.validate(court)).contains("Judicial-branch offices aren't covered by the 2024 procedures."))
    }
}

// MARK: - Arkansas

@Suite("Arkansas FOIA")
struct ArkansasFOIATests {
    let law = ArkansasFOIA()

    @Test("2025 closures match the Secretary of State calendar, including Christmas Eve")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (5, 26), (7, 4), (9, 1), (11, 11), (11, 27), (12, 24), (12, 25),
        ]))
    }

    @Test("2026 closures under § 1-5-101: July 4 observed Friday, no day after Thanksgiving")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (5, 25), (7, 3), (9, 7), (11, 11), (11, 26), (12, 24), (12, 25),
        ]))
    }

    @Test("Three working days, skipping Christmas Eve and Christmas Day")
    func dueAcrossChristmas() {
        #expect(due(law, date(2025, 12, 22)) == date(2025, 12, 29))
    }

    @Test("A personnel-records AG opinion request is due the next business day")
    @MainActor
    func personnelOpinion() throws {
        let opinion = try #require(law.appealOptions.first { $0.id == "ar-ag-personnel-opinion" })
        #expect(engine().appealFilingDeadline(deniedOn: date(2025, 12, 23), window: opinion.filingWindow, lawID: law.id) == date(2025, 12, 26))
        #expect(law.appealOptions.first { $0.id == "ar-circuit-court" }?.filingWindow == nil)
    }

    @Test("Citizenship reminder and personnel-track info")
    func linter() {
        #expect(messages(law.validate(draft())).contains { $0.hasPrefix("Arkansas opens records only") })
        let citizen = draft(body: "I am an Arkansas citizen. Copies of the 2025 purchasing card statements.")
        #expect(law.validate(citizen).isEmpty)
        let personnel = draft(body: "I am an Arkansas citizen. The 2025 personnel file of the police chief.")
        #expect(messages(law.validate(personnel)).contains("Personnel and evaluation records follow a separate track."))
    }
}

// MARK: - Florida

@Suite("Florida Public Records Act")
struct FloridaPublicRecordsActTests {
    let law = FloridaPublicRecordsAct()

    @Test("No fixed deadline: no statutory due date is computed")
    func noDeadline() {
        #expect(law.responsePeriod == .noFixedDeadline)
        #expect(due(law, date(2026, 3, 2)) == nil)
    }

    @Test("2025 closures are the § 110.117 days; secondary-source extra closures are left out")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (5, 26), (7, 4), (9, 1), (11, 11), (11, 27), (11, 28), (12, 25),
        ]))
    }

    @Test("2026 closures add the Governor's announced days")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (5, 25), (7, 2), (7, 3), (7, 6), (9, 7), (11, 11),
            (11, 25), (11, 26), (11, 27), (12, 23), (12, 24), (12, 25), (12, 31),
        ]))
    }

    @Test("Appeal venues carry no invented filing window")
    func appeals() {
        #expect(law.appealOptions.map(\.id) == ["fl-ag-mediation", "fl-circuit-court"])
        #expect(law.appealOptions.allSatisfy { $0.filingWindow == nil })
    }

    @Test("The linter suggests asking for exemption citations unless the letter does")
    func exemptionPrompt() {
        let message = "Ask the custodian to cite any exemption."
        #expect(messages(law.validate(draft())).contains(message))
        let asks = draft(body: "Copies of the 2025 purchasing card statements. Please cite the statutory exemption for anything withheld.")
        #expect(law.validate(asks).isEmpty)
    }
}

// MARK: - Georgia

@Suite("Georgia Open Records Act")
struct GeorgiaOpenRecordsActTests {
    let law = GeorgiaOpenRecordsAct()

    @Test("2025 closures match georgia.gov: 13 days, Washington's Birthday on December 26")
    func holidays2025() {
        let expected = set(2025, [
            (1, 1), (1, 20), (4, 18), (5, 26), (6, 19), (7, 4), (9, 1), (10, 13),
            (11, 11), (11, 27), (11, 28), (12, 25), (12, 26),
        ])
        #expect(holidayDates(law, 2025) == expected)
        #expect(expected.count == 13)
    }

    @Test("2026 closures match georgia.gov: 13 days, Presidents' Day is a business day")
    func holidays2026() {
        let observed = holidayDates(law, 2026)
        #expect(observed == set(2026, [
            (1, 1), (1, 19), (4, 3), (5, 25), (6, 19), (7, 3), (9, 7), (10, 12),
            (11, 11), (11, 26), (11, 27), (12, 24), (12, 25),
        ]))
        #expect(!observed.contains(date(2026, 2, 16)))
    }

    @Test("Three business days across the 2026 Christmas closures")
    func dueAcrossChristmas() {
        #expect(due(law, date(2026, 12, 23)) == date(2026, 12, 30))
    }

    @Test("In-person requests and accident reports are flagged")
    func linter() {
        #expect(law.validate(draft()).isEmpty)
        #expect(messages(law.validate(draft(method: .inPerson))).contains("Only written requests can be enforced in court."))
        let crash = draft(body: "The crash report for the March 3, 2026 collision on Peachtree Street.")
        #expect(messages(law.validate(crash)).contains("Accident reports require a statement of need."))
    }
}

// MARK: - Kentucky

@Suite("Kentucky Open Records Act")
struct KentuckyOpenRecordsActTests {
    let law = KentuckyOpenRecordsAct()

    @Test("2025 closures match Personnel Memo 24-20; the Good Friday half day stays a business day")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (5, 26), (6, 19), (7, 4), (9, 1), (11, 11), (11, 27), (11, 28), (12, 25), (12, 26),
        ]))
    }

    @Test("2026 closures match Personnel Memo 25-18, including January 2 and December 31")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 2), (1, 19), (5, 25), (6, 19), (7, 3), (9, 7), (11, 11),
            (11, 26), (11, 27), (12, 24), (12, 25), (12, 31),
        ]))
    }

    @Test("Presidential election day closes offices only in presidential years")
    func electionDay() {
        #expect(holidayDates(law, 2024).contains(date(2024, 11, 5)))
        #expect(!holidayDates(law, 2026).contains(date(2026, 11, 3)))
        #expect(holidayDates(law, 2028).contains(date(2028, 11, 7)))
    }

    @Test("Five business days across Christmas 2025")
    func dueAcrossChristmas() {
        #expect(due(law, date(2025, 12, 22)) == date(2025, 12, 31))
    }

    @Test("Appeal from an AG decision is due in circuit court within 30 days")
    @MainActor
    func circuitAppeal() throws {
        let appeal = try #require(law.appealOptions.first { $0.id == "ky-circuit-court-appeal" })
        #expect(appeal.filingWindow == .calendarDays(30))
        #expect(engine().appealFilingDeadline(deniedOn: date(2026, 3, 2), window: appeal.filingWindow, lawID: law.id) == date(2026, 4, 1))
    }

    @Test("Residency, signature and commercial-use checks")
    func linter() {
        let resident = draft(body: "I am a Kentucky resident. Copies of the 2025 purchasing card statements.")
        #expect(law.validate(resident).isEmpty)
        #expect(messages(law.validate(draft())).contains { $0.hasPrefix("Kentucky opens records only") })
        let unsigned = law.validate(draft(body: resident.bodyText, requester: ""))
        #expect(unsigned.contains { $0.severity == .error && $0.message == "Kentucky requests must be signed with your printed name." })
        #expect(messages(law.validate(draft(body: resident.bodyText, commercial: true))).contains("Commercial use must be disclosed."))
    }
}

// MARK: - Louisiana

@Suite("Louisiana Public Records Law")
struct LouisianaPublicRecordsLawTests {
    let law = LouisianaPublicRecordsLaw()

    @Test("2025 closures: statutory holidays plus the Governor's proclamations")
    func holidays2025() {
        #expect(closures(law, 2025) == set(2025, [
            (1, 1), (1, 20), (3, 4), (4, 18), (5, 26), (6, 19), (7, 4), (9, 1), (11, 11),
            (11, 27), (11, 28), (12, 24), (12, 25), (12, 26), (12, 31),
        ]))
    }

    @Test("2026 closures: Lundi Gras, Mardi Gras, general election and proclaimed days")
    func holidays2026() {
        #expect(closures(law, 2026) == set(2026, [
            (1, 1), (1, 2), (1, 19), (2, 16), (2, 17), (4, 3), (5, 25), (6, 19), (9, 7),
            (11, 3), (11, 11), (11, 26), (11, 27), (12, 24), (12, 25), (12, 31),
        ]))
    }

    @Test("A Sunday New Year's, Independence Day or Christmas moves to Monday")
    func sundayRule() {
        #expect(holidayDates(law, 2023).contains(date(2023, 1, 2)))
        #expect(holidayDates(law, 2027).contains(date(2027, 7, 5)))
    }

    @Test("Three days across Lundi Gras and Mardi Gras")
    func dueAcrossCarnival() {
        #expect(due(law, date(2026, 2, 13)) == date(2026, 2, 20))
    }

    @Test("Day 5 is the outer limit for a written determination")
    @MainActor
    func determinationTier() throws {
        let determination = try #require(tier(law, "la-written-determination"))
        #expect(!determination.requiresNoticeWithinOriginalWindow)
        #expect(engine().extensionDueDate(forSubmissionOn: date(2026, 2, 13), tier: determination, lawID: law.id) == date(2026, 2, 24))
    }

    @Test("The residency reminder applies only to the Governor's office")
    func linter() {
        #expect(law.validate(draft()).isEmpty)
        let governor = draft(agency: "Office of the Governor")
        #expect(messages(law.validate(governor)).contains { $0.hasPrefix("Louisiana opens the Governor's office records") })
    }
}

// MARK: - Mississippi

@Suite("Mississippi Public Records Act")
struct MississippiPublicRecordsActTests {
    let law = MississippiPublicRecordsAct()

    @Test("2025 closures under § 3-3-7; the Governor's discretionary days are business days")
    func holidays2025() {
        let observed = holidayDates(law, 2025)
        #expect(observed == set(2025, [
            (1, 1), (1, 20), (2, 17), (4, 28), (5, 26), (7, 4), (9, 1), (11, 11), (11, 27), (12, 25),
        ]))
        #expect(!observed.contains(date(2025, 11, 28)))
    }

    @Test("2026 closures under § 3-3-7, with July 4 observed Friday")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (4, 27), (5, 25), (7, 3), (9, 7), (11, 11), (11, 26), (12, 25),
        ]))
    }

    @Test("Seven working days across Thanksgiving")
    func dueAcrossThanksgiving() {
        #expect(due(law, date(2025, 11, 24)) == date(2025, 12, 4))
    }

    @Test("A written explanation extends to 14 working days")
    @MainActor
    func explanationTier() throws {
        let explanation = try #require(tier(law, "ms-written-explanation"))
        #expect(engine().extensionDueDate(forSubmissionOn: date(2025, 11, 24), tier: explanation, lawID: law.id) == date(2025, 12, 15))
    }

    @Test("Procurement and in-person requests are flagged")
    func linter() {
        #expect(law.validate(draft()).isEmpty)
        let rfp = draft(body: "All proposals submitted in response to the 2026 request for proposals.")
        #expect(messages(law.validate(rfp)).contains("Procurement requests may be paused."))
        #expect(messages(law.validate(draft(method: .inPerson))).contains("Put the request in writing."))
    }
}

// MARK: - Oklahoma

@Suite("Oklahoma Open Records Act")
struct OklahomaOpenRecordsActTests {
    let law = OklahomaOpenRecordsAct()

    @Test("No fixed deadline: prompt, reasonable access")
    func noDeadline() {
        #expect(law.responsePeriod == .noFixedDeadline)
        #expect(due(law, date(2026, 3, 2)) == nil)
    }

    @Test("2025 closures match Executive Order 2024-15")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (5, 26), (7, 4), (9, 1), (11, 11), (11, 27), (11, 28), (12, 24), (12, 25),
        ]))
    }

    @Test("2026 closures match Executive Order 2025-14")
    func holidays2026() {
        #expect(holidayDates(law, 2026) == set(2026, [
            (1, 1), (1, 19), (2, 16), (5, 25), (7, 3), (9, 7), (11, 11), (11, 26), (11, 27), (12, 24), (12, 25),
        ]))
    }

    @Test("2027: Christmas on a Saturday closes Thursday and Friday; July 4 observed Monday")
    func holidays2027() {
        let observed = holidayDates(law, 2027)
        #expect(observed.isSuperset(of: set(2027, [(7, 5), (12, 23), (12, 24)])))
    }

    @Test("A Public Access Counselor complaint is due within 30 days of the denial")
    @MainActor
    func pacWindow() throws {
        let pac = try #require(law.appealOptions.first { $0.id == "ok-pac" })
        #expect(engine().appealFilingDeadline(deniedOn: date(2026, 3, 2), window: pac.filingWindow, lawID: law.id) == date(2026, 4, 1))
    }

    @Test("Commercial requests are warned about search fees")
    func linter() {
        #expect(law.validate(draft()).isEmpty)
        #expect(messages(law.validate(draft(commercial: true))).contains("Commercial requests can be charged search fees."))
    }
}

// MARK: - Tennessee

@Suite("Tennessee Public Records Act")
struct TennesseePublicRecordsActTests {
    let law = TennesseePublicRecordsAct()

    @Test("2025 closures under § 15-1-101 and § 4-4-105")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (4, 18), (5, 26), (6, 19), (7, 4), (9, 1), (11, 11), (11, 27), (11, 28), (12, 25),
        ]))
    }

    @Test("2026 closures match tn.gov, including the added days")
    func holidays2026() {
        let observed = holidayDates(law, 2026)
        #expect(observed == set(2026, [
            (1, 1), (1, 2), (1, 19), (2, 16), (4, 3), (5, 25), (6, 19), (7, 3), (9, 7),
            (11, 11), (11, 26), (11, 27), (12, 24), (12, 25), (12, 31),
        ]))
        #expect(!observed.contains(date(2026, 10, 12)))     // Columbus Day moved
        #expect(!observed.contains(date(2026, 11, 3)))      // election day, offices open
    }

    @Test("Seven business days across Christmas and New Year's 2026")
    func dueAcrossYearEnd() {
        #expect(due(law, date(2026, 12, 21)) == date(2027, 1, 5))
    }

    @Test("Citizenship reminder and inspect-or-copies prompt")
    func linter() {
        let citizen = draft(body: "I am a Tennessee citizen. Copies of the 2025 purchasing card statements.")
        #expect(law.validate(citizen).isEmpty)
        #expect(messages(law.validate(draft())).contains { $0.hasPrefix("Tennessee opens records only") })
        let vague = draft(body: "I am a Tennessee citizen. The 2025 purchasing card statements.")
        #expect(messages(law.validate(vague)).contains("Say whether you want to inspect the records, get copies, or both."))
    }
}

// MARK: - Texas

@Suite("Texas Public Information Act")
struct TexasPublicInformationActTests {
    let law = TexasPublicInformationAct()

    @Test("2025: every § 662.003 holiday on a weekday, skeleton-crew days included")
    func holidays2025() {
        #expect(closures(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (4, 21), (5, 26), (6, 19), (7, 4), (8, 27), (9, 1),
            (11, 11), (11, 27), (11, 28), (12, 24), (12, 25), (12, 26),
        ]))
    }

    @Test("2026: no substitute for July 4 or December 26 on a Saturday")
    func holidays2026() {
        let observed = closures(law, 2026)
        #expect(observed == set(2026, [
            (1, 1), (1, 19), (2, 16), (3, 2), (4, 21), (5, 25), (6, 19), (8, 27), (9, 7),
            (11, 11), (11, 26), (11, 27), (12, 24), (12, 25),
        ]))
        #expect(!observed.contains(date(2026, 7, 3)))
        #expect(!observed.contains(date(2026, 12, 28)))
    }

    @Test("Optional holidays are business days by default")
    func optionalHolidays() {
        #expect(!holidayDates(law, 2026).contains(date(2026, 4, 3)))    // Good Friday
        #expect(!holidayDates(law, 2026).contains(date(2026, 3, 31)))   // Cesar Chavez Day
    }

    @Test("Ten business days, skipping Texas Independence Day")
    func dueAcrossIndependenceDay() {
        #expect(due(law, date(2026, 2, 23)) == date(2026, 3, 10))
    }

    @Test("Ten business days across the three Christmas closures and New Year's")
    func dueAcrossChristmas() {
        #expect(due(law, date(2025, 12, 22)) == date(2026, 1, 9))
    }

    @Test("Appeal routes carry no invented filing window")
    func appeals() {
        #expect(law.appealOptions.map(\.id) == ["tx-ag-ruling", "tx-ag-complaint", "tx-prosecutor-complaint", "tx-mandamus"])
        #expect(law.appealOptions.allSatisfy { $0.filingWindow == nil })
    }

    @Test("Fax and in-person submissions are flagged")
    func linter() {
        #expect(law.validate(draft()).isEmpty)
        #expect(messages(law.validate(draft(method: .fax))).contains("Fax may not start the clock."))
        #expect(messages(law.validate(draft(method: .inPerson))).contains("Hand over a written request."))
    }
}

// MARK: - West Virginia

@Suite("West Virginia FOIA")
struct WestVirginiaFOIATests {
    let law = WestVirginiaFOIA()

    @Test("2025 closures: Division of Personnel list and the Governor's December 24 and 26")
    func holidays2025() {
        #expect(holidayDates(law, 2025) == set(2025, [
            (1, 1), (1, 20), (2, 17), (5, 26), (6, 20), (7, 4), (9, 1), (10, 13),
            (11, 11), (11, 27), (11, 28), (12, 24), (12, 25), (12, 26),
        ]))
    }

    @Test("2026 closures: primary and general election days, WV Day observed June 19")
    func holidays2026() {
        let observed = holidayDates(law, 2026)
        #expect(observed == set(2026, [
            (1, 1), (1, 2), (1, 19), (2, 16), (5, 12), (5, 25), (6, 19), (7, 3), (9, 7),
            (10, 12), (11, 3), (11, 11), (11, 26), (11, 27), (12, 25),
        ]))
        #expect(!observed.contains(date(2026, 12, 24)))     // half day counts as a business day
    }

    @Test("Five days across the 2026 primary election")
    func dueAcrossPrimary() {
        #expect(due(law, date(2026, 5, 8)) == date(2026, 5, 18))
    }

    @Test("Circuit court only, with no invented filing window")
    func appeals() {
        #expect(law.appealOptions.map(\.id) == ["wv-circuit-court"])
        #expect(law.appealOptions.first?.filingWindow == nil)
    }

    @Test("An in-person request is nudged into writing")
    func linter() {
        #expect(law.validate(draft()).isEmpty)
        #expect(messages(law.validate(draft(method: .inPerson))).contains("Put the request in writing."))
    }
}
