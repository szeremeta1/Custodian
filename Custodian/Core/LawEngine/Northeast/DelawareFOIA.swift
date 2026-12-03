//
//  DelawareFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Delaware Freedom of Information Act provider — 29 Del. C. §§ 10001–
//  10007. Research brief with sources: Docs/Jurisdictions/DE.md.
//

import Foundation

nonisolated struct DelawareFOIA: PublicRecordsLaw {
    static let lawID = "us-de-foia"

    var id: String { Self.lawID }
    var displayName: String { "Delaware FOIA" }
    var statuteName: String { "Delaware Freedom of Information Act" }
    var citation: String { "29 Del. C. § 10001 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-DE", name: "Delaware", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Delaware FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "FOIA Coordinator",
            denialTerm: "Denial",
            appealVenues: [
                "Chief Deputy Attorney General",
                "Superior Court",
            ]
        )
    }

    /// "As soon as possible, but in any event within 15 business days after
    /// the receipt thereof" — § 10003(h)(1).
    var responsePeriod: ResponsePeriod { .businessDays(15) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.delaware }

    var submissionMethods: [SubmissionMethod] { [.portal, .email, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "de-foia-request-form",
                name: "FOIA Request Form",
                summary: "The Attorney General's standard form. Optional: a request that otherwise complies can't be denied for not using it (§ 10003(f)(1)).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "de-attorney-general",
                name: "Chief Deputy Attorney General",
                summary: "Petition the Department of Justice to determine whether FOIA was violated (§ 10005(b), (e)). Required before suing a state executive agency; optional for counties, municipalities and school districts.",
                filingWindow: .calendarDays(60),
                practiceNote: "Within 60 days of the denial (the statute doesn't say calendar or business days; count calendar days to be safe). Email opengovernment@delaware.gov with the request and response; anonymous petitions aren't accepted. A determination is due within 20 business days under the Department's rules. A petition doesn't stop the 60-day clock for suing a local body."
            ),
            AppealVenue(
                id: "de-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Suit against a local public body within 60 days of the denial, or an on-the-record appeal of the Attorney General's determination within 60 days of it (§ 10005(b)).",
                filingWindow: .calendarDays(60),
                practiceNote: "The window shown runs from the denial, which is right for a suit against a local body. An appeal of the Attorney General's determination runs 60 days from that determination instead."
            ),
        ]
    }

    /// § 10003(h)(1) lets the body take more time for voluminous records,
    /// legal advice or archived records with a good-faith estimate, but
    /// sets no cap — so there's no fixed tier; record the estimate as a
    /// custom extension date.
    var extensionTiers: [ExtensionTier] { [] }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "de-o1", name: "(1) Personnel, medical and pupil files", citation: "29 Del. C. § 10002(o)(1)"),
            ExemptionDescriptor(id: "de-o2", name: "(2) Trade secrets and commercial information", citation: "29 Del. C. § 10002(o)(2)"),
            ExemptionDescriptor(id: "de-o3", name: "(3) Investigatory files", citation: "29 Del. C. § 10002(o)(3)"),
            ExemptionDescriptor(id: "de-o4", name: "(4) Criminal files (privacy)", citation: "29 Del. C. § 10002(o)(4)"),
            ExemptionDescriptor(id: "de-o5", name: "(5) Intelligence files", citation: "29 Del. C. § 10002(o)(5)"),
            ExemptionDescriptor(id: "de-o6", name: "(6) Exempt by statute or common law", citation: "29 Del. C. § 10002(o)(6)",
                                summary: "Including privileges such as attorney-client."),
            ExemptionDescriptor(id: "de-o8", name: "(8) Collective bargaining", citation: "29 Del. C. § 10002(o)(8)"),
            ExemptionDescriptor(id: "de-o9", name: "(9) Pending or potential litigation", citation: "29 Del. C. § 10002(o)(9)"),
            ExemptionDescriptor(id: "de-o10", name: "(10) Executive session records", citation: "29 Del. C. § 10002(o)(10)"),
            ExemptionDescriptor(id: "de-o16", name: "(16) General Assembly emails", citation: "29 Del. C. § 10002(o)(16)"),
            ExemptionDescriptor(id: "de-o17", name: "(17) Security-sensitive records", citation: "29 Del. C. § 10002(o)(17)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "de-statute", title: "29 Del. C. ch. 100",
                        link: "https://delcode.delaware.gov/title29/c100/index.html", kind: .statute),
            LawResource(id: "de-agency-forms", title: "Delaware.gov agency FOIA request forms",
                        link: "https://delaware.gov/help/foia_request.shtml", kind: .portal),
            LawResource(id: "de-request-form", title: "FOIA Request Form (PDF)",
                        link: "https://delaware.gov/forms/foia_request_form.pdf", kind: .form),
            LawResource(id: "de-coordinators", title: "FOIA coordinators",
                        link: "https://delaware.gov/foia-coordinators/", kind: .guidance),
            LawResource(id: "de-doj-open-government", title: "Department of Justice: Open Government",
                        link: "https://attorneygeneral.delaware.gov/executive/open-government/", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Against a state executive agency, petition the Chief Deputy Attorney \
        General within 60 days of the denial before going to court; the \
        determination can be appealed to Superior Court within 60 days. \
        Against a county, city or school district, sue within 60 days of the \
        denial, with or without an Attorney General petition.
        """
    }

    var practiceNotes: [String] {
        [
            "Describe the records with dates, parties, record types and subject matter so they can be found with reasonable effort (§ 10003(f)(2)).",
            "Good Friday, the day after Thanksgiving and even-year Election Days are Delaware holidays; Presidents' Day and Columbus Day are not.",
            "If the body needs more time it must cite voluminous records, legal advice or archived records and give a good-faith estimate; there is no cap, so follow up at the estimate.",
            "The first 20 black-and-white pages are free; staff-time fees start after one hour and need an itemized estimate first (§ 10003(m)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = NortheastLawChecks.commonIssues(
            draft, officialTitle: "FOIA Coordinator", describeStandard: "describe in sufficient detail to locate with reasonable effort"
        )
        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request would go out without your name.",
                suggestion: "The standard form asks for a name and mailing address, and the Attorney General won't accept an anonymous petition if you need to appeal."
            ))
        }
        return issues
    }
}
