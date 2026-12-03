//
//  DistrictOfColumbiaFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  District of Columbia Freedom of Information Act provider — D.C. Code
//  §§ 2-531 to 2-540 and 1 DCMR ch. 4. Research brief with sources:
//  Docs/Jurisdictions/DC.md.
//

import Foundation

nonisolated struct DistrictOfColumbiaFOIA: PublicRecordsLaw {
    static let lawID = "us-dc-foia"

    var id: String { Self.lawID }
    var displayName: String { "D.C. FOIA" }
    var statuteName: String { "District of Columbia Freedom of Information Act" }
    var citation: String { "D.C. Code § 2-531 et seq." }

    /// The District isn't a state, but it sits at the state level of the
    /// law engine: its own statute, holidays and appeal route.
    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-DC", name: "District of Columbia", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "D.C. FOIA",
            requestNoun: "D.C. FOIA Request",
            custodianTitle: "FOIA Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Mayor (Office of Legal Counsel)",
                "D.C. Superior Court",
            ]
        )
    }

    /// "Within 15 days (except Saturdays, Sundays, and legal public
    /// holidays)" of the FOIA Officer's receipt — § 2-532(c)(1).
    var responsePeriod: ResponsePeriod { .businessDays(15) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.districtOfColumbia }

    var submissionMethods: [SubmissionMethod] { [.portal, .email, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "dc-mayor",
                name: "Mayor (Office of Legal Counsel)",
                summary: "Petition the Mayor to review a denial (§ 2-537(a)); the Mayor's Office of Legal Counsel decides. Not available for Council or Attorney General records, which go straight to court.",
                filingWindow: nil,
                practiceNote: "No filing deadline. Email foia.appeals@dc.gov with “FOIA Appeal” in the subject, attach the request and denial, and copy the agency's FOIA Officer. A decision is due within 10 business days."
            ),
            AppealVenue(
                id: "dc-superior-court",
                name: "D.C. Superior Court",
                isCourt: true,
                summary: "Suit for injunctive or declaratory relief after the Mayor denies or misses the deadline, or directly after a deemed denial (§§ 2-532(e), 2-537). De novo review; prevailing requesters recover fees.",
                filingWindow: nil,
                practiceNote: "The FOIA statute sets no limitations period; whether the general three-year period applies is unverified."
            ),
        ]
    }

    /// § 2-532(d): "unusual circumstances" allow up to 10 more business
    /// days by written notice, for a 25-business-day total.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "dc-unusual",
                name: "Unusual circumstances",
                totalBusinessDays: 25,
                citation: "D.C. Code § 2-532(d)",
                note: "Up to 10 more business days for voluminous records or consultation with another agency, by written notice stating the reasons and the expected date. Your consent isn't needed.",
                lateNoticeConsequence: "Without a timely extension the request was deemed denied when the 15 business days ran out (D.C. Code § 2-532(e))."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "dc-a1", name: "(a)(1) Trade secrets and commercial information", citation: "D.C. Code § 2-534(a)(1)"),
            ExemptionDescriptor(id: "dc-a2", name: "(a)(2) Personal privacy", citation: "D.C. Code § 2-534(a)(2)",
                                summary: "A clearly unwarranted invasion of personal privacy."),
            ExemptionDescriptor(id: "dc-a2a", name: "(a)(2A) Body-worn camera footage", citation: "D.C. Code § 2-534(a)(2A)",
                                summary: "Footage inside a residence or about domestic violence, stalking or sexual assault."),
            ExemptionDescriptor(id: "dc-a3", name: "(a)(3) Law enforcement investigatory records", citation: "D.C. Code § 2-534(a)(3)",
                                summary: "Only where one of the listed harms (A)–(F) would follow."),
            ExemptionDescriptor(id: "dc-a4", name: "(a)(4) Inter- and intra-agency memoranda", citation: "D.C. Code § 2-534(a)(4)",
                                summary: "Deliberative process, attorney work product and attorney-client privilege."),
            ExemptionDescriptor(id: "dc-a5", name: "(a)(5) Examination material", citation: "D.C. Code § 2-534(a)(5)"),
            ExemptionDescriptor(id: "dc-a6", name: "(a)(6) Exempt by other statute", citation: "D.C. Code § 2-534(a)(6)"),
            ExemptionDescriptor(id: "dc-a7", name: "(a)(7) Classified federal information", citation: "D.C. Code § 2-534(a)(7)"),
            ExemptionDescriptor(id: "dc-a10", name: "(a)(10) Terrorism response plans", citation: "D.C. Code § 2-534(a)(10)"),
            ExemptionDescriptor(id: "dc-a12", name: "(a)(12) Whistleblower identity", citation: "D.C. Code § 2-534(a)(12)"),
            ExemptionDescriptor(id: "dc-a15", name: "(a)(15) Critical infrastructure", citation: "D.C. Code § 2-534(a)(15)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "dc-portal", title: "D.C. Public FOIA Portal", link: "https://myfoia.dc.gov", kind: .portal,
                        summary: "Requests to agencies under the Mayor; the CFO and some independent agencies use their own systems."),
            LawResource(id: "dc-foia-officers", title: "Agency FOIA Officers", link: "https://dc.gov/node/818962", kind: .guidance),
            LawResource(id: "dc-foia-page", title: "D.C. FOIA: requests and appeals", link: "https://dc.gov/foia", kind: .appealBody),
            LawResource(id: "dc-statute", title: "D.C. Code § 2-532", link: "https://code.dccouncil.gov/us/dc/council/code/sections/2-532", kind: .statute),
            LawResource(id: "dc-exemptions", title: "D.C. Code § 2-534 (exemptions)", link: "https://code.dccouncil.gov/us/dc/council/code/sections/2-534", kind: .statute),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A denial, or no answer within 15 business days (a deemed denial), can \
        be appealed to the Mayor through the Office of Legal Counsel, which \
        decides within 10 business days, or taken straight to D.C. Superior \
        Court. Council and Attorney General denials go only to court.
        """
    }

    var practiceNotes: [String] {
        [
            "The clock starts when the agency's FOIA Officer receives the request; send it to the FOIA Officer or through myfoia.dc.gov.",
            "No response by the 16th business day is a deemed denial, which counts as exhausting administrative remedies (§ 2-532(e)).",
            "News media and educational requesters pay duplication only; prepayment can be demanded only for fees over $250 or after past nonpayment (§ 2-532(b-1), (b-3)).",
            "Body-worn camera requests go to the Metropolitan Police Department only, which has 25 business days (§ 2-532(c)(2)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = NortheastLawChecks.commonIssues(
            draft, officialTitle: "FOIA Officer", describeStandard: "reasonably describe"
        )
        if NortheastLawChecks.containsAny(draft.bodyText, of: ["body-worn", "body worn", "bodycam", "bwc"]),
           !NortheastLawChecks.containsAny(draft.agencyName, of: ["police", "mpd"]) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Body-worn camera footage can only be requested from the Metropolitan Police Department.",
                suggestion: "Send this request to MPD's FOIA Officer (D.C. Code § 2-532(c)(2))."
            ))
        }
        return issues
    }
}
