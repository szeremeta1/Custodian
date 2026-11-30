//
//  MidwestStatesTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The twelve Midwest state providers (IL, IN, IA, KS, MI, MN, MO, NE, ND,
//  OH, SD, WI): holiday calendars, response deadlines, extension tiers,
//  appeal windows and draft checks. Expected dates come from each state's
//  statute or official holiday schedule as summarized in
//  Docs/Jurisdictions/<ST>.md.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private func days(_ provider: RuleBasedHolidayProvider, _ year: Int) -> [Date] {
    provider.holidays(observedIn: year, calendar: calendar).map(\.date)
}

private func contains(_ provider: RuleBasedHolidayProvider, _ day: Date) -> Bool {
    days(provider, calendar.component(.year, from: day)).contains(day)
}

private let midwestLawIDs = [
    IllinoisFOIA.lawID, IndianaAPRA.lawID, IowaOpenRecords.lawID, KansasKORA.lawID,
    MichiganFOIA.lawID, MinnesotaDataPractices.publicDataLawID, MinnesotaDataPractices.dataSubjectLawID,
    MissouriSunshineLaw.lawID, NebraskaPublicRecords.lawID, NorthDakotaOpenRecords.lawID,
    OhioPublicRecordsAct.lawID, SouthDakotaOpenRecords.lawID, WisconsinPublicRecordsLaw.lawID,
]

private let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

private func law(_ id: String) -> any PublicRecordsLaw {
    LawRegistry.standard().law(id: id)!
}

private func due(_ lawID: String, _ submitted: Date) -> Date? {
    engine.statutoryDueDate(forSubmissionOn: submitted, lawID: lawID)
}

private func extended(_ lawID: String, _ tierID: String, _ submitted: Date) -> Date? {
    let tier = law(lawID).extensionTiers.first { $0.id == tierID }!
    return engine.extensionDueDate(forSubmissionOn: submitted, tier: tier, lawID: lawID)
}

private func appealBy(_ lawID: String, _ venueID: String, deniedOn: Date) -> Date? {
    let venue = law(lawID).appealOptions.first { $0.id == venueID }!
    return engine.appealFilingDeadline(deniedOn: deniedOn, window: venue.filingWindow, lawID: lawID)
}

// MARK: - Registry

@Suite("Midwest states: registry")
struct MidwestRegistryTests {
    @Test("Every Midwest law resolves from the standard registry")
    func resolves() {
        let registry = LawRegistry.standard()
        for id in midwestLawIDs {
            #expect(registry.law(id: id)?.id == id, "\(id) is not registered")
        }
    }

    @Test("Law ids are unique across the whole registry")
    func uniqueIDs() {
        let ids = LawRegistry.standard().all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("Each Midwest state has one holiday calendar, with a region name no other state uses")
    func uniqueRegions() {
        let all = LawRegistry.standard().all
        let midwest = all.filter { midwestLawIDs.contains($0.id) }
        let byState = Dictionary(grouping: midwest, by: \.jurisdiction.code)
        #expect(byState.count == 12)
        var regions: [String] = []
        for (_, group) in byState {
            let names = Set(group.map(\.holidayProvider.regionName))
            #expect(names.count == 1)
            regions += names
        }
        #expect(Set(regions).count == byState.count)
        let others = Set(all.filter { !midwestLawIDs.contains($0.id) }.map(\.holidayProvider.regionName))
        #expect(others.isDisjoint(with: regions))
    }

    @Test("Tier, venue, form and exemption ids are unique within each law")
    func uniqueChildIDs() {
        for id in midwestLawIDs {
            let provider = law(id)
            for ids in [provider.extensionTiers.map(\.id), provider.appealOptions.map(\.id),
                        provider.forms.map(\.id), provider.exemptionCatalog.map(\.id)] {
                #expect(Set(ids).count == ids.count, "\(id) repeats a child id")
            }
            #expect(!provider.appealOptions.isEmpty)
            #expect(!provider.exemptionCatalog.isEmpty)
        }
    }

    @Test("Laws without a fixed deadline give no due date")
    func noFixedDeadline() {
        for id in [NorthDakotaOpenRecords.lawID, OhioPublicRecordsAct.lawID,
                   WisconsinPublicRecordsLaw.lawID, IowaOpenRecords.lawID,
                   MinnesotaDataPractices.publicDataLawID] {
            #expect(law(id).responsePeriod == .noFixedDeadline)
            #expect(due(id, date(2026, 6, 1)) == nil)
        }
    }
}

// MARK: - Holiday calendars

@Suite("Midwest states: holiday calendars")
struct MidwestHolidayTests {
    @Test("Michigan 2026 matches the Civil Service Commission schedule")
    func michigan2026() {
        #expect(days(RuleBasedHolidayProvider.michigan, 2026) == [
            date(2026, 1, 1), date(2026, 1, 19), date(2026, 2, 16), date(2026, 5, 25),
            date(2026, 6, 19), date(2026, 7, 3), date(2026, 9, 7), date(2026, 11, 3),
            date(2026, 11, 11), date(2026, 11, 26), date(2026, 11, 27), date(2026, 12, 24),
            date(2026, 12, 25), date(2026, 12, 31),
        ])
    }

    @Test("Michigan eves move back when they or the holiday fall at the end of the week")
    func michiganEves() {
        let mi = RuleBasedHolidayProvider.michigan
        // 2027: the eves fall on Fridays and the holidays on Saturdays.
        let december2027 = days(mi, 2027).filter { calendar.component(.month, from: $0) == 12 }
        #expect(december2027 == [date(2027, 12, 23), date(2027, 12, 24), date(2027, 12, 30), date(2027, 12, 31)])
        // 2027 is odd: no general election holiday.
        #expect(!contains(mi, date(2027, 11, 2)))
        // 2028: the eves fall on Sundays and move to the Friday before.
        let december2028 = days(mi, 2028).filter { calendar.component(.month, from: $0) == 12 }
        #expect(december2028 == [date(2028, 12, 22), date(2028, 12, 25), date(2028, 12, 29)])
    }

    @Test("Indiana 2026 and 2027 match the State Personnel Department schedules")
    func indiana() {
        #expect(days(RuleBasedHolidayProvider.indiana, 2026) == [
            date(2026, 1, 1), date(2026, 1, 19), date(2026, 4, 3), date(2026, 5, 5),
            date(2026, 5, 25), date(2026, 7, 3), date(2026, 9, 7), date(2026, 10, 12),
            date(2026, 11, 3), date(2026, 11, 11), date(2026, 11, 26), date(2026, 11, 27),
            date(2026, 12, 24), date(2026, 12, 25),
        ])
        #expect(days(RuleBasedHolidayProvider.indiana, 2027) == [
            date(2027, 1, 1), date(2027, 1, 18), date(2027, 3, 26), date(2027, 5, 4),
            date(2027, 5, 31), date(2027, 7, 5), date(2027, 9, 6), date(2027, 10, 11),
            date(2027, 11, 2), date(2027, 11, 11), date(2027, 11, 25), date(2027, 11, 26),
            date(2027, 12, 23), date(2027, 12, 24), date(2027, 12, 31),
        ])
        // Outside the published schedules, the statutory dates apply.
        #expect(contains(RuleBasedHolidayProvider.indiana, date(2025, 2, 12)))
        #expect(contains(RuleBasedHolidayProvider.indiana, date(2028, 2, 21)))
    }

    @Test("Wisconsin closes on Monday for a Sunday holiday but not on Friday for a Saturday one")
    func wisconsin() {
        let wi = RuleBasedHolidayProvider.wisconsin
        #expect(!contains(wi, date(2026, 7, 3)))
        #expect(contains(wi, date(2027, 7, 5)))
        for day in [date(2026, 12, 24), date(2026, 12, 31), date(2026, 1, 19), date(2026, 11, 26)] {
            #expect(contains(wi, day))
        }
        for day in [date(2026, 2, 16), date(2026, 6, 19), date(2026, 10, 12), date(2026, 11, 11), date(2026, 11, 27)] {
            #expect(!contains(wi, day))
        }
    }

    @Test("Kansas counts every Congress-designated holiday plus the governor's 2026 closures")
    func kansas() {
        let ks = RuleBasedHolidayProvider.kansas
        for day in [date(2026, 2, 16), date(2026, 6, 19), date(2026, 7, 3), date(2026, 10, 12),
                    date(2026, 11, 11), date(2026, 11, 27), date(2026, 12, 24), date(2026, 12, 25)] {
            #expect(contains(ks, day))
        }
        // Governor's closures are designated year by year; none is assumed for 2027.
        #expect(!contains(ks, date(2027, 11, 26)))
        #expect(!contains(ks, date(2020, 6, 19)))
    }

    @Test("State-specific holidays")
    func stateSpecific() {
        // Missouri: Lincoln's Birthday and Truman Day; a Saturday Truman Day moves to Friday.
        #expect(contains(.missouri, date(2026, 2, 12)))
        #expect(contains(.missouri, date(2026, 5, 8)))
        #expect(contains(.missouri, date(2027, 5, 7)))
        #expect(!contains(.missouri, date(2026, 11, 27)))
        // Nebraska: Arbor Day is the last Friday in April.
        #expect(contains(.nebraska, date(2026, 4, 24)))
        #expect(contains(.nebraska, date(2026, 11, 27)))
        // North Dakota: Good Friday, but no Juneteenth or Columbus Day.
        #expect(contains(.northDakota, date(2026, 4, 3)))
        #expect(!contains(.northDakota, date(2026, 6, 19)))
        #expect(!contains(.northDakota, date(2026, 10, 12)))
        // South Dakota: Native Americans' Day; Juneteenth from 2023.
        #expect(contains(.southDakota, date(2026, 10, 12)))
        #expect(contains(.southDakota, date(2026, 6, 19)))
        #expect(!contains(.southDakota, date(2022, 6, 20)))
        // Illinois: Lincoln's Birthday, election day in even years, day after Thanksgiving.
        #expect(contains(.illinois, date(2026, 2, 12)))
        #expect(contains(.illinois, date(2026, 11, 3)))
        #expect(!contains(.illinois, date(2027, 11, 2)))
        #expect(contains(.illinois, date(2026, 11, 27)))
        // Iowa: no Presidents Day, Juneteenth or Columbus Day.
        #expect(contains(.iowa, date(2026, 11, 27)))
        for day in [date(2026, 2, 16), date(2026, 6, 19), date(2026, 10, 12)] {
            #expect(!contains(.iowa, day))
        }
        // Minnesota: Friday after Thanksgiving, but offices open on Indigenous Peoples Day.
        #expect(contains(.minnesota, date(2026, 11, 27)))
        #expect(!contains(.minnesota, date(2026, 10, 12)))
        #expect(contains(.minnesota, date(2026, 6, 19)))
        // Ohio: Columbus Day and Juneteenth, but not the day after Thanksgiving.
        #expect(contains(.ohio, date(2026, 10, 12)))
        #expect(contains(.ohio, date(2026, 6, 19)))
        #expect(!contains(.ohio, date(2026, 11, 27)))
    }
}

// MARK: - Response deadlines

@Suite("Midwest states: response deadlines")
struct MidwestDeadlineTests {
    @Test("Kansas: three business days skip Thanksgiving week and Presidents Day")
    func kansas() {
        #expect(due(KansasKORA.lawID, date(2026, 11, 25)) == date(2026, 12, 2))
        #expect(due(KansasKORA.lawID, date(2026, 2, 13)) == date(2026, 2, 19))
    }

    @Test("Michigan: five business days, plus one 10-business-day extension from the deadline")
    func michigan() {
        #expect(due(MichiganFOIA.lawID, date(2026, 12, 21)) == date(2026, 12, 30))
        #expect(extended(MichiganFOIA.lawID, "mi-ten-day", date(2026, 12, 21)) == date(2027, 1, 15))
    }

    @Test("Minnesota: data subjects get ten business days")
    func minnesota() {
        #expect(due(MinnesotaDataPractices.dataSubjectLawID, date(2026, 11, 23)) == date(2026, 12, 9))
    }

    @Test("Missouri: three business days skip Truman Day")
    func missouri() {
        #expect(due(MissouriSunshineLaw.lawID, date(2026, 5, 7)) == date(2026, 5, 13))
    }

    @Test("Nebraska: four business days skip Arbor Day")
    func nebraska() {
        #expect(due(NebraskaPublicRecords.lawID, date(2026, 4, 23)) == date(2026, 4, 30))
    }

    @Test("South Dakota: ten business days skip Native Americans' Day")
    func southDakota() {
        #expect(due(SouthDakotaOpenRecords.lawID, date(2026, 10, 1)) == date(2026, 10, 16))
    }

    @Test("Illinois: five business days skip election day; extensions from the deadline or the request")
    func illinois() {
        let submitted = date(2026, 10, 30)
        #expect(due(IllinoisFOIA.lawID, submitted) == date(2026, 11, 9))
        #expect(extended(IllinoisFOIA.lawID, "il-five-day", submitted) == date(2026, 11, 17))
        #expect(extended(IllinoisFOIA.lawID, "il-commercial", submitted) == date(2026, 12, 4))
        #expect(extended(IllinoisFOIA.lawID, "il-recurrent", submitted) == date(2026, 12, 4))
    }

    @Test("Indiana: seven calendar days, moved off a closed day")
    func indiana() {
        #expect(due(IndianaAPRA.lawID, date(2026, 3, 2)) == date(2026, 3, 9))
        // Nov 27, 2026 is Lincoln's Birthday as observed by state offices.
        #expect(due(IndianaAPRA.lawID, date(2026, 11, 20)) == date(2026, 11, 30))
    }
}

// MARK: - Appeal windows

@Suite("Midwest states: appeal windows")
struct MidwestAppealTests {
    @Test("Calendar-day windows run to the next business day")
    func windows() {
        // Michigan: 180 days lands on Saturday, July 4, 2026.
        #expect(appealBy(MichiganFOIA.lawID, "mi-court", deniedOn: date(2026, 1, 5)) == date(2026, 7, 6))
        // Michigan fee challenge: 45 days lands on New Year's Eve, then New Year's Day.
        #expect(appealBy(MichiganFOIA.lawID, "mi-fee-court", deniedOn: date(2026, 11, 16)) == date(2027, 1, 4))
        // Illinois PAC, Indiana PAC and Iowa IPIB land on Thanksgiving.
        #expect(appealBy(IllinoisFOIA.lawID, "il-pac", deniedOn: date(2026, 9, 27)) == date(2026, 11, 30))
        #expect(appealBy(IndianaAPRA.lawID, "in-pac-complaint", deniedOn: date(2026, 10, 27)) == date(2026, 11, 30))
        #expect(appealBy(IowaOpenRecords.lawID, "ia-ipib", deniedOn: date(2026, 9, 27)) == date(2026, 11, 30))
        // North Dakota: 30 days lands on a Sunday.
        #expect(appealBy(NorthDakotaOpenRecords.lawID, "nd-ag-opinion", deniedOn: date(2026, 10, 2)) == date(2026, 11, 2))
        #expect(appealBy(NorthDakotaOpenRecords.lawID, "nd-civil-action", deniedOn: date(2026, 10, 2)) == date(2026, 12, 1))
        // South Dakota: 90 days lands on Native Americans' Day.
        #expect(appealBy(SouthDakotaOpenRecords.lawID, "sd-ohe-review", deniedOn: date(2026, 7, 14)) == date(2026, 10, 13))
        #expect(appealBy(SouthDakotaOpenRecords.lawID, "sd-circuit-court", deniedOn: date(2026, 7, 14)) == date(2026, 10, 13))
        // Missouri: one year lands on Truman Day.
        #expect(appealBy(MissouriSunshineLaw.lawID, "mo-circuit-court", deniedOn: date(2025, 5, 8)) == date(2026, 5, 11))
        // Minnesota OAH: 730 days lands on a Saturday.
        #expect(appealBy(MinnesotaDataPractices.publicDataLawID, "mn-oah-complaint", deniedOn: date(2025, 1, 2)) == date(2027, 1, 4))
    }

    @Test("Venues with no statutory window have no deadline")
    func openEnded() {
        let openEnded: [(String, String)] = [
            (KansasKORA.lawID, "ks-district-court"), (MichiganFOIA.lawID, "mi-head-appeal"),
            (OhioPublicRecordsAct.lawID, "oh-mandamus"), (WisconsinPublicRecordsLaw.lawID, "wi-mandamus"),
            (NebraskaPublicRecords.lawID, "ne-district-court"), (IllinoisFOIA.lawID, "il-circuit-court"),
        ]
        for (lawID, venueID) in openEnded {
            #expect(appealBy(lawID, venueID, deniedOn: date(2026, 6, 1)) == nil)
        }
    }
}

// MARK: - Draft checks

@Suite("Midwest states: draft checks")
struct MidwestValidationTests {
    /// A clean request: an agency, a named requester, a date range.
    private static let base = RequestDraft(
        bodyText: "Copies of the 2026 contracts between the city and Acme Paving.",
        agencyName: "City of Example",
        submissionMethod: .email,
        requesterName: "Pat Doe"
    )

    private func count(_ lawID: String, _ change: (inout RequestDraft) -> Void = { _ in }) -> Int {
        var draft = Self.base
        change(&draft)
        return law(lawID).validate(draft).count
    }

    private func delta(_ lawID: String, _ change: (inout RequestDraft) -> Void) -> Int {
        count(lawID, change) - count(lawID)
    }

    private func appending(_ text: String) -> (inout RequestDraft) -> Void {
        { $0.bodyText += " " + text }
    }

    @Test("Shared checks: agency, body, overbreadth, dates and questions")
    func shared() {
        for id in midwestLawIDs {
            let empty = law(id).validate(RequestDraft())
            #expect(empty.filter { $0.severity == .error }.count >= 2, "\(id)")
            #expect(delta(id, appending("Any and all emails.")) == 1, "\(id)")
            #expect(delta(id, appending("Please explain the delay.")) == 1, "\(id)")
        }
    }

    @Test("Kansas")
    func kansas() {
        let id = KansasKORA.lawID
        #expect(delta(id) { $0.requesterName = "" } == 1)
        #expect(delta(id, appending("Names and addresses of permit holders.")) == 1)
        #expect(delta(id) { $0.isCommercialUse = true } == 1)
        #expect(delta(id, appending("My criminal history.")) == 1)
    }

    @Test("Michigan")
    func michigan() {
        let id = MichiganFOIA.lawID
        let anonymous = law(id).validate(RequestDraft(bodyText: "FOIA Request: 2026 contracts.", agencyName: "City"))
        #expect(anonymous.contains { $0.severity == .error })
        #expect(delta(id) { $0.bodyText = "FOIA Request: " + $0.bodyText } == -1)
        #expect(delta(id) { $0.title = "FOIA Request" } == -1)
        #expect(delta(id) { $0.agencyName = "Executive Office of the Governor" } == 1)
    }

    @Test("Minnesota")
    func minnesota() {
        let publicData = MinnesotaDataPractices.publicDataLawID
        let subject = MinnesotaDataPractices.dataSubjectLawID
        #expect(delta(publicData, appending("All data about me.")) == 1)
        #expect(delta(subject, appending("All data about me.")) == -1)
        #expect(delta(publicData, appending("The reason for this request is a story.")) == 1)
        #expect(delta(publicData, appending("Under Minnesota Statutes chapter 13.")) == -1)
    }

    @Test("Missouri")
    func missouri() {
        let id = MissouriSunshineLaw.lawID
        #expect(delta(id) { $0.custodianName = "Jo Clerk" } == -1)
        #expect(delta(id, appending("Dear custodian of records,")) == -1)
        #expect(delta(id, appending("Please estimate the fees.")) == -1)
    }

    @Test("Nebraska")
    func nebraska() {
        let id = NebraskaPublicRecords.lawID
        #expect(delta(id) { $0.submissionMethod = .inPerson } == 1)
        #expect(delta(id, appending("I am a Nebraska resident.")) == -1)
    }

    @Test("North Dakota")
    func northDakota() {
        #expect(delta(NorthDakotaOpenRecords.lawID, appending("I need this because of a dispute.")) == 1)
    }

    @Test("Ohio")
    func ohio() {
        let id = OhioPublicRecordsAct.lawID
        #expect(delta(id) { $0.submissionMethod = .mail } == 1)
        #expect(delta(id) { $0.submissionMethod = .fax } == 1)
        #expect(delta(id, appending("The mayor's calendar.")) == 1)
        #expect(delta(id, appending("Respond within 10 days.")) == 1)
    }

    @Test("South Dakota")
    func southDakota() {
        let id = SouthDakotaOpenRecords.lawID
        #expect(delta(id, appending("My earlier request was denied.")) == -1)
        #expect(delta(id) { $0.agencyName = "Office of the Attorney General" } == 1)
        #expect(delta(id) {
            $0.agencyName = "Office of the Attorney General"
            $0.submissionMethod = .mail
        } == 0)
    }

    @Test("Wisconsin")
    func wisconsin() {
        let id = WisconsinPublicRecordsLaw.lawID
        // The shared date-range note and Wisconsin's own warning.
        #expect(delta(id) { $0.bodyText = "Contracts with Acme Paving." } == 2)
        #expect(delta(id) { $0.submissionMethod = .inPerson } == 1)
    }

    @Test("Illinois, Indiana and Iowa")
    func illinoisIndianaIowa() {
        #expect(delta(IllinoisFOIA.lawID) { $0.isCommercialUse = true } == 1)
        #expect(delta(IllinoisFOIA.lawID) { $0.submissionMethod = .inPerson } == 1)
        #expect(delta(IndianaAPRA.lawID) { $0.submissionMethod = .inPerson } == 1)
        #expect(delta(IowaOpenRecords.lawID, appending("The chief's personnel file.")) == 1)
    }
}
