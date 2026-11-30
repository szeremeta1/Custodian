//
//  WesternStatesTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The thirteen Western state providers (AK, AZ, CA, CO, HI, ID, MT, NV,
//  NM, OR, UT, WA, WY): holiday calendars, response deadlines, extension
//  tiers, appeal windows and draft checks. Expected dates come from each
//  state's statute as summarized in Docs/Jurisdictions/<ST>.md.
//

import Foundation
import Testing
@testable import Custodian

private let calendar = Calendar(identifier: .gregorian)

private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day))!
}

private func days(_ provider: some HolidayProvider, _ year: Int) -> [Date] {
    provider.holidays(observedIn: year, calendar: calendar).map(\.date)
}

private func contains(_ provider: some HolidayProvider, _ day: Date) -> Bool {
    days(provider, calendar.component(.year, from: day)).contains(day)
}

private let westernLawIDs = [
    AlaskaPRA.executiveLawID, AlaskaPRA.otherLawID, ArizonaPRL.lawID, CaliforniaCPRA.lawID,
    ColoradoCORA.lawID, HawaiiUIPA.lawID, IdahoPRA.residentLawID, IdahoPRA.nonresidentLawID,
    MontanaRightToKnow.stateLawID, MontanaRightToKnow.localLawID, NevadaNPRA.lawID,
    NewMexicoIPRA.lawID, OregonPRL.lawID, UtahGRAMA.lawID, WashingtonPRA.lawID, WyomingPRA.lawID,
]

private func tier(_ lawID: String, _ tierID: String) -> ExtensionTier {
    LawRegistry.standard().law(id: lawID)!.extensionTiers.first { $0.id == tierID }!
}

private func venue(_ lawID: String, _ venueID: String) -> AppealVenue {
    LawRegistry.standard().law(id: lawID)!.appealOptions.first { $0.id == venueID }!
}

// MARK: - Registry

@Suite("Western states: registry")
struct WesternRegistryTests {
    @Test("Every Western law resolves from the standard registry")
    func resolves() {
        let registry = LawRegistry.standard()
        for id in westernLawIDs {
            #expect(registry.law(id: id)?.id == id, "\(id) is not registered")
        }
    }

    @Test("Law ids are unique across the whole registry")
    func uniqueIDs() {
        let ids = LawRegistry.standard().all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test("Each Western state has one holiday calendar, with a region name no other state uses")
    func uniqueRegions() {
        let western = LawRegistry.standard().all.filter { westernLawIDs.contains($0.id) }
        let byState = Dictionary(grouping: western, by: \.jurisdiction.code)
        var regions: [String] = []
        for (_, group) in byState {
            let names = Set(group.map(\.holidayProvider.regionName))
            #expect(names.count == 1)
            regions += names
        }
        #expect(Set(regions).count == byState.count)
        let others = Set(LawRegistry.standard().all.filter { !westernLawIDs.contains($0.id) }
            .map(\.holidayProvider.regionName))
        #expect(others.isDisjoint(with: regions))
    }

    @Test("Tier, venue and exemption ids are unique within each law")
    func uniqueChildIDs() {
        for law in LawRegistry.standard().all where westernLawIDs.contains(law.id) {
            #expect(Set(law.extensionTiers.map(\.id)).count == law.extensionTiers.count, "\(law.id) tiers")
            #expect(Set(law.appealOptions.map(\.id)).count == law.appealOptions.count, "\(law.id) venues")
            #expect(Set(law.exemptionCatalog.map(\.id)).count == law.exemptionCatalog.count, "\(law.id) exemptions")
            #expect(Set(law.tollingRules.map(\.id)).count == law.tollingRules.count, "\(law.id) tolling")
        }
    }

    @Test("Each law's ids carry its state prefix")
    func prefixes() {
        for law in LawRegistry.standard().all where westernLawIDs.contains(law.id) {
            let prefix = law.jurisdiction.code.lowercased().replacingOccurrences(of: "us-", with: "")
            for id in law.extensionTiers.map(\.id) + law.appealOptions.map(\.id)
                + law.exemptionCatalog.map(\.id) + law.tollingRules.map(\.id) {
                #expect(id.hasPrefix(prefix + "-"), "\(id) in \(law.id)")
            }
        }
    }

    @Test("Response periods match each statute")
    func periods() {
        let registry = LawRegistry.standard()
        let expected: [String: ResponsePeriod] = [
            AlaskaPRA.executiveLawID: .businessDays(10),
            AlaskaPRA.otherLawID: .noFixedDeadline,
            ArizonaPRL.lawID: .noFixedDeadline,
            CaliforniaCPRA.lawID: .calendarDays(10),
            ColoradoCORA.lawID: .businessDays(3),
            HawaiiUIPA.lawID: .businessDays(10),
            IdahoPRA.residentLawID: .businessDays(3),
            IdahoPRA.nonresidentLawID: .calendarDays(21),
            MontanaRightToKnow.stateLawID: .businessDays(5),
            MontanaRightToKnow.localLawID: .noFixedDeadline,
            NevadaNPRA.lawID: .businessDays(5),
            NewMexicoIPRA.lawID: .calendarDays(15),
            OregonPRL.lawID: .businessDays(5),
            UtahGRAMA.lawID: .businessDays(10),
            WashingtonPRA.lawID: .businessDays(5),
            WyomingPRA.lawID: .calendarDays(30),
        ]
        for (id, period) in expected {
            #expect(registry.law(id: id)?.responsePeriod == period, "\(id)")
        }
    }
}

// MARK: - Holiday calendars

@Suite("Western states: holiday calendars")
struct WesternHolidayTests {
    @Test("Utah 2026: Pioneer Day, Juneteenth on the Monday rule, July 4 observed Friday")
    func utah2026() {
        #expect(days(RuleBasedHolidayProvider.utah, 2026) == [
            date(2026, 1, 1), date(2026, 1, 19), date(2026, 2, 16), date(2026, 5, 25),
            date(2026, 6, 15), date(2026, 7, 3), date(2026, 7, 24), date(2026, 9, 7),
            date(2026, 10, 12), date(2026, 11, 11), date(2026, 11, 26), date(2026, 12, 25),
        ])
    }

    @Test("Utah: Good Friday and a fixed Juneteenth start in 2027")
    func utah2027() {
        let utah = RuleBasedHolidayProvider.utah
        #expect(contains(utah, date(2027, 3, 26)))
        #expect(!contains(utah, date(2026, 4, 3)))
        #expect(contains(utah, date(2027, 6, 18)))   // Saturday June 19 → Friday
        #expect(contains(utah, date(2025, 6, 16)))
    }

    @Test("Oregon and Washington skip Columbus Day; Washington closes the day after Thanksgiving")
    func oregonWashington() {
        #expect(!contains(RuleBasedHolidayProvider.oregon, date(2026, 10, 12)))
        #expect(!contains(RuleBasedHolidayProvider.washington, date(2026, 10, 12)))
        #expect(contains(RuleBasedHolidayProvider.washington, date(2026, 11, 27)))
        #expect(!contains(RuleBasedHolidayProvider.oregon, date(2026, 11, 27)))
        #expect(contains(RuleBasedHolidayProvider.oregon, date(2026, 6, 19)))
        #expect(!contains(RuleBasedHolidayProvider.oregon, date(2021, 6, 18)))
    }

    @Test("Arizona has no Juneteenth; Nevada has Nevada Day and Family Day")
    func arizonaNevada() {
        #expect(!contains(RuleBasedHolidayProvider.arizona, date(2026, 6, 19)))
        #expect(contains(RuleBasedHolidayProvider.arizona, date(2026, 10, 12)))
        #expect(contains(RuleBasedHolidayProvider.nevada, date(2026, 10, 30)))
        #expect(contains(RuleBasedHolidayProvider.nevada, date(2026, 11, 27)))
        #expect(!contains(RuleBasedHolidayProvider.nevada, date(2026, 10, 12)))
        #expect(!contains(RuleBasedHolidayProvider.nevada, date(2022, 6, 20)))
    }

    @Test("Colorado: Cabrini Day replaced Columbus Day in 2020")
    func colorado() {
        let colorado = RuleBasedHolidayProvider.colorado
        #expect(contains(colorado, date(2019, 10, 14)))
        #expect(contains(colorado, date(2026, 10, 5)))
        #expect(!contains(colorado, date(2026, 10, 12)))
    }

    @Test("New Mexico 2026 matches the State Personnel Board schedule")
    func newMexico2026() {
        #expect(days(RuleBasedHolidayProvider.newMexico, 2026) == [
            date(2026, 1, 1), date(2026, 1, 19), date(2026, 5, 25), date(2026, 6, 19),
            date(2026, 7, 3), date(2026, 9, 7), date(2026, 10, 12), date(2026, 11, 11),
            date(2026, 11, 26), date(2026, 11, 27), date(2026, 12, 25),
        ])
    }

    @Test("Montana closes for Election Day in even years only")
    func montana() {
        let montana = RuleBasedHolidayProvider.montana
        #expect(contains(montana, date(2026, 11, 3)))
        #expect(!contains(montana, date(2027, 11, 2)))
    }

    @Test("Wyoming moves only Sunday holidays")
    func wyoming() {
        let wyoming = RuleBasedHolidayProvider.wyoming
        #expect(!contains(wyoming, date(2026, 7, 3)))      // July 4 2026 is a Saturday
        #expect(contains(wyoming, date(2027, 7, 5)))       // July 4 2027 is a Sunday
        #expect(!contains(wyoming, date(2026, 10, 12)))
    }

    @Test("Alaska: Seward's Day, Alaska Day, and Juneteenth from 2025")
    func alaska() {
        let alaska = RuleBasedHolidayProvider.alaska
        #expect(contains(alaska, date(2026, 3, 30)))
        #expect(contains(alaska, date(2026, 10, 19)))      // October 18 is a Sunday
        #expect(contains(alaska, date(2025, 6, 19)))
        #expect(!contains(alaska, date(2024, 6, 19)))
    }

    @Test("Hawaii: Kūhiō Day, Kamehameha Day, Statehood Day, even-year Election Day")
    func hawaii() {
        let hawaii = RuleBasedHolidayProvider.hawaii
        #expect(contains(hawaii, date(2026, 3, 26)))
        #expect(contains(hawaii, date(2026, 4, 3)))
        #expect(contains(hawaii, date(2026, 6, 11)))
        #expect(contains(hawaii, date(2026, 8, 21)))
        #expect(contains(hawaii, date(2026, 11, 3)))
        #expect(!contains(hawaii, date(2027, 11, 2)))
        #expect(!contains(hawaii, date(2026, 6, 19)))
        // New Year's Day 2028 is a Saturday: observed Friday, December 31.
        #expect(contains(hawaii, date(2027, 12, 31)))
    }

    @Test("California judicial calendar: Saturday holidays stay put except Veterans Day")
    func california() {
        let california = RuleBasedHolidayProvider.californiaJudicial
        #expect(contains(california, date(2026, 7, 4)))
        #expect(!contains(california, date(2026, 7, 3)))
        #expect(contains(california, date(2028, 11, 10)))  // November 11 2028 is a Saturday
        #expect(contains(california, date(2026, 6, 19)))
        #expect(contains(california, date(2026, 9, 25)))
        #expect(contains(california, date(2026, 2, 12)))
        #expect(contains(california, date(2026, 11, 27)))
        #expect(contains(california, date(2027, 7, 5)))    // July 4 2027 is a Sunday
    }

    @Test("Idaho has no Juneteenth and keeps Columbus Day")
    func idaho() {
        #expect(!contains(RuleBasedHolidayProvider.idaho, date(2026, 6, 19)))
        #expect(contains(RuleBasedHolidayProvider.idaho, date(2026, 10, 12)))
    }
}

// MARK: - Deadlines

@Suite("Western states: deadlines")
@MainActor
struct WesternDeadlineTests {
    let engine = DeadlineEngine(lawRegistry: .standard(), calendar: calendar)

    private func due(_ lawID: String, _ submitted: Date) -> Date? {
        engine.statutoryDueDate(forSubmissionOn: submitted, lawID: lawID)
    }

    @Test("No-deadline laws compute no due date")
    func noDeadline() {
        for id in [ArizonaPRL.lawID, AlaskaPRA.otherLawID, MontanaRightToKnow.localLawID] {
            #expect(due(id, date(2026, 3, 2)) == nil, "\(id)")
        }
    }

    @Test("Utah: 10 business days skip Pioneer Day and Juneteenth")
    func utah() {
        #expect(due(UtahGRAMA.lawID, date(2026, 7, 17)) == date(2026, 8, 3))
        #expect(due(UtahGRAMA.lawID, date(2026, 6, 10)) == date(2026, 6, 25))
        #expect(due(UtahGRAMA.lawID, date(2027, 3, 19)) == date(2027, 4, 5))
    }

    @Test("Utah extensions: legal review from the deadline, editing from the request")
    func utahExtensions() {
        let submitted = date(2026, 7, 17)
        #expect(engine.extensionDueDate(forSubmissionOn: submitted, tier: tier(UtahGRAMA.lawID, "ut-ec-legal"),
                                        lawID: UtahGRAMA.lawID) == date(2026, 8, 10))
        #expect(engine.extensionDueDate(forSubmissionOn: submitted, tier: tier(UtahGRAMA.lawID, "ut-ec-editing"),
                                        lawID: UtahGRAMA.lawID) == date(2026, 8, 10))
    }

    @Test("Oregon: 5 business days to acknowledge, then 10 more")
    func oregon() {
        #expect(due(OregonPRL.lawID, date(2026, 6, 15)) == date(2026, 6, 23))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 6, 15),
                                        tier: tier(OregonPRL.lawID, "or-acknowledged"),
                                        lawID: OregonPRL.lawID) == date(2026, 7, 8))
        // Columbus Day is a business day in Oregon.
        #expect(due(OregonPRL.lawID, date(2026, 10, 8)) == date(2026, 10, 15))
    }

    @Test("Washington: 5 business days skip Thanksgiving and Native American Heritage Day")
    func washington() {
        #expect(due(WashingtonPRA.lawID, date(2026, 11, 23)) == date(2026, 12, 2))
    }

    @Test("Nevada: 5 business days skip Nevada Day and Family Day")
    func nevada() {
        #expect(due(NevadaNPRA.lawID, date(2026, 10, 26)) == date(2026, 11, 3))
        #expect(due(NevadaNPRA.lawID, date(2026, 11, 23)) == date(2026, 12, 2))
    }

    @Test("Colorado: 3 working days, +7 for extenuating circumstances, +17 for election clerks")
    func colorado() {
        let submitted = date(2026, 10, 1)
        #expect(due(ColoradoCORA.lawID, submitted) == date(2026, 10, 7))
        #expect(engine.extensionDueDate(forSubmissionOn: submitted, tier: tier(ColoradoCORA.lawID, "co-extenuating"),
                                        lawID: ColoradoCORA.lawID) == date(2026, 10, 16))
        #expect(engine.extensionDueDate(forSubmissionOn: submitted, tier: tier(ColoradoCORA.lawID, "co-election-clerk"),
                                        lawID: ColoradoCORA.lawID) == date(2026, 10, 30))
    }

    @Test("New Mexico: 15 calendar days, a last day on a holiday rolls forward")
    func newMexico() {
        #expect(due(NewMexicoIPRA.lawID, date(2026, 11, 12)) == date(2026, 11, 30))
        // Presidents' Day is a workday for New Mexico state offices.
        #expect(due(NewMexicoIPRA.lawID, date(2026, 2, 1)) == date(2026, 2, 16))
    }

    @Test("Idaho: residents 3 working days (10 extended); nonresidents 21 days (35 extended)")
    func idaho() {
        #expect(due(IdahoPRA.residentLawID, date(2026, 10, 8)) == date(2026, 10, 14))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 10, 8),
                                        tier: tier(IdahoPRA.residentLawID, "id-ext-resident"),
                                        lawID: IdahoPRA.residentLawID) == date(2026, 10, 23))
        #expect(due(IdahoPRA.nonresidentLawID, date(2026, 11, 5)) == date(2026, 11, 27))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 11, 5),
                                        tier: tier(IdahoPRA.nonresidentLawID, "id-ext-nonresident"),
                                        lawID: IdahoPRA.nonresidentLawID) == date(2026, 12, 10))
    }

    @Test("Montana state agencies: 5 business days to acknowledge, 90 days from the acknowledgment")
    func montana() {
        #expect(due(MontanaRightToKnow.stateLawID, date(2026, 10, 29)) == date(2026, 11, 6))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 7, 27),
                                        tier: tier(MontanaRightToKnow.stateLawID, "mt-acknowledged-90"),
                                        lawID: MontanaRightToKnow.stateLawID,
                                        noticeOn: date(2026, 8, 3)) == date(2026, 11, 2))
    }

    @Test("Wyoming: 30 calendar days; a Saturday July 4 doesn't move")
    func wyoming() {
        #expect(due(WyomingPRA.lawID, date(2026, 6, 4)) == date(2026, 7, 6))
        #expect(due(WyomingPRA.lawID, date(2026, 11, 25)) == date(2026, 12, 28))
    }

    @Test("Alaska executive agencies: 10 working days skip Seward's and Alaska Day; +10 extension")
    func alaska() {
        #expect(due(AlaskaPRA.executiveLawID, date(2026, 3, 23)) == date(2026, 4, 7))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 3, 23),
                                        tier: tier(AlaskaPRA.executiveLawID, "ak-agency-ten"),
                                        lawID: AlaskaPRA.executiveLawID) == date(2026, 4, 21))
        #expect(due(AlaskaPRA.executiveLawID, date(2026, 10, 12)) == date(2026, 10, 27))
    }

    @Test("Hawaii: 10 business days skip Kūhiō Day, Good Friday and Statehood Day")
    func hawaii() {
        #expect(due(HawaiiUIPA.lawID, date(2026, 3, 20)) == date(2026, 4, 7))
        #expect(due(HawaiiUIPA.lawID, date(2026, 8, 14)) == date(2026, 8, 31))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 3, 20),
                                        tier: tier(HawaiiUIPA.lawID, "hi-extenuating"),
                                        lawID: HawaiiUIPA.lawID) == date(2026, 4, 21))
    }

    @Test("California: 10 calendar days roll past judicial holidays; 14-day extension from the deadline")
    func california() {
        // Day 10 is Juneteenth (Friday): a court holiday, so it rolls to Monday.
        #expect(due(CaliforniaCPRA.lawID, date(2026, 6, 9)) == date(2026, 6, 22))
        #expect(engine.extensionDueDate(forSubmissionOn: date(2026, 6, 9),
                                        tier: tier(CaliforniaCPRA.lawID, "ca-unusual-circumstances"),
                                        lawID: CaliforniaCPRA.lawID) == date(2026, 7, 6))
        #expect(due(CaliforniaCPRA.lawID, date(2026, 11, 17)) == date(2026, 11, 30))
        #expect(due(CaliforniaCPRA.lawID, date(2026, 2, 2)) == date(2026, 2, 13))
    }

    @Test("Appeal windows")
    func appeals() {
        func deadline(_ lawID: String, _ venueID: String, _ denied: Date) -> Date? {
            engine.appealFilingDeadline(deniedOn: denied, window: venue(lawID, venueID).filingWindow, lawID: lawID)
        }
        #expect(deadline(UtahGRAMA.lawID, "ut-cao", date(2026, 8, 21)) == date(2026, 9, 21))
        #expect(deadline(IdahoPRA.residentLawID, "id-district-court", date(2026, 6, 1)) == date(2026, 11, 30))
        #expect(deadline(AlaskaPRA.executiveLawID, "ak-agency-head", date(2026, 9, 1)) == date(2026, 11, 30))
        #expect(deadline(WashingtonPRA.lawID, "wa-superior-court", date(2026, 3, 2)) == date(2027, 3, 2))
        #expect(deadline(ArizonaPRL.lawID, "az-special-action", date(2026, 3, 2)) == nil)
        #expect(deadline(OregonPRL.lawID, "or-ag-petition", date(2026, 3, 2)) == nil)
    }
}

// MARK: - Draft checks

@Suite("Western states: draft checks")
struct WesternValidationTests {
    private func messages(_ law: some PublicRecordsLaw, _ draft: RequestDraft) -> [String] {
        law.validate(draft).map(\.message)
    }

    private let complete = RequestDraft(
        title: "Contracts",
        bodyText: "This is a public records request for copies of contracts signed in 2025.",
        agencyName: "Department of Example",
        requesterName: "A. Requester"
    )

    @Test("Every law flags a missing agency and a missing description")
    func basics() {
        for law in LawRegistry.standard().all where westernLawIDs.contains(law.id) {
            let issues = law.validate(RequestDraft())
            #expect(issues.contains { $0.message == "No agency is selected." && $0.severity == .error }, "\(law.id)")
            #expect(issues.contains { $0.message == "The request does not describe any records." }, "\(law.id)")
        }
    }

    @Test("Arizona requires a commercial-purpose statement either way")
    func arizona() {
        let law = ArizonaPRL()
        #expect(messages(law, complete).contains("The request doesn't say it's not for a commercial purpose."))
        var affirmed = complete
        affirmed.bodyText += " This request is not for a commercial purpose."
        #expect(!messages(law, affirmed).contains("The request doesn't say it's not for a commercial purpose."))
        var commercial = complete
        commercial.isCommercialUse = true
        #expect(messages(law, commercial).contains("A commercial request must state its commercial purpose."))
    }

    @Test("Utah: requester name, one entity per request, expedite advisory")
    func utah() {
        let law = UtahGRAMA()
        var anonymous = complete
        anonymous.requesterName = ""
        #expect(messages(law, anonymous).contains("No requester name."))
        var multi = complete
        multi.agencyName = "Department A; Department B"
        #expect(messages(law, multi).contains("This request names more than one agency."))
        #expect(messages(law, complete).contains("Expedited handling isn't requested."))
        var expedited = complete
        expedited.bodyText += " Please expedite: release benefits the public."
        #expect(!messages(law, expedited).contains("Expedited handling isn't requested."))
        #expect(!messages(law, complete).contains("This request names more than one agency."))
    }

    @Test("Idaho: residency statement and public-records heading")
    func idaho() {
        let law = IdahoPRA.nonresident
        #expect(messages(law, complete).contains("No residency statement."))
        #expect(!messages(law, complete).contains("The request doesn't say it's a public records request."))
        var stated = complete
        stated.bodyText += " I am not an Idaho resident."
        #expect(!messages(law, stated).contains("No residency statement."))
        var plain = complete
        plain.bodyText = "Copies of contracts signed in 2025."
        #expect(messages(law, plain).contains("The request doesn't say it's a public records request."))
    }

    @Test("Washington: overbroad all-records requests and commercial lists")
    func washington() {
        let law = WashingtonPRA()
        var broad = complete
        broad.bodyText = "All records about the department."
        #expect(messages(law, broad).contains("\u{201C}All records\u{201D} without limits may be refused as overbroad."))
        #expect(!messages(law, complete).contains("\u{201C}All records\u{201D} without limits may be refused as overbroad."))
        var commercial = complete
        commercial.isCommercialUse = true
        #expect(messages(law, commercial).contains("Commercial use: lists of individuals can't be released for it."))
    }

    @Test("New Mexico requires the requester's name")
    func newMexico() {
        var anonymous = complete
        anonymous.requesterName = ""
        #expect(messages(NewMexicoIPRA(), anonymous).contains("No requester name."))
        #expect(!messages(NewMexicoIPRA(), complete).contains("No requester name."))
    }

    @Test("Montana state agencies point non-portal requests to OPIR")
    func montana() {
        var emailed = complete
        emailed.submissionMethod = .email
        #expect(messages(MontanaRightToKnow.stateAgencies, emailed)
            .contains("Many Montana state agencies take requests only through the OPIR portal."))
        #expect(!messages(MontanaRightToKnow.localGovernments, emailed)
            .contains("Many Montana state agencies take requests only through the OPIR portal."))
    }

    @Test("California flags the Legislature and the courts")
    func california() {
        var legislature = complete
        legislature.agencyName = "California State Legislature"
        #expect(messages(CaliforniaCPRA(), legislature).contains("The Legislature isn't covered by the CPRA."))
        var court = complete
        court.agencyName = "Superior Court of Example"
        #expect(messages(CaliforniaCPRA(), court).contains("Courts aren't covered by the CPRA."))
        var county = complete
        county.agencyName = "Example County Courthouse Facilities"
        #expect(!messages(CaliforniaCPRA(), county).contains("Courts aren't covered by the CPRA."))
        #expect(!messages(CaliforniaCPRA(), complete).contains("Courts aren't covered by the CPRA."))
    }

    @Test("Hawaii and Nevada ask how records should be delivered")
    func deliveryFormat() {
        var vague = complete
        vague.bodyText = "Contracts signed in 2025."
        #expect(messages(HawaiiUIPA(), vague).contains("The request doesn't say whether you want to inspect or get copies."))
        #expect(!messages(HawaiiUIPA(), complete).contains("The request doesn't say whether you want to inspect or get copies."))
        #expect(messages(NevadaNPRA(), vague).contains("The request doesn't say how you want the records."))
    }

    @Test("Oregon fee waiver requests must explain the public benefit")
    func oregon() {
        var waiver = complete
        waiver.bodyText += " Please waive fees."
        #expect(messages(OregonPRL(), waiver).contains("The fee waiver request doesn't say how the public benefits."))
        waiver.bodyText += " Release is in the public interest."
        #expect(!messages(OregonPRL(), waiver).contains("The fee waiver request doesn't say how the public benefits."))
    }

    @Test("A date range silences the advisory")
    func dateRange() {
        var undated = complete
        undated.bodyText = "This is a public records request for copies of contracts."
        #expect(messages(ColoradoCORA(), undated).contains("No date range detected."))
        #expect(!messages(ColoradoCORA(), complete).contains("No date range detected."))
    }
}
