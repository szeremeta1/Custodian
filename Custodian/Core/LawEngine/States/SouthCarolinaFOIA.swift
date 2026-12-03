//
//  SouthCarolinaFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  South Carolina Freedom of Information Act — S.C. Code § 30-4-10 et seq.
//  Research and sources: Docs/Jurisdictions/SC.md (verified 2026-11-30).
//

import Foundation

nonisolated struct SouthCarolinaFOIA: PublicRecordsLaw {
    static let lawID = "us-sc-foia"

    var id: String { Self.lawID }
    var displayName: String { "South Carolina FOIA" }
    var statuteName: String { "South Carolina Freedom of Information Act" }
    var citation: String { "S.C. Code Ann. § 30-4-10 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-SC", name: "South Carolina", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "SC FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "FOIA Officer",
            denialTerm: "Denial",
            appealVenues: ["Circuit Court"]
        )
    }

    /// A written determination is due "within ten days (excepting
    /// Saturdays, Sundays, and legal public holidays) of the receipt of the
    /// request" — § 30-4-30(C). Records older than 24 months get 20 such
    /// days (see `extensionTiers`).
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// S.C. Code § 53-5-10, observed under § 53-5-30 (Saturday → Friday,
    /// Sunday → Monday). The day after Christmas moves to the following
    /// Monday when it falls on a weekend, as in the 2026 state calendar
    /// (Saturday, December 26 → Monday, December 28), because the Friday
    /// before is already Christmas.
    static let holidays = RuleBasedHolidayProvider(regionName: "South Carolina", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King, Jr. Day", .nthWeekday(3, weekday: 2, month: 1), years: .from(2000)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Confederate Memorial Day", .fixed(month: 5, day: 10), years: .from(2000)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas Eve", .fixed(month: 12, day: 24), years: .from(2009)),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("Day after Christmas", .fixed(month: 12, day: 26), observance: .followingMonday),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .fax, .inPerson]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "sc-foia-written-request",
                name: "Written Request",
                summary: "The 10-day clock runs only on a written request. No form is required; email works. Minutes, recent crime reports and jail rosters can be seen in person without one (§ 30-4-30(D)).",
                isRequired: true
            ),
        ]
    }

    /// § 30-4-30(C): the longer clock for old records applies by law, not
    /// by the agency's choice, so no notice is required.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "sc-records-over-24-months",
                name: "Records more than 24 months old",
                totalBusinessDays: 20,
                citation: "S.C. Code Ann. § 30-4-30(C)",
                note: "If any record was more than 24 months old when you asked, the determination is due in 20 business days and production within 35 calendar days of it.",
                requiresNoticeWithinOriginalWindow: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "sc-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "Declaratory judgment or injunction (§ 30-4-100(A)), with an initial hearing within 10 days of service and a final ruling targeted within six months. The court may award attorney's fees to a prevailing party.",
                filingWindow: .calendarDays(365),
                practiceNote: "File within one year of the violation, or one year after a public vote in public session if later; Custodian counts the year as 365 days, which is never later than the real deadline. The statute gives the action to \u{201C}a citizen of the State\u{201D}: a non-resident should consider a South Carolina co-plaintiff."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "sc-foia-trade-secrets", name: "Trade secrets", citation: "S.C. Code Ann. § 30-4-40(a)(1)", summary: "Trade secrets and certain proprietary business information."),
            ExemptionDescriptor(id: "sc-foia-privacy", name: "Unreasonable invasion of privacy", citation: "S.C. Code Ann. § 30-4-40(a)(2)", summary: "Personal information whose disclosure would be an unreasonable invasion of privacy."),
            ExemptionDescriptor(id: "sc-foia-law-enforcement", name: "Law-enforcement records", citation: "S.C. Code Ann. § 30-4-40(a)(3)", summary: "Records whose release would interfere with an investigation, a fair trial, confidential sources and similar harms."),
            ExemptionDescriptor(id: "sc-foia-statutory", name: "Exempt by other law", citation: "S.C. Code Ann. § 30-4-40(a)(4)", summary: "Matters specifically exempted by statute or law."),
            ExemptionDescriptor(id: "sc-foia-contracts", name: "Proposed contracts and property", citation: "S.C. Code Ann. § 30-4-40(a)(5)", summary: "Documents incidental to proposed contracts and property transactions."),
            ExemptionDescriptor(id: "sc-foia-compensation", name: "Employee compensation", citation: "S.C. Code Ann. § 30-4-40(a)(6)", summary: "Employee compensation information, except the salary disclosures the statute lists."),
            ExemptionDescriptor(id: "sc-foia-legal-counsel", name: "Legal counsel", citation: "S.C. Code Ann. § 30-4-40(a)(7)", summary: "Correspondence and work product of legal counsel; attorney-client privilege."),
            ExemptionDescriptor(id: "sc-foia-legislative-papers", name: "Legislative working papers", citation: "S.C. Code Ann. § 30-4-40(a)(8)", summary: "Memoranda, correspondence and working papers of legislators and their staff."),
            ExemptionDescriptor(id: "sc-foia-economic-dev", name: "Economic development", citation: "S.C. Code Ann. § 30-4-40(a)(9)", summary: "Economic-development recruitment materials, with incentive exceptions."),
            ExemptionDescriptor(id: "sc-foia-job-search", name: "Job applicants", citation: "S.C. Code Ann. § 30-4-40(a)(13)", summary: "Job-search materials, except those of the final three applicants."),
            ExemptionDescriptor(id: "sc-foia-autopsy", name: "Autopsy recordings", citation: "S.C. Code Ann. § 30-4-40(a)(18)", summary: "Autopsy photographs, video and audio."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "sc-statute", title: "S.C. Code Ann. tit. 30, ch. 4",
                        link: "https://www.scstatehouse.gov/code/t30c004.php", kind: .statute),
            LawResource(id: "sc-ag-foia", title: "Attorney General: Freedom of Information Act",
                        link: "https://www.scag.gov/freedom-of-information-act-foia", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        South Carolina has no administrative appeal. A missed determination \
        deadline means the request is deemed approved (§ 30-4-30(C)), so \
        demand production rather than treating silence as a denial. To \
        enforce, file in circuit court for a declaratory judgment or \
        injunction within one year (§ 30-4-100); the court may award \
        attorney's fees and a $500 fine for arbitrary violations (§ 30-4-110).
        """
    }

    var practiceNotes: [String] {
        [
            "Two clocks: a written determination within 10 business days (20 if any record is over 24 months old), then the records within 30 calendar days of that determination (35 for old records), counted from the deposit if one is required.",
            "Silence by the deadline means the request is approved, not denied; exemptions are not waived, though.",
            "Ask for electronic delivery: there is no copy charge for records transmitted electronically, and no fee for reviewing records for exemptions (§ 30-4-30(B)).",
            "An agency may demand a deposit of up to 25% of the estimated cost before searching (§ 30-4-30(B)).",
            "People serving a sentence in a correctional facility have no right of access (§ 30-4-30(A)(1)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "FOIA officer")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "South Carolina FOIA") {
            issues.append(questions)
        }
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Only a written request starts the 10-business-day clock.",
                suggestion: "Hand in a written request (or email it) so the deadline runs (§ 30-4-30(C))."
            ))
        }
        return issues
    }
}
