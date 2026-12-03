//
//  AppealPacketProfile.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  How a jurisdiction words the record that goes with an appeal: what the
//  filing is called, who the two sides are, and the statute it is brought
//  under. A GRC complaint has a Complainant and a Custodian of Record; a
//  FOIA appeal has a Requester and an Agency; a court has a Plaintiff and
//  a Defendant. Each law provider answers for its own venues
//  (`PublicRecordsLaw.appealPacketProfile(for:)`); a provider that says
//  nothing gets wording built from its terminology.
//

import Foundation

nonisolated struct AppealPacketProfile: Sendable, Hashable {
    /// What the filing is called, e.g. "Denial of Access Complaint".
    var filingName: String
    /// The body it is filed with, e.g. "Government Records Council".
    var venueName: String
    /// The person filing, as the venue calls them: "Complainant".
    var filerRole: String
    /// The other side, as the venue calls it: "Custodian of Record".
    var respondentRole: String
    /// The provision the filing is brought under.
    var citation: String
    /// What the provider already says about filing there (the venue's
    /// summary and practice note), shown before the packet is made.
    var filingNotes: [String]

    /// Wording from a law's own terminology, for venues it has not
    /// described: "<statute> Appeal", Requester against the law's title
    /// for the responsible official.
    static func standard(for law: any PublicRecordsLaw, venue: AppealVenue?) -> AppealPacketProfile {
        AppealPacketProfile(
            filingName: "\(law.terminology.statuteShortName) Appeal",
            venueName: venue?.name ?? "",
            filerRole: "Requester",
            respondentRole: law.terminology.custodianTitle,
            citation: law.citation,
            filingNotes: notes(for: venue)
        )
    }

    /// The venue's summary and practice note, without empty ones.
    static func notes(for venue: AppealVenue?) -> [String] {
        [venue?.summary ?? "", venue?.practiceNote ?? ""].filter { !$0.isEmpty }
    }
}
