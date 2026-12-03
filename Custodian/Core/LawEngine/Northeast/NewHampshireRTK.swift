//
//  NewHampshireRTK.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  New Hampshire Right-to-Know Law provider — RSA ch. 91-A. Research
//  brief with sources: Docs/Jurisdictions/NH.md.
//

import Foundation

nonisolated struct NewHampshireRTK: PublicRecordsLaw {
    static let lawID = "us-nh-rtk"

    var id: String { Self.lawID }
    var displayName: String { "New Hampshire Right-to-Know Law" }
    var citation: String { "RSA 91-A" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NH", name: "New Hampshire", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "RSA 91-A",
            requestNoun: "Right-to-Know Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial",
            appealVenues: [
                "Superior Court",
                "Right-to-Know Ombudsman",
            ]
        )
    }

    /// RSA 91-A:4, IV(b): "within 5 business days of a request" the body
    /// must make the record available, deny it, or give a written statement
    /// of the time reasonably necessary. There is no fixed final deadline.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.newHampshire }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .inPerson, .portal] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nh-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Petition for injunctive relief (RSA 91-A:7); heard with high priority. Fees for violations the body knew or should have known about; civil penalties for bad faith.",
                filingWindow: nil,
                practiceNote: "No filing deadline in RSA 91-A. Choosing court bars a later Ombudsman complaint."
            ),
            AppealVenue(
                id: "nh-ombudsman",
                name: "Right-to-Know Ombudsman",
                summary: "Signed written complaint with a $25 fee (waivable), in place of court (RSA 91-A:7-b). The body answers within 20 days; a ruling follows within 30 days of the last submission.",
                filingWindow: nil,
                practiceNote: "No filing deadline. Filing here bars court until the ruling (or its deadline); the ruling can be appealed to Superior Court within 30 calendar days. News reports say the post has been vacant since July 2025 (unverified with the state), so confirm it is staffed before choosing it."
            ),
        ]
    }

    /// The written "time reasonably necessary" statement has no statutory
    /// cap, so it's recorded as a custom extension date, not a tier.
    var extensionTiers: [ExtensionTier] { [] }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "nh-iv", name: "IV Personnel, medical, financial and privacy", citation: "RSA 91-A:5, IV",
                                summary: "Internal personnel practices; confidential commercial or financial information; personnel, medical, welfare and other files whose disclosure would invade privacy."),
            ExemptionDescriptor(id: "nh-iii", name: "III Pupil records", citation: "RSA 91-A:5, III"),
            ExemptionDescriptor(id: "nh-vi", name: "VI Emergency-function security records", citation: "RSA 91-A:5, VI"),
            ExemptionDescriptor(id: "nh-viii", name: "VIII Personal notes", citation: "RSA 91-A:5, VIII"),
            ExemptionDescriptor(id: "nh-ix", name: "IX Preliminary drafts", citation: "RSA 91-A:5, IX",
                                summary: "Drafts and notes not in final form and not circulated to a quorum or majority."),
            ExemptionDescriptor(id: "nh-x", name: "X Body-worn camera recordings", citation: "RSA 91-A:5, X",
                                summary: "Except use of force, firearm discharges and felony-arrest encounters."),
            ExemptionDescriptor(id: "nh-xi", name: "XI IT and cybersecurity plans", citation: "RSA 91-A:5, XI"),
            ExemptionDescriptor(id: "nh-xii", name: "XII Attorney-client and work product", citation: "RSA 91-A:5, XII"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "nh-statute", title: "RSA 91-A:4 (access to records)",
                        link: "https://gc.nh.gov/rsa/html/VI/91-A/91-A-4.htm", kind: .statute),
            LawResource(id: "nh-exemptions", title: "RSA 91-A:5 (exemptions)",
                        link: "https://gc.nh.gov/rsa/html/VI/91-A/91-A-5.htm", kind: .statute),
            LawResource(id: "nh-ombudsman", title: "Office of the Right-to-Know Ombudsman",
                        link: "https://www.sos.nh.gov/administration/office-right-know-ombudsman", kind: .appealBody),
            LawResource(id: "nh-superior-court", title: "Superior Court: Right-to-Know petitions",
                        link: "https://www.courts.nh.gov/our-courts/superior-court/civil/right-know-registration-andor-appeal-ombudsmans-order-rsa-91-a7", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A violation can go either to Superior Court or to the Right-to-Know \
        Ombudsman, not both: choosing one bars the other until it rules. \
        Neither has a filing deadline. An Ombudsman ruling can be appealed to \
        Superior Court within 30 calendar days.
        """
    }

    var practiceNotes: [String] {
        [
            "Within 5 business days the body must produce, deny, or state in writing the time reasonably necessary with an itemized cost estimate (RSA 91-A:4, IV). Record that stated date as an extension.",
            "A denial must name the specific exemption and briefly explain how it applies (RSA 91-A:4, IV(c)).",
            "Email requests: the first 250 communications are free, then up to $1 each; requests to the same body within 30 days count as one (RSA 91-A:4, VIII).",
            "Columbus Day and Election Day are New Hampshire legal holidays but state offices stay open; towns may close.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        NortheastLawChecks.commonIssues(
            draft, officialTitle: "records custodian", describeStandard: "reasonably describe"
        )
    }
}
