//
//  NortheastJurisdictionTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The eleven Northeast providers: each state's holiday calendar against
//  the dates its personnel office published, and every response deadline,
//  extension tier and appeal window counted across a state-specific
//  holiday. Expected dates come from Docs/Jurisdictions/<STATE>.md.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

/// Holidays observed on a weekday in `year`, as (month, day) pairs. A
/// Saturday holiday a state doesn't move (New York, Massachusetts) has no
/// effect on business-day counting, so weekends are left out.
private func weekdayHolidays(_ provider: some HolidayProvider, _ year: Int) -> [[Int]] {
    provider.holidays(observedIn: year, calendar: calendar)
        .map(\.date)
        .filter { (2...6).contains(calendar.component(.weekday, from: $0)) }
        .sorted()
        .map { [calendar.component(.month, from: $0), calendar.component(.day, from: $0)] }
}

private let northeastLaws: [any PublicRecordsLaw] = [
    ConnecticutFOIA(), DelawareFOIA(), DistrictOfColumbiaFOIA(), MaineFOAA(), MarylandPIA(),
    MassachusettsPRL(), NewHampshireRTK(), NewYorkFOIL(), PennsylvaniaRTKL(), RhodeIslandAPRA(), VermontPRA(),
]

@Suite("Northeast holiday calendars")
struct NortheastHolidayTests {

    @Test("2026 closures match each state's published calendar")
    func published2026() {
        let expected: [(String, RuleBasedHolidayProvider, [[Int]])] = [
            // DAS observance calendar 2026.
            ("CT", .connecticut, [[1, 1], [1, 19], [2, 12], [2, 16], [4, 3], [5, 25], [6, 19], [7, 3],
                                  [9, 7], [10, 12], [11, 11], [11, 26], [12, 25]]),
            // DHR 2026: Election Day and the day after Thanksgiving; no Presidents' Day.
            ("DE", .delaware, [[1, 1], [1, 19], [4, 3], [5, 25], [6, 19], [7, 3], [9, 7], [11, 3],
                               [11, 11], [11, 26], [11, 27], [12, 25]]),
            // DCHR I-2026-1, with Emancipation Day.
            ("DC", .districtOfColumbia, [[1, 1], [1, 19], [2, 16], [4, 16], [5, 25], [6, 19], [7, 3],
                                          [9, 7], [10, 12], [11, 11], [11, 26], [12, 25]]),
            // Saturday July 4 is not moved.
            ("MA", .massachusetts, [[1, 1], [1, 19], [2, 16], [4, 20], [5, 25], [6, 19], [9, 7],
                                     [10, 12], [11, 11], [11, 26], [12, 25]]),
            // DBM 2026: Election Day and American Indian Heritage Day.
            ("MD", .maryland, [[1, 1], [1, 19], [2, 16], [5, 25], [6, 19], [7, 3], [9, 7], [10, 12],
                               [11, 3], [11, 11], [11, 26], [11, 27], [12, 25]]),
            ("ME", .maine, [[1, 1], [1, 19], [2, 16], [4, 20], [5, 25], [6, 19], [7, 3], [9, 7],
                            [10, 12], [11, 11], [11, 26], [11, 27], [12, 25]]),
            // No Juneteenth, Columbus Day or Election Day.
            ("NH", .newHampshire, [[1, 1], [1, 19], [2, 16], [5, 25], [7, 3], [9, 7], [11, 11],
                                   [11, 26], [11, 27], [12, 25]]),
            // GCL § 24: Lincoln's Birthday and Election Day; Saturday July 4 not moved.
            ("NY", .newYork, [[1, 1], [1, 19], [2, 12], [2, 16], [5, 25], [6, 19], [9, 7], [10, 12],
                              [11, 3], [11, 11], [11, 26], [12, 25]]),
            // OA Administrative Circular 25-13.
            ("PA", .pennsylvania, [[1, 1], [1, 19], [2, 16], [5, 25], [6, 19], [7, 3], [9, 7], [10, 12],
                                   [11, 11], [11, 26], [11, 27], [12, 25]]),
            // Judiciary list: Saturday July 4 moves to Monday; Victory Day.
            ("RI", .rhodeIsland, [[1, 1], [1, 19], [5, 25], [6, 19], [7, 6], [8, 10], [9, 7], [10, 12],
                                  [11, 3], [11, 11], [11, 26], [12, 25]]),
            // Town Meeting Day; Bennington Battle Day (Sunday) on Monday.
            ("VT", .vermont, [[1, 1], [1, 19], [2, 16], [3, 3], [5, 25], [7, 3], [8, 17], [9, 7],
                              [11, 11], [11, 26], [11, 27], [12, 25]]),
        ]
        for (state, provider, dates) in expected {
            #expect(weekdayHolidays(provider, 2026) == dates, "\(state)")
        }
    }

    @Test("2027 closures match the published calendars, through December 30")
    func published2027() {
        // New Year's Day 2028 (a Saturday) is observed December 31, 2027,
        // which the 2027 calendars don't list yet.
        let expected: [(String, RuleBasedHolidayProvider, [[Int]])] = [
            ("CT", .connecticut, [[1, 1], [1, 18], [2, 12], [2, 15], [3, 26], [5, 31], [6, 18], [7, 5],
                                  [9, 6], [10, 11], [11, 11], [11, 25], [12, 24]]),
            ("DE", .delaware, [[1, 1], [1, 18], [3, 26], [5, 31], [6, 18], [7, 5], [9, 6], [11, 11],
                               [11, 25], [11, 26], [12, 24]]),
            ("PA", .pennsylvania, [[1, 1], [1, 18], [2, 15], [5, 31], [6, 18], [7, 5], [9, 6], [10, 11],
                                   [11, 11], [11, 25], [11, 26], [12, 24]]),
        ]
        for (state, provider, dates) in expected {
            #expect(weekdayHolidays(provider, 2027).filter { $0 != [12, 31] } == dates, "\(state)")
        }
    }

    @Test("Inauguration Day closes the District every fourth year only")
    func inaugurationDay() {
        func observed(_ year: Int) -> [Date] {
            RuleBasedHolidayProvider.districtOfColumbia.holidays(observedIn: year, calendar: calendar).map(\.date)
        }
        // Thursday January 20, 2033 is an inauguration; 2027 isn't.
        #expect(observed(2033).contains(date(2033, 1, 20)))
        #expect(!observed(2027).contains(date(2027, 1, 20)))
    }

    @Test("Every calendar has its own region name")
    func uniqueRegionNames() {
        let names = northeastLaws.map(\.holidayProvider.regionName)
            + [NewJerseyHolidayProvider().regionName, FederalHolidayProvider().regionName]
        #expect(Set(names).count == names.count)
    }
}

@Suite("Northeast deadlines")
@MainActor
struct NortheastDeadlineTests {
    let engine = DeadlineEngine(lawRegistry: LawRegistry.standard(), calendar: calendar)

    private func due(_ lawID: String, _ submitted: Date) -> Date? {
        engine.statutoryDueDate(forSubmissionOn: submitted, lawID: lawID)
    }

    private func tier(_ law: some PublicRecordsLaw, _ id: String) -> ExtensionTier {
        law.extensionTiers.first { $0.id == id }!
    }

    private func venue(_ law: some PublicRecordsLaw, _ id: String) -> AppealVenue {
        law.appealOptions.first { $0.id == id }!
    }

    @Test("The registry resolves every Northeast law")
    func registry() {
        let registry = LawRegistry.standard()
        for law in northeastLaws {
            #expect(registry.law(id: law.id)?.displayName == law.displayName)
        }
        #expect(Set(registry.all.map(\.id)).count == registry.all.count)
    }

    @Test("Connecticut: 4 business days, skipping Lincoln Day and Washington's Birthday")
    func connecticut() {
        // Wednesday Feb 11, 2026: Thu 12 (Lincoln) and Mon 16 are closed.
        #expect(due(ConnecticutFOIA.lawID, date(2026, 2, 11)) == date(2026, 2, 19))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 2, 11), tier: tier(ConnecticutFOIA(), "ct-employee-notice"),
            lawID: ConnecticutFOIA.lawID
        ) == date(2026, 2, 27))
        // 30 days from June 3 is Friday July 3, Independence Day observed.
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 3), window: venue(ConnecticutFOIA(), "ct-foic").filingWindow,
            lawID: ConnecticutFOIA.lawID
        ) == date(2026, 7, 6))
    }

    @Test("New York: 5 business days; Saturday holidays aren't moved to Friday")
    func newYork() {
        #expect(due(NewYorkFOIL.lawID, date(2026, 2, 11)) == date(2026, 2, 20))
        // Friday July 3, 2026 is a business day in New York.
        #expect(due(NewYorkFOIL.lawID, date(2026, 7, 1)) == date(2026, 7, 8))
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 3), window: venue(NewYorkFOIL(), "ny-agency-appeal").filingWindow,
            lawID: NewYorkFOIL.lawID
        ) == date(2026, 7, 3))
    }

    @Test("New York: the acknowledgment date runs 20 business days from the acknowledgment")
    func newYorkAcknowledgment() {
        // Acknowledged Monday Nov 2, 2026: skips Election Day, Veterans Day
        // and Thanksgiving (but not the Friday after).
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 10, 26), tier: tier(NewYorkFOIL(), "ny-acknowledgment"),
            lawID: NewYorkFOIL.lawID, noticeOn: date(2026, 11, 2)
        ) == date(2026, 12, 3))
    }

    @Test("Pennsylvania: 5 business days, 30 calendar days more, 15 business days to appeal")
    func pennsylvania() {
        #expect(due(PennsylvaniaRTKL.lawID, date(2026, 7, 1)) == date(2026, 7, 9))
        // July 9 plus 30 is Saturday August 8, so Monday August 10.
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 7, 1), tier: tier(PennsylvaniaRTKL(), "pa-thirty-day"),
            lawID: PennsylvaniaRTKL.lawID
        ) == date(2026, 8, 10))
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 7, 1), window: venue(PennsylvaniaRTKL(), "pa-oor").filingWindow,
            lawID: PennsylvaniaRTKL.lawID
        ) == date(2026, 7, 23))
    }

    @Test("Maryland: 30 calendar days, past a Friday holiday; 30 more with consent")
    func maryland() {
        #expect(due(MarylandPIA.lawID, date(2026, 6, 1)) == date(2026, 7, 1))
        // Day 30 is Friday July 3, Independence Day observed.
        #expect(due(MarylandPIA.lawID, date(2026, 6, 3)) == date(2026, 7, 6))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 6, 1), tier: tier(MarylandPIA(), "md-consent"), lawID: MarylandPIA.lawID
        ) == date(2026, 7, 31))
    }

    @Test("Massachusetts: 10 business days skipping Patriots' Day; 90 days to petition")
    func massachusetts() {
        #expect(due(MassachusettsPRL.lawID, date(2026, 4, 13)) == date(2026, 4, 28))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 4, 13), tier: tier(MassachusettsPRL(), "ma-agency-timeframe"),
            lawID: MassachusettsPRL.lawID
        ) == date(2026, 5, 5))
        // 90 days from June 1 is Sunday August 30.
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 6, 1), window: venue(MassachusettsPRL(), "ma-supervisor").filingWindow,
            lawID: MassachusettsPRL.lawID
        ) == date(2026, 8, 31))
    }

    @Test("Rhode Island: 10 business days skipping Victory Day; good cause to 30")
    func rhodeIsland() {
        #expect(due(RhodeIslandAPRA.lawID, date(2026, 8, 3)) == date(2026, 8, 18))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 8, 3), tier: tier(RhodeIslandAPRA(), "ri-good-cause"),
            lawID: RhodeIslandAPRA.lawID
        ) == date(2026, 9, 16))
    }

    @Test("District of Columbia: 15 business days skipping Emancipation Day; 10 more if unusual")
    func districtOfColumbia() {
        // Good Friday is a business day in the District.
        #expect(due(DistrictOfColumbiaFOIA.lawID, date(2026, 4, 1)) == date(2026, 4, 23))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 4, 1), tier: tier(DistrictOfColumbiaFOIA(), "dc-unusual"),
            lawID: DistrictOfColumbiaFOIA.lawID
        ) == date(2026, 5, 7))
    }

    @Test("Delaware: 15 business days skipping Good Friday; 60 days to petition")
    func delaware() {
        #expect(due(DelawareFOIA.lawID, date(2026, 3, 25)) == date(2026, 4, 16))
        // 60 days from Sept 1 is Saturday Oct 31.
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 9, 1), window: venue(DelawareFOIA(), "de-attorney-general").filingWindow,
            lawID: DelawareFOIA.lawID
        ) == date(2026, 11, 2))
    }

    @Test("Maine: 5 business days skipping Patriot's Day; 30 days to appeal")
    func maine() {
        #expect(due(MaineFOAA.lawID, date(2026, 4, 15)) == date(2026, 4, 23))
        #expect(engine.appealFilingDeadline(
            deniedOn: date(2026, 10, 1), window: venue(MaineFOAA(), "me-superior-court").filingWindow,
            lawID: MaineFOAA.lawID
        ) == date(2026, 11, 2))
    }

    @Test("New Hampshire: 5 business days skipping Thanksgiving and the day after")
    func newHampshire() {
        #expect(due(NewHampshireRTK.lawID, date(2026, 11, 25)) == date(2026, 12, 4))
    }

    @Test("Vermont: 3 business days skipping Town Meeting Day; 10 if unusual")
    func vermont() {
        #expect(due(VermontPRA.lawID, date(2026, 2, 27)) == date(2026, 3, 5))
        #expect(engine.extensionDueDate(
            forSubmissionOn: date(2026, 2, 27), tier: tier(VermontPRA(), "vt-unusual"), lawID: VermontPRA.lawID
        ) == date(2026, 3, 16))
    }
}

@Suite("Northeast providers")
struct NortheastProviderTests {

    @Test("Every official link is a valid https URL, and none are dropped")
    func officialResources() {
        let expectedCounts: [String: Int] = [
            ConnecticutFOIA.lawID: 5, DelawareFOIA.lawID: 5, DistrictOfColumbiaFOIA.lawID: 5,
            MaineFOAA.lawID: 4, MarylandPIA.lawID: 5, MassachusettsPRL.lawID: 5,
            NewHampshireRTK.lawID: 4, NewYorkFOIL.lawID: 7, PennsylvaniaRTKL.lawID: 5,
            RhodeIslandAPRA.lawID: 4, VermontPRA.lawID: 4,
        ]
        for law in northeastLaws {
            let resources = law.officialResources
            #expect(resources.count == expectedCounts[law.id], "\(law.id)")
            #expect(resources.allSatisfy { $0.url.scheme == "https" && $0.url.host() != nil }, "\(law.id)")
            #expect(Set(resources.map(\.id)).count == resources.count, "\(law.id)")
        }
    }

    @Test("A link without https is rejected")
    func resourceRequiresHTTPS() {
        #expect(LawResource(id: "x", title: "X", link: "http://example.org", kind: .guidance) == nil)
        #expect(LawResource(id: "x", title: "X", link: "https://example.org", kind: .guidance) != nil)
    }

    @Test("Venue, tier and exemption ids are unique within each law and carry its prefix")
    func identifiers() {
        for law in northeastLaws {
            let prefix = String(law.jurisdiction.code.dropFirst(3)).lowercased() + "-"
            let ids = law.appealOptions.map(\.id) + law.extensionTiers.map(\.id) + law.exemptionCatalog.map(\.id)
            #expect(Set(ids).count == ids.count, "\(law.id)")
            #expect(ids.allSatisfy { $0.hasPrefix(prefix) }, "\(law.id)")
            #expect(law.appealOptions.count >= 2, "\(law.id)")
        }
    }

    private func draft(
        body: String = "Purchase orders for road salt issued in 2025.",
        agency: String = "Department of Transportation",
        name: String = "Pat Requester",
        method: SubmissionMethod? = .email
    ) -> RequestDraft {
        var draft = RequestDraft()
        draft.title = "Road salt"
        draft.bodyText = body
        draft.agencyName = agency
        draft.requesterName = name
        draft.submissionMethod = method
        return draft
    }

    @Test("A complete, specific written request passes every Northeast linter")
    func cleanDraft() {
        for law in northeastLaws {
            #expect(law.validate(draft()).isEmpty, "\(law.id)")
        }
    }

    @Test("Shared checks: missing agency and body are errors; any-and-all warns")
    func sharedChecks() {
        for law in northeastLaws {
            let empty = law.validate(draft(body: "", agency: ""))
            #expect(empty.filter { $0.severity == .error }.count == 2, "\(law.id)")
            let broad = law.validate(draft(body: "Any and all emails from 2025."))
            #expect(broad.contains { $0.severity == .warning && $0.message.contains("Any and all") }, "\(law.id)")
        }
    }

    @Test("State-specific checks fire only where the statute calls for them")
    func stateChecks() {
        let anonymous = draft(name: "")
        #expect(PennsylvaniaRTKL().validate(anonymous).contains { $0.severity == .warning })
        #expect(DelawareFOIA().validate(anonymous).contains { $0.severity == .warning })
        #expect(NewYorkFOIL().validate(anonymous).isEmpty)

        let inPerson = draft(method: .inPerson)
        #expect(!MassachusettsPRL().validate(inPerson).isEmpty)
        #expect(!PennsylvaniaRTKL().validate(inPerson).isEmpty)
        #expect(!NewYorkFOIL().validate(inPerson).isEmpty)
        #expect(!ConnecticutFOIA().validate(inPerson).isEmpty)
        #expect(MarylandPIA().validate(inPerson).isEmpty)

        let bodyCam = draft(body: "Body-worn camera footage from 2026-03-01.", agency: "Department of Public Works")
        #expect(DistrictOfColumbiaFOIA().validate(bodyCam).contains { $0.message.contains("Metropolitan Police") })
        let toMPD = draft(body: "Body-worn camera footage from 2026-03-01.", agency: "Metropolitan Police Department")
        #expect(DistrictOfColumbiaFOIA().validate(toMPD).isEmpty)
    }
}
