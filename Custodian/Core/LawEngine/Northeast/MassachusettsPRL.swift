//
//  MassachusettsPRL.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Massachusetts Public Records Law provider — G.L. c. 66, §§ 10 and 10A,
//  G.L. c. 4, § 7, cl. 26, and 950 CMR 32.00. Research brief with
//  sources: Docs/Jurisdictions/MA.md.
//

import Foundation

nonisolated struct MassachusettsPRL: PublicRecordsLaw {
    static let lawID = "us-ma-prl"

    var id: String { Self.lawID }
    var displayName: String { "Massachusetts Public Records Law" }
    var citation: String { "G.L. c. 66, § 10" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MA", name: "Massachusetts", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Public Records Law",
            requestNoun: "Public Records Request",
            custodianTitle: "Records Access Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Supervisor of Records",
                "Superior Court",
            ]
        )
    }

    /// "Not later than 10 business days following the receipt of the
    /// request" — c. 66, § 10(a); 950 CMR 32.02 defines business days.
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.massachusetts }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .inPerson, .portal, .fax] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ma-supervisor",
                name: "Supervisor of Records",
                summary: "Written petition to the Secretary of the Commonwealth's Public Records Division (c. 66, § 10A(a); 950 CMR 32.08). Decided within 10 business days.",
                filingWindow: .calendarDays(90),
                practiceNote: "90 calendar days from the response, or from the request if there was no response (950 CMR 32.08). Email pre@sec.state.ma.us with the request, every response and your objection, and copy the Records Access Officer. Oral requests cannot be appealed."
            ),
            AppealVenue(
                id: "ma-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Direct suit without appealing first (c. 66, § 10A(c)); records are presumed public and fees are presumptively awarded. A Supervisor's decision is reviewed instead by certiorari.",
                filingWindow: nil,
                practiceNote: "A direct suit has no statutory deadline. Certiorari review of a Supervisor's decision must be filed within 60 days (G.L. c. 249, § 4)."
            ),
        ]
    }

    /// c. 66, § 10(b)(vi): the day-10 response may set a production date
    /// up to 15 business days after receipt for an agency, 25 for a
    /// municipality. A longer Supervisor-granted extension (§ 10(c)) isn't
    /// modeled as a tier: the statute doesn't say when it starts running.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ma-agency-timeframe",
                name: "State agency production timeframe",
                totalBusinessDays: 15,
                citation: "G.L. c. 66, § 10(b)(vi)",
                note: "The written response due by day 10 may set a production date up to 15 business days after receipt. Later only with your agreement or a Supervisor-granted extension."
            ),
            ExtensionTier(
                id: "ma-municipal-timeframe",
                name: "Municipal production timeframe",
                totalBusinessDays: 25,
                citation: "G.L. c. 66, § 10(b)(vi)",
                note: "A municipality's day-10 response may set a production date up to 25 business days after receipt. Later only with your agreement or a Supervisor-granted extension."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ma-26a", name: "(a) Exempt by statute", citation: "G.L. c. 4, § 7, cl. 26(a)"),
            ExemptionDescriptor(id: "ma-26b", name: "(b) Internal personnel rules", citation: "G.L. c. 4, § 7, cl. 26(b)"),
            ExemptionDescriptor(id: "ma-26c", name: "(c) Personnel, medical and privacy", citation: "G.L. c. 4, § 7, cl. 26(c)",
                                summary: "Personnel and medical information about a named individual, and unwarranted invasions of privacy; not police misconduct investigations."),
            ExemptionDescriptor(id: "ma-26d", name: "(d) Policy deliberation", citation: "G.L. c. 4, § 7, cl. 26(d)",
                                summary: "Inter- and intra-agency memoranda on policy still being developed."),
            ExemptionDescriptor(id: "ma-26e", name: "(e) Personal notebooks", citation: "G.L. c. 4, § 7, cl. 26(e)"),
            ExemptionDescriptor(id: "ma-26f", name: "(f) Investigatory materials", citation: "G.L. c. 4, § 7, cl. 26(f)",
                                summary: "Disclosure would probably so prejudice effective law enforcement."),
            ExemptionDescriptor(id: "ma-26g", name: "(g) Confidential trade secrets", citation: "G.L. c. 4, § 7, cl. 26(g)"),
            ExemptionDescriptor(id: "ma-26h", name: "(h) Bids and proposals", citation: "G.L. c. 4, § 7, cl. 26(h)",
                                summary: "Until bids are opened; evaluations until award."),
            ExemptionDescriptor(id: "ma-26i", name: "(i) Real property appraisals", citation: "G.L. c. 4, § 7, cl. 26(i)"),
            ExemptionDescriptor(id: "ma-26j", name: "(j) Firearms licensing", citation: "G.L. c. 4, § 7, cl. 26(j)"),
            ExemptionDescriptor(id: "ma-26n", name: "(n) Security records", citation: "G.L. c. 4, § 7, cl. 26(n)",
                                summary: "Plans, threat assessments and cybersecurity records likely to jeopardize public safety."),
            ExemptionDescriptor(id: "ma-26o", name: "(o)/(p) Employees' home contact details", citation: "G.L. c. 4, § 7, cl. 26(o), (p)"),
            ExemptionDescriptor(id: "ma-26x", name: "(x) Reproductive and gender-affirming care providers", citation: "G.L. c. 4, § 7, cl. 26(x)",
                                summary: "Added by St. 2025, c. 16, effective November 5, 2025."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ma-statute", title: "G.L. c. 66, § 10",
                        link: "https://malegislature.gov/Laws/GeneralLaws/PartI/TitleX/Chapter66/Section10", kind: .statute),
            LawResource(id: "ma-regulations", title: "950 CMR 32.00",
                        link: "https://www.mass.gov/doc/950-cmr-32-public-records-access/download", kind: .regulation),
            LawResource(id: "ma-guide", title: "Guide to the Massachusetts Public Records Law",
                        link: "https://www.sec.state.ma.us/divisions/public-records/download/guide.pdf", kind: .guidance),
            LawResource(id: "ma-sample-request", title: "Making a request (sample letter)",
                        link: "https://www.sec.state.ma.us/divisions/public-records/public-records-law/public-records-request.htm", kind: .form),
            LawResource(id: "ma-appeals", title: "Appealing a denial to the Supervisor of Records",
                        link: "https://www.sec.state.ma.us/divisions/public-records/public-records-law/appealing-a-denial.htm", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Petition the Supervisor of Records within 90 calendar days of the \
        response (or of your request, if there was none); the Supervisor \
        decides within 10 business days. You may instead sue in Superior Court \
        directly.
        """
    }

    var practiceNotes: [String] {
        [
            "Day 10 is the critical date: if the Records Access Officer doesn't respond in writing by then, no fee may be charged at all (c. 66, § 10(e)).",
            "Make requests in writing (email is fine); an oral request is valid but cannot be appealed (950 CMR 32.08).",
            "Ask for electronic copies: no copying fee may be charged for them (950 CMR 32.07). State agencies give 4 hours of staff time free; larger municipalities 2.",
            "Saturday holidays are not moved in Massachusetts, and Evacuation Day and Bunker Hill Day are business days for state and municipal offices.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = NortheastLawChecks.commonIssues(
            draft, officialTitle: "Records Access Officer", describeStandard: "reasonably describe"
        )
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Oral or in-person requests cannot be appealed.",
                suggestion: "Follow up in writing so the Supervisor of Records can review a denial (950 CMR 32.08)."
            ))
        }
        return issues
    }
}
