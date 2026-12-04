//
//  LawRegistry.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Lookup table for public-records law providers. Future jurisdictions
//  (FOIA, PA RTKL, NY FOIL, …) are added to `standard()` and nowhere else.
//

import Foundation

nonisolated struct LawRegistry: Sendable {
    private let lawsByID: [String: any PublicRecordsLaw]

    /// All registered laws, in registration order.
    let all: [any PublicRecordsLaw]

    init(laws: [any PublicRecordsLaw]) {
        self.all = laws
        self.lawsByID = Dictionary(laws.map { ($0.id, $0) }) { first, _ in first }
    }

    func law(id: String) -> (any PublicRecordsLaw)? {
        lawsByID[id]
    }

    /// The law identifier of a request that no law Custodian knows
    /// governs: an enquiry to a foreign archive, a company, a church, a
    /// broadcaster. It has no statutory clock: no due date is computed,
    /// and the follow-up date counts weekdays from the last contact.
    static let otherLawID = "other"
    static let otherLawName = "Other or No Statute"

    /// Whether `id` names a law Custodian can file a request under: a
    /// registered law, or "other".
    func accepts(lawID id: String) -> Bool {
        id == Self.otherLawID || law(id: id) != nil
    }

    /// All registered laws by name, for lists a person scans or searches.
    var alphabetical: [any PublicRecordsLaw] {
        all.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    /// The registry Custodian ships with.
    static func standard() -> LawRegistry {
        LawRegistry(laws: [
            NewJerseyOPRA(),
            FederalFOIA(),
            // Northeast
            ConnecticutFOIA(),
            DelawareFOIA(),
            DistrictOfColumbiaFOIA(),
            MaineFOAA(),
            MarylandPIA(),
            MassachusettsPRL(),
            NewHampshireRTK(),
            NewYorkFOIL(),
            PennsylvaniaRTKL(),
            RhodeIslandAPRA(),
            VermontPRA(),
            // South
            AlabamaOpenRecordsLaw(),
            ArkansasFOIA(),
            FloridaPublicRecordsAct(),
            GeorgiaOpenRecordsAct(),
            KentuckyOpenRecordsAct(),
            LouisianaPublicRecordsLaw(),
            MississippiPublicRecordsAct(),
            NorthCarolinaPRL(),
            OklahomaOpenRecordsAct(),
            SouthCarolinaFOIA(),
            TennesseePublicRecordsAct(),
            TexasPublicInformationAct(),
            VirginiaFOIA(),
            WestVirginiaFOIA(),
            // West
            AlaskaPRA.executiveAgencies,
            AlaskaPRA.otherAgencies,
            ArizonaPRL(),
            CaliforniaCPRA(),
            ColoradoCORA(),
            HawaiiUIPA(),
            IdahoPRA.resident,
            IdahoPRA.nonresident,
            MontanaRightToKnow.stateAgencies,
            MontanaRightToKnow.localGovernments,
            NevadaNPRA(),
            NewMexicoIPRA(),
            OregonPRL(),
            UtahGRAMA(),
            WashingtonPRA(),
            WyomingPRA(),
            // Midwest
            IllinoisFOIA(),
            IndianaAPRA(),
            IowaOpenRecords(),
            KansasKORA(),
            MichiganFOIA(),
            MinnesotaDataPractices(.publicData),
            MinnesotaDataPractices(.dataSubject),
            MissouriSunshineLaw(),
            NebraskaPublicRecords(),
            NorthDakotaOpenRecords(),
            OhioPublicRecordsAct(),
            SouthDakotaOpenRecords(),
            WisconsinPublicRecordsLaw(),
            // Outside the United States
            UnitedKingdomFOIA(),
        ])
    }
}
