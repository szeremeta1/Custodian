//
//  MarylandPIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Maryland Public Information Act provider — Md. Code Ann., Gen. Prov.
//  §§ 4-101 et seq. Research brief with sources: Docs/Jurisdictions/MD.md.
//

import Foundation

nonisolated struct MarylandPIA: PublicRecordsLaw {
    static let lawID = "us-md-pia"

    var id: String { Self.lawID }
    var displayName: String { "Maryland PIA" }
    var statuteName: String { "Maryland Public Information Act" }
    var citation: String { "Md. Code Ann., Gen. Prov. § 4-101 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MD", name: "Maryland", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PIA",
            requestNoun: "PIA Request",
            custodianTitle: "Custodian",
            denialTerm: "Denial",
            appealVenues: [
                "Public Access Ombudsman",
                "State Public Information Act Compliance Board",
                "Circuit Court",
            ]
        )
    }

    /// "Promptly, but not more than 30 days after receiving the
    /// application" — Gen. Prov. § 4-203(a)(1). Calendar days.
    var responsePeriod: ResponsePeriod { .calendarDays(30) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.maryland }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .inPerson, .portal] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "md-pia-sample-request",
                name: "Sample PIA Request Letter",
                summary: "The Attorney General's model request (PIA Manual, Appendix A). Any written request works; agencies may not require their own form or portal.",
                isRequired: false
            ),
            FormDescriptor(
                id: "md-pia-indigency-affidavit",
                name: "Affidavit of Indigency",
                summary: "Supports a fee waiver for an indigent applicant under § 4-206(e) (PIA Manual, Appendix D).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "md-ombudsman",
                name: "Public Access Ombudsman",
                summary: "Free, confidential mediation of denials, fees and delays (§ 4-1B-04). Required before a Compliance Board complaint.",
                filingWindow: nil,
                practiceNote: "No filing deadline. The Ombudsman issues a final determination within 90 calendar days unless the parties agree to more time."
            ),
            AppealVenue(
                id: "md-piacb",
                name: "PIA Compliance Board",
                summary: "Binding review of denials, fees over $350 and missed deadlines, after the Ombudsman reports the dispute unresolved (§§ 4-1A-04, 4-1A-05).",
                filingWindow: nil,
                practiceNote: "File within 30 calendar days after you receive the Ombudsman's final determination (§ 4-1A-05(b)(5)) — counted from that determination, not from the denial."
            ),
            AppealVenue(
                id: "md-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "A person denied inspection may sue directly (§ 4-362(a)(1)), skipping the Ombudsman and Board; statutory damages up to $1,000 and counsel fees are available.",
                filingWindow: nil,
                practiceNote: "Appealing a Compliance Board decision: 30 days (Md. Rule 7-203). For a direct action the PIA Manual cites a two-year limitations period; that is not confirmed against the statute, so file well before."
            ),
        ]
    }

    /// § 4-203(d)(1): with the applicant's consent, the time limits "may be
    /// extended for not more than 30 days" — on top of the original 30.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "md-consent",
                name: "Extension with your consent",
                window: .calendarDays(30),
                anchor: .originalDeadline,
                citation: "Gen. Prov. § 4-203(d)(1)",
                note: "Up to 30 more days, and only if you agree. Without your consent there is no extension: a missed 30-day deadline is a denial (§ 4-203(b)(3)).",
                requiresNoticeWithinOriginalWindow: false
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "md-other-law", name: "Required by other law or privilege", citation: "Gen. Prov. § 4-301",
                                summary: "Denial required by state or federal law, a court rule or order, or privilege (including attorney-client)."),
            ExemptionDescriptor(id: "md-personnel", name: "Personnel records", citation: "Gen. Prov. § 4-311",
                                summary: "An individual's personnel records; misconduct records moved to § 4-351 in 2021."),
            ExemptionDescriptor(id: "md-student", name: "Student records", citation: "Gen. Prov. § 4-313"),
            ExemptionDescriptor(id: "md-medical", name: "Medical and psychological information", citation: "Gen. Prov. § 4-329"),
            ExemptionDescriptor(id: "md-personal-email", name: "Employees' personal email addresses", citation: "Gen. Prov. § 4-331"),
            ExemptionDescriptor(id: "md-trade-secrets", name: "Trade secrets and confidential commercial information", citation: "Gen. Prov. § 4-335"),
            ExemptionDescriptor(id: "md-finances", name: "Individual finances", citation: "Gen. Prov. § 4-336"),
            ExemptionDescriptor(id: "md-critical-infrastructure", name: "Critical infrastructure and operational technology", citation: "Gen. Prov. § 4-338"),
            ExemptionDescriptor(id: "md-911-victim", name: "9-1-1 recordings depicting a victim", citation: "Gen. Prov. § 4-356",
                                summary: "Victim notice is required and the decision period is 50 days."),
            ExemptionDescriptor(id: "md-interagency-memo", name: "Inter- and intra-agency memoranda", citation: "Gen. Prov. § 4-344",
                                summary: "Discretionary: deliberative or privileged memoranda, withheld only if disclosure is contrary to the public interest (§ 4-343)."),
            ExemptionDescriptor(id: "md-investigatory", name: "Investigatory records", citation: "Gen. Prov. § 4-351",
                                summary: "Discretionary; a person in interest has greater access."),
            ExemptionDescriptor(id: "md-public-security", name: "Public security and emergency plans", citation: "Gen. Prov. § 4-352",
                                summary: "Discretionary."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "md-statute", title: "Public Information Act (Gen. Prov. Title 4)",
                        link: "https://mgaleg.maryland.gov/2026RS/Statute_Web/ggp/4-203.pdf", kind: .statute),
            LawResource(id: "md-pia-manual", title: "Attorney General's PIA Manual",
                        link: "https://oag.maryland.gov/resources-info/Pages/pia-manual.aspx", kind: .guidance,
                        summary: "The standard reference; Appendix J lists every agency's PIA representative."),
            LawResource(id: "md-pia-representatives", title: "Agency PIA representatives (Appendix J)",
                        link: "https://oag.maryland.gov/resources-info/Documents/pdfs/PIA%20Manual/Appendix_J.pdf", kind: .guidance),
            LawResource(id: "md-ombudsman", title: "Public Access Ombudsman: request mediation",
                        link: "https://piaombuds.maryland.gov/Pages/RequestMediation.aspx", kind: .appealBody),
            LawResource(id: "md-piacb", title: "PIA Compliance Board complaints",
                        link: "https://oag.maryland.gov/resources-info/Pages/piacb-complaint.aspx", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A denial (including a missed 30-day deadline) can go to the Public \
        Access Ombudsman for free mediation, then — within 30 calendar days of \
        the Ombudsman's final determination — to the PIA Compliance Board. \
        You may instead sue in circuit court directly.
        """
    }

    var practiceNotes: [String] {
        [
            "If production will take more than 10 working days, the custodian must say so within 10 working days, with the time needed, a fee estimate and the reason (§ 4-203(b)(2)).",
            "Agencies cannot require their portal or ignore email; send the request to the agency's PIA representative (PIA Manual, Appendix J).",
            "The first two hours of search and preparation are free (§ 4-206(c)); ask for a public-interest or indigency fee waiver up front.",
            "Any extension needs your consent and is capped at 30 more days; record the date you agreed.",
            "A 30th day on a Saturday does not roll forward under Gen. Prov. § 1-302; Custodian shows the next business day, so treat a Saturday due date as the real one.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        NortheastLawChecks.commonIssues(
            draft,
            officialTitle: "custodian or PIA representative",
            describeStandard: "identify in writing"
        )
    }
}
