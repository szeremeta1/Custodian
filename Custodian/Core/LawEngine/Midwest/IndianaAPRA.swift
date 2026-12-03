//
//  IndianaAPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Indiana Access to Public Records Act — IC 5-14-3, as amended by HEA
//  1360 (P.L. 97-2026, effective July 1, 2026). Research, sources and
//  verification dates: Docs/Jurisdictions/IN.md.
//

import Foundation

nonisolated struct IndianaAPRA: PublicRecordsLaw {
    static let lawID = "us-in-apra"

    var id: String { Self.lawID }
    var displayName: String { "Indiana APRA" }
    var statuteName: String { "Indiana Access to Public Records Act" }
    var citation: String { "IC 5-14-3" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-IN", name: "Indiana", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "APRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Public Records Officer",
            denialTerm: "Denial of Disclosure",
            appealVenues: ["Public Access Counselor", "Court"]
        )
    }

    /// IC 5-14-3-9(c): a request by mail, fax or electronic portal (and
    /// email, in the Public Access Counselor's practice) is denied if the
    /// agency doesn't respond within seven days of receipt. In-person and
    /// phone requests have 24 hours. This is a deadline to respond, not to
    /// produce: records are due within a reasonable time. "Days" isn't
    /// defined, so these are calendar days.
    var responsePeriod: ResponsePeriod { .calendarDays(7) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.indiana }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .fax, .inPerson]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "in-agency-request-form",
                name: "Agency Request Form or Portal",
                summary: "An agency may require its own form or portal (IC 5-14-3-3(a)(2)).",
                isRequired: false
            ),
            FormDescriptor(
                id: "in-pac-formal-complaint",
                name: "Public Access Counselor Formal Complaint",
                summary: "The Public Access Counselor’s complaint form (IC 5-14-5).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "in-pac-complaint",
                name: "Public Access Counselor",
                summary: "A formal complaint to the Public Access Counselor, who issues an advisory opinion within 30 days (7 with priority status). Attorney fees in court generally require going to the counselor first.",
                filingWindow: .calendarDays(30),
                practiceNote: "Due within 30 days of the denial (IC 5-14-5-7)."
            ),
            AppealVenue(
                id: "in-court",
                name: "Court",
                isCourt: true,
                summary: "An action to compel disclosure (IC 5-14-3-9). The agency bears the burden of proof.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Get a counselor’s informal response or advisory opinion first if you want attorney fees."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "in-4a1", name: "Confidential by state statute", citation: "IC 5-14-3-4(a)(1)",
                                summary: "Records declared confidential by state statute."),
            ExemptionDescriptor(id: "in-4a3", name: "Confidential by federal law", citation: "IC 5-14-3-4(a)(3)",
                                summary: "Records required to be kept confidential by federal law."),
            ExemptionDescriptor(id: "in-4a4", name: "Trade secrets", citation: "IC 5-14-3-4(a)(4)",
                                summary: "Records containing trade secrets."),
            ExemptionDescriptor(id: "in-4b1", name: "Investigatory records", citation: "IC 5-14-3-4(b)(1)",
                                summary: "Investigatory records of law enforcement agencies, withheld at the agency’s discretion."),
            ExemptionDescriptor(id: "in-4b2", name: "Attorney work product", citation: "IC 5-14-3-4(b)(2)",
                                summary: "Work product of an attorney representing the agency."),
            ExemptionDescriptor(id: "in-4b6", name: "Deliberative material", citation: "IC 5-14-3-4(b)(6)",
                                summary: "Advisory or deliberative material expressing opinion, communicated for decision making."),
            ExemptionDescriptor(id: "in-4b7", name: "Personal notes", citation: "IC 5-14-3-4(b)(7)",
                                summary: "Diaries, journals and other personal notes."),
            ExemptionDescriptor(id: "in-4b8", name: "Personnel files", citation: "IC 5-14-3-4(b)(8)",
                                summary: "Personnel files, except name, compensation, title, dates and the final action of discipline."),
            ExemptionDescriptor(id: "in-4b19", name: "Public safety vulnerabilities", citation: "IC 5-14-3-4(b)(19)",
                                summary: "Records reasonably likely to expose a vulnerability to terrorist attack."),
            ExemptionDescriptor(id: "in-4e", name: "Duplicates discovery", citation: "IC 5-14-3-4(e)",
                                summary: "Since July 1, 2026, a request from a litigant that duplicates a discovery request."),
        ]
    }

    var appealGuidance: String {
        """
        A request is denied if the agency doesn’t respond within seven days \
        (24 hours in person or by phone). File a formal complaint with the \
        Public Access Counselor within 30 days of the denial; the counselor \
        issues an advisory opinion within 30 days. You can also sue, but \
        attorney fees generally require going to the counselor first.
        """
    }

    var practiceNotes: [String] {
        [
            "The seven-day clock is for a response, not the records. Expect records “within a reasonable time” after that.",
            "In person or by phone, the agency has 24 hours to respond.",
            "Since July 1, 2026 agencies may delay out-of-state and automated requests (IC 5-14-3-8.1) and charge a supplemental fee of up to $0.25 a page or $25 an hour.",
            "Describe the records with reasonable particularity, and use the agency’s form or portal if it requires one.",
            "State offices close for Good Friday and on election days, but not on Juneteenth.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "public records officer")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "APRA") { issues.append(questions) }

        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "In person, the agency must respond within 24 hours.",
                suggestion: "Custodian counts the seven-day written-request clock; set the due date by hand for an in-person or phone request."
            ))
        }

        return issues
    }
}
