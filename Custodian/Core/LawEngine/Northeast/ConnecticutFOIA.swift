//
//  ConnecticutFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Connecticut Freedom of Information Act provider — Conn. Gen. Stat.
//  §§ 1-200 et seq. Research brief with sources: Docs/Jurisdictions/CT.md.
//

import Foundation

nonisolated struct ConnecticutFOIA: PublicRecordsLaw {
    static let lawID = "us-ct-foia"

    var id: String { Self.lawID }
    var displayName: String { "Connecticut FOIA" }
    var statuteName: String { "Connecticut Freedom of Information Act" }
    var citation: String { "Conn. Gen. Stat. § 1-200 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-CT", name: "Connecticut", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOI Act",
            requestNoun: "FOI Request",
            custodianTitle: "FOI Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Freedom of Information Commission",
                "Superior Court",
            ]
        )
    }

    /// "Within four business days of such request" a denial must be made in
    /// writing; failure to comply in that time "shall be deemed to be a
    /// denial" — § 1-206(a). Production itself must be "prompt".
    var responsePeriod: ResponsePeriod { .businessDays(4) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.connecticut }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ct-foic-records-complaint",
                name: "FOI Commission Records Complaint Form",
                summary: "For appealing a records denial. Optional: a signed letter with all the relevant facts also works.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ct-foic",
                name: "Freedom of Information Commission",
                summary: "Notice of appeal (the Commission calls it a complaint) after a denial or deemed denial (§ 1-206(b)(1)). An ombudsman tries to settle it first; otherwise a hearing officer hears it and the Commission decides within one year.",
                filingWindow: .calendarDays(30),
                practiceNote: "Within 30 days of the denial, including a deemed denial after 4 business days. Email the signed form or letter to foi@ct.gov. There's no internal agency appeal to exhaust first."
            ),
            AppealVenue(
                id: "ct-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Administrative appeal of the Commission's final decision (§ 1-206(d); § 4-183), in New Britain or your home judicial district.",
                filingWindow: nil,
                practiceNote: "Within 45 days after the Commission mails its final decision (§ 4-183(c); read from an unofficial copy, so confirm) — counted from that decision, not from the denial."
            ),
        ]
    }

    /// § 1-206(a) gives 10 business days instead of 4 when the request is
    /// for personnel, medical or similar files that need employee notice
    /// under § 1-214(b)–(c). There's no general extension track.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ct-employee-notice",
                name: "Employee personnel or medical files",
                totalBusinessDays: 10,
                citation: "Conn. Gen. Stat. §§ 1-206(a), 1-214",
                note: "The agency must notify the employee and union, who have 7 business days to object. After an objection the records stay withheld unless the Commission orders release.",
                requiresNoticeWithinOriginalWindow: false
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ct-b1", name: "(b)(1) Preliminary drafts or notes", citation: "Conn. Gen. Stat. § 1-210(b)(1)",
                                summary: "Only where the public interest in withholding clearly outweighs disclosure."),
            ExemptionDescriptor(id: "ct-b2", name: "(b)(2) Personnel, medical and similar files", citation: "Conn. Gen. Stat. § 1-210(b)(2)",
                                summary: "Where disclosure would invade personal privacy; triggers the § 1-214 employee notice."),
            ExemptionDescriptor(id: "ct-b3", name: "(b)(3) Law enforcement records", citation: "Conn. Gen. Stat. § 1-210(b)(3)",
                                summary: "Informants, signed or sworn witness statements, techniques and pending prosecutions."),
            ExemptionDescriptor(id: "ct-b4", name: "(b)(4) Pending claims and litigation strategy", citation: "Conn. Gen. Stat. § 1-210(b)(4)"),
            ExemptionDescriptor(id: "ct-b5", name: "(b)(5) Trade secrets and confidential commercial information", citation: "Conn. Gen. Stat. § 1-210(b)(5)"),
            ExemptionDescriptor(id: "ct-b6", name: "(b)(6) Test questions and scoring keys", citation: "Conn. Gen. Stat. § 1-210(b)(6)"),
            ExemptionDescriptor(id: "ct-b7", name: "(b)(7) Real estate appraisals", citation: "Conn. Gen. Stat. § 1-210(b)(7)"),
            ExemptionDescriptor(id: "ct-b9", name: "(b)(9) Collective bargaining strategy", citation: "Conn. Gen. Stat. § 1-210(b)(9)"),
            ExemptionDescriptor(id: "ct-b10", name: "(b)(10) Exempt by other law; attorney-client", citation: "Conn. Gen. Stat. § 1-210(b)(10)"),
            ExemptionDescriptor(id: "ct-b11", name: "(b)(11) Student names and addresses", citation: "Conn. Gen. Stat. § 1-210(b)(11)"),
            ExemptionDescriptor(id: "ct-b13", name: "(b)(13) Investigations and whistleblower complaints", citation: "Conn. Gen. Stat. § 1-210(b)(13)"),
            ExemptionDescriptor(id: "ct-b17", name: "(b)(17) Education records (FERPA)", citation: "Conn. Gen. Stat. § 1-210(b)(17)"),
            ExemptionDescriptor(id: "ct-b19", name: "(b)(19) Safety risk", citation: "Conn. Gen. Stat. § 1-210(b)(19)",
                                summary: "Security plans and similar records; reviewed by the DAS or DESPP Commissioner (§ 1-210(d))."),
            ExemptionDescriptor(id: "ct-b20", name: "(b)(20) IT security", citation: "Conn. Gen. Stat. § 1-210(b)(20)"),
            ExemptionDescriptor(id: "ct-b24", name: "(b)(24) Bids and proposals", citation: "Conn. Gen. Stat. § 1-210(b)(24)",
                                summary: "Until the contract is signed or negotiations end."),
            ExemptionDescriptor(id: "ct-b27", name: "(b)(27) Images of victims and minors", citation: "Conn. Gen. Stat. § 1-210(b)(27)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ct-statute", title: "Conn. Gen. Stat. ch. 14",
                        link: "https://www.cga.ct.gov/current/pub/chap_014.htm", kind: .statute),
            LawResource(id: "ct-foic-guide", title: "FOI Commission: Citizen's Guide",
                        link: "https://portal.ct.gov/foi/quick-links/citizens-guide", kind: .guidance),
            LawResource(id: "ct-foic-faqs", title: "FOI Commission: FAQs",
                        link: "https://portal.ct.gov/foi/quick-links/faqs", kind: .guidance),
            LawResource(id: "ct-foic-filing", title: "Filing a complaint with the FOI Commission",
                        link: "https://portal.ct.gov/foi/misc/online-filing-complaints", kind: .appealBody),
            LawResource(id: "ct-foic-records-form", title: "Records Complaint Form (PDF)",
                        link: "https://portal.ct.gov/-/media/foi/forms/foi-complaint-form-records.pdf", kind: .form),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        File a notice of appeal with the Freedom of Information Commission \
        within 30 days of the denial, or of the deemed denial after 4 \
        business days. Its final decision can be appealed to Superior Court \
        within 45 days of mailing.
        """
    }

    var practiceNotes: [String] {
        [
            "The 4-business-day clock only requires a written denial or a response; production must then be prompt, judged by the volume and the agency's workload.",
            "There's no statewide portal: find each agency's FOI page or GovQA portal. Ask in writing to get copies (§ 1-212(a)).",
            "Copies cost at most 25¢ a page from state agencies and 50¢ from towns. Prepayment only at $10 or more; ask for a § 1-212(d) waiver if indigent or for the general welfare.",
            "A Saturday holiday is observed the Friday before. Lincoln Day (February 12) and Good Friday close state offices; the day after Thanksgiving doesn't.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = NortheastLawChecks.commonIssues(
            draft, officialTitle: "FOI officer", describeStandard: "clearly identify"
        )
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Copies have to be requested in writing.",
                suggestion: "In-person inspection needs no writing, but put a request for copies in writing (Conn. Gen. Stat. § 1-212(a))."
            ))
        }
        return issues
    }
}
