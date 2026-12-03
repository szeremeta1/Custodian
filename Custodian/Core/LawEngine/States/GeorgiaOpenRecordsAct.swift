//
//  GeorgiaOpenRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Georgia Open Records Act — O.C.G.A. § 50-18-70 et seq.
//  Research and sources: Docs/Jurisdictions/GA.md (verified 2026-11-30).
//

import Foundation

nonisolated struct GeorgiaOpenRecordsAct: PublicRecordsLaw {
    static let lawID = "us-ga-ora"

    var id: String { Self.lawID }
    var displayName: String { "Georgia Open Records Act" }
    var citation: String { "O.C.G.A. § 50-18-70 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-GA", name: "Georgia", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "ORA",
            requestNoun: "Open Records Request",
            custodianTitle: "Open Records Officer",
            denialTerm: "Withholding",
            appealVenues: ["Attorney General Mediation", "Superior Court"]
        )
    }

    /// Records are due "within a reasonable amount of time not to exceed
    /// three business days of receipt"; if they can't be ready, a
    /// description and timeline are due within those three days —
    /// § 50-18-71(b)(1)(A).
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// O.C.G.A. § 1-4-1: the Governor closes state offices on exactly 13
    /// days a year. The federal days are fixed; Washington's Birthday is
    /// moved to the holiday season and two "State Holiday" days are set
    /// each year, so those are listed from the published schedules
    /// (georgia.gov). Years outside the published schedules keep the
    /// eleven fixed days and the Friday after Thanksgiving.
    static let holidays = RuleBasedHolidayProvider(regionName: "Georgia", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King, Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2022)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("State Holiday", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("State Holiday", .explicit([
            HolidayExplicitDate(year: 2025, month: 4, day: 18),
            HolidayExplicitDate(year: 2026, month: 4, day: 3),
        ]), observance: .none),
        HolidayRule("Washington's Birthday (observed)", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 26),
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ga-ora-written-request",
                name: "Written Request to the Open Records Officer",
                summary: "Oral requests are allowed, but only written ones can be enforced in court (§ 50-18-71(b)(3)). If the agency has published a designated officer, the clock starts when that officer receives it.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ga-ag-mediation",
                name: "Attorney General Mediation",
                summary: "Free, informal Open Government Mediation Program, mainly for local governments. Complaints become open records.",
                filingWindow: nil,
                practiceNote: "File online at law.georgia.gov. Mediation doesn't bar a later lawsuit."
            ),
            AppealVenue(
                id: "ga-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Action by any person, or by the Attorney General, to enforce the Act (§ 50-18-73). Fees are awarded when the agency acted without substantial justification.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Knowing and willful failures to meet the time limits carry fines of up to $1,000, and $2,500 for repeats within 12 months (§ 50-18-74)."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ga-ora-federal-law", name: "Confidential under federal law", citation: "O.C.G.A. § 50-18-72(a)(1)", summary: "Records federal law requires to be kept confidential."),
            ExemptionDescriptor(id: "ga-ora-medical-privacy", name: "Medical records and privacy", citation: "O.C.G.A. § 50-18-72(a)(2)", summary: "Medical or veterinary records and similar files whose disclosure would invade personal privacy."),
            ExemptionDescriptor(id: "ga-ora-pending-investigation", name: "Pending investigation or prosecution", citation: "O.C.G.A. § 50-18-72(a)(4)", summary: "Law-enforcement and prosecution records of pending matters; initial incident and arrest reports stay public."),
            ExemptionDescriptor(id: "ga-ora-accident-reports", name: "Motor vehicle accident reports", citation: "O.C.G.A. § 50-18-72(a)(5)", summary: "Accident reports, except to requesters who give a statement of need."),
            ExemptionDescriptor(id: "ga-ora-hiring-evaluations", name: "Hiring evaluations", citation: "O.C.G.A. § 50-18-72(a)(7)", summary: "Confidential evaluations for hiring or appointment."),
            ExemptionDescriptor(id: "ga-ora-appraisals", name: "Real estate appraisals", citation: "O.C.G.A. § 50-18-72(a)(9)", summary: "Appraisals and estimates for an acquisition until it is completed or abandoned."),
            ExemptionDescriptor(id: "ga-ora-sealed-bids", name: "Pending sealed bids", citation: "O.C.G.A. § 50-18-72(a)(10)", summary: "Sealed bids and proposals until award or termination."),
            ExemptionDescriptor(id: "ga-ora-personal-identifiers", name: "Personal identifiers", citation: "O.C.G.A. § 50-18-72(a)(20)(A)", summary: "Social security, bank and card numbers, birth dates and similar identifiers."),
            ExemptionDescriptor(id: "ga-ora-employee-home-info", name: "Employee home information", citation: "O.C.G.A. § 50-18-72(a)(21)", summary: "Public employees' home addresses and personal phone numbers."),
            ExemptionDescriptor(id: "ga-ora-security-plans", name: "Security plans", citation: "O.C.G.A. § 50-18-72(a)(25)(A)(i)", summary: "Security plans and critical-infrastructure vulnerabilities."),
            ExemptionDescriptor(id: "ga-ora-trade-secrets", name: "Trade secrets", citation: "O.C.G.A. § 50-18-72(a)(34)", summary: "Trade secrets submitted with an affidavit."),
            ExemptionDescriptor(id: "ga-ora-attorney-client", name: "Attorney-client privilege", citation: "O.C.G.A. § 50-18-72(a)(41)", summary: "Privileged attorney-client communications."),
            ExemptionDescriptor(id: "ga-ora-work-product", name: "Attorney work product", citation: "O.C.G.A. § 50-18-72(a)(42)", summary: "Attorney work product."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ga-statute", title: "Open Records Act (Attorney General's text)",
                        link: "https://law.georgia.gov/documents/open-records-act", kind: .statute),
            LawResource(id: "ga-citizens-guide", title: "Attorney General: Citizen's Guide to Open Government",
                        link: "https://law.georgia.gov/document/document/citizens-guide-open-government/download", kind: .guidance),
            LawResource(id: "ga-mediation-complaint", title: "Attorney General: Open Government complaint",
                        link: "https://law.georgia.gov/key-issues/open-government/open-government-complaint", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Georgia has no administrative appeal. Within three business days the \
        agency must produce the records, or describe them with a timeline, \
        cite the exact Code section for anything withheld, and estimate costs \
        over $25. To enforce, sue in superior court (§ 50-18-73), which works \
        only for written requests; fees are awarded if the agency lacked \
        substantial justification. The Attorney General's free mediation \
        program handles complaints about local governments.
        """
    }

    var practiceNotes: [String] {
        [
            "Put it in writing and send it to the agency's designated open records officer: oral requests can't be enforced (§ 50-18-71(b)(3)).",
            "Everything is due in three business days: the records, or a description and timeline, any exemption citations and any cost estimate over $25 (§ 50-18-71(b), (d)).",
            "Pre-approve fees (e.g. \u{201C}up to $25 without further approval\u{201D}) to avoid an estimate pause. Copies are 10¢ a page; labor at the lowest-paid qualified employee's rate, with the first quarter hour free (§ 50-18-71(c)).",
            "Any person may ask; no residency or purpose is required. Since SB 12 (2025), address the agency's custodian, not a contractor that holds its records.",
            "If you are suing the agency, copy its counsel of record on any request (§ 50-18-71(e)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "open records officer")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Open Records Act") {
            issues.append(questions)
        }
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Only written requests can be enforced in court.",
                suggestion: "Hand over a written request, or email it, so the Act's remedies apply (O.C.G.A. § 50-18-71(b)(3))."
            ))
        }
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if CommonRequestChecks.containsAny(lowered, of: ["accident report", "crash report"]) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Accident reports require a statement of need.",
                suggestion: "Say why you are entitled to the report under O.C.G.A. § 50-18-72(a)(5), e.g. as a party or a news organization."
            ))
        }
        return issues
    }
}
