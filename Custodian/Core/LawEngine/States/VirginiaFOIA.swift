//
//  VirginiaFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Virginia Freedom of Information Act — Va. Code § 2.2-3700 et seq.
//  Research and sources: Docs/Jurisdictions/VA.md (verified 2026-11-30).
//

import Foundation

nonisolated struct VirginiaFOIA: PublicRecordsLaw {
    static let lawID = "us-va-foia"

    var id: String { Self.lawID }
    var displayName: String { "Virginia FOIA" }
    var statuteName: String { "Virginia Freedom of Information Act" }
    var citation: String { "Va. Code § 2.2-3700 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-VA", name: "Virginia", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "VFOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "FOIA Officer",
            denialTerm: "Denial",
            appealVenues: ["Virginia FOIA Council (advisory)", "General District or Circuit Court"]
        )
    }

    /// "Promptly, but in all cases within five working days of receiving a
    /// request" — § 2.2-3704(B). The day after receipt is day 1.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// Va. Code § 2.2-3300, weekend rule Saturday → Friday, Sunday → Monday;
    /// plus full-day closures the Governor orders, which § 1-210(F) makes
    /// legal holidays. Half-day grants are not closures.
    static let holidays = RuleBasedHolidayProvider(regionName: "Virginia", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King, Jr., Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Lee-Jackson Day", .offset(from: .nthWeekday(3, weekday: 2, month: 1), days: -3), years: .between(2000, 2019)),
        HolidayRule("George Washington Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2020)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day and Yorktown Victory Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Election Day", .generalElectionDay, years: .from(2020)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("State offices closed by the Governor", .explicit([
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
                id: "va-foia-agency-form",
                name: "Agency FOIA Request Form",
                summary: "Many public bodies offer a form or portal, but none may require it; a letter, email or even an oral request is valid (FOIA Council guidance).",
                isRequired: false
            ),
        ]
    }

    /// § 2.2-3704(B)(4): a written notice within the original five working
    /// days, stating why a response isn't practically possible, buys seven
    /// more work days (12 in total).
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "va-seven-day",
                name: "Response not practically possible",
                totalBusinessDays: 12,
                citation: "Va. Code § 2.2-3704(B)(4)",
                note: "The written notice must arrive within the original five working days and specify the conditions that make a response impossible. Seven more work days, 12 in total.",
                lateNoticeConsequence: "Without a timely response the request is deemed denied, a violation of the Act (Va. Code § 2.2-3704(E))."
            ),
            ExtensionTier(
                id: "va-criminal-investigative",
                name: "Criminal investigative files",
                totalBusinessDays: 65,
                citation: "Va. Code §§ 2.2-3704(B)(4), 2.2-3706.1",
                note: "For criminal investigative files of closed cases the extension is 60 work days after the original five."
            ),
        ]
    }

    /// § 2.2-3704(F) and (H): an advance cost estimate the requester asks
    /// for, and a deposit for charges likely over $200, stop the clock.
    var tollingRules: [TollingRule] {
        [
            TollingRule(
                id: "va-cost-estimate",
                name: "Advance cost estimate",
                citation: "Va. Code § 2.2-3704(F)",
                note: "The clock stops from your request for an estimate until you answer it. No answer within 30 days of the estimate and the request is deemed withdrawn."
            ),
            TollingRule(
                id: "va-deposit",
                name: "Deposit over $200",
                citation: "Va. Code § 2.2-3704(H)",
                note: "When charges are likely to exceed $200 the body may demand a deposit; the clock stops until you respond."
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "va-foia-council",
                name: "Virginia FOIA Council",
                summary: "Free, non-binding advisory opinion (Va. Code § 30-179). Not a prerequisite to suing.",
                filingWindow: nil,
                practiceNote: "Email foiacouncil@dls.virginia.gov. Public bodies that rely on a Council opinion are less exposed to penalties, so an opinion in your favour is leverage."
            ),
            AppealVenue(
                id: "va-mandamus",
                name: "Petition for mandamus or injunction",
                isCourt: true,
                summary: "General district or circuit court (for state agencies: where you live, or the City of Richmond), Va. Code § 2.2-3713. A petitioner who substantially prevails recovers attorney's fees.",
                filingWindow: nil,
                practiceNote: "Serve the public body a copy at least three working days before filing to get a hearing within seven days. The statute sets no filing deadline."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "va-foia-personnel", name: "Personnel information", citation: "Va. Code § 2.2-3705.1(1)", summary: "Personnel information concerning identifiable individuals."),
            ExemptionDescriptor(id: "va-foia-legal-advice", name: "Legal advice", citation: "Va. Code § 2.2-3705.1(2)", summary: "Written advice of legal counsel and attorney-client privileged records."),
            ExemptionDescriptor(id: "va-foia-work-product", name: "Legal work product", citation: "Va. Code § 2.2-3705.1(3)", summary: "Legal memoranda and work product for active or reasonably anticipated litigation."),
            ExemptionDescriptor(id: "va-foia-closed-meeting", name: "Closed-meeting records", citation: "Va. Code § 2.2-3705.1(5)", summary: "Records recorded in or compiled exclusively for a lawful closed meeting."),
            ExemptionDescriptor(id: "va-foia-contract-negotiation", name: "Contract negotiations", citation: "Va. Code § 2.2-3705.1(12)", summary: "Contract negotiation and award information before award."),
            ExemptionDescriptor(id: "va-foia-working-papers", name: "Working papers and correspondence", citation: "Va. Code § 2.2-3705.7(2)", summary: "Working papers and correspondence of the Governor, Attorney General, legislators, mayors and others."),
            ExemptionDescriptor(id: "va-foia-tax-returns", name: "Tax records", citation: "Va. Code § 2.2-3705.7(1)", summary: "State income, business and estate tax returns and confidential tax records."),
            ExemptionDescriptor(id: "va-foia-public-safety", name: "Public safety", citation: "Va. Code § 2.2-3705.2", summary: "Security plans, critical infrastructure and similar public-safety records."),
            ExemptionDescriptor(id: "va-foia-health", name: "Health and social services", citation: "Va. Code § 2.2-3705.5", summary: "Health and social-services records."),
            ExemptionDescriptor(id: "va-foia-trade-secrets", name: "Proprietary records and trade secrets", citation: "Va. Code § 2.2-3705.6", summary: "Proprietary information and trade secrets submitted to public bodies."),
            ExemptionDescriptor(id: "va-foia-criminal-investigative", name: "Criminal investigative files", citation: "Va. Code §§ 2.2-3706, 2.2-3706.1", summary: "Criminal investigative files; criminal incident information must still be released."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "va-statute", title: "Va. Code ch. 2.2-37",
                        link: "https://law.lis.virginia.gov/vacode/title2.2/chapter37/", kind: .statute),
            LawResource(id: "va-foia-officers", title: "FOIA Council: FOIA officer directory",
                        link: "https://foiaform.dls.virginia.gov/Home/Searchforms/0", kind: .portal),
            LawResource(id: "va-sample-letters", title: "FOIA Council: sample letters",
                        link: "https://foiacouncil.dls.virginia.gov/sample%20letters/welcome.htm", kind: .form),
            LawResource(id: "va-foia-council", title: "FOIA Council",
                        link: "https://foiacouncil.dls.virginia.gov/FOIAcouncil.htm", kind: .appealBody),
            LawResource(id: "va-advisory-opinions", title: "FOIA Council: advisory opinions",
                        link: "https://foiacouncil.dls.virginia.gov/ops/welcome.htm", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Virginia has no administrative appeal. Failing to respond within five \
        working days is itself a deemed denial (§ 2.2-3704(E)). You can ask the \
        FOIA Council for a free advisory opinion, and you can petition the \
        general district or circuit court for mandamus or an injunction \
        (§ 2.2-3713); serve the petition three working days before filing to \
        get a hearing within seven days. A petitioner who substantially \
        prevails recovers attorney's fees.
        """
    }

    var practiceNotes: [String] {
        [
            "Virginia opens records only to Virginia citizens and to media that circulate or broadcast in Virginia (§ 2.2-3704(A), upheld in McBurney v. Young, 569 U.S. 221 (2013)). State your citizenship.",
            "Asking for an advance cost estimate pauses the clock, and the request is withdrawn if you don't answer the estimate within 30 days (§ 2.2-3704(F)). Charges likely over $200 can require a deposit, which also pauses it (§ 2.2-3704(H)).",
            "Day 5 is the hard deadline unless a written extension letter arrived by then; with it, day 12. Silence is a deemed denial (§ 2.2-3704(E)).",
            "Agencies may require your name and legal address (§ 2.2-3704(A)), but no purpose and no particular form.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "FOIA officer")
        if let residency = CommonRequestChecks.residencyReminder(
            draft,
            stateName: "Virginia",
            rule: "opens records only to its citizens and to media serving the state.",
            citation: "Va. Code § 2.2-3704(A)"
        ) {
            issues.append(residency)
        }
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "Virginia FOIA") {
            issues.append(questions)
        }
        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request would go out without your name.",
                suggestion: "Virginia custodians may require your name and legal address before processing (§ 2.2-3704(A)). Add your name in Settings → Requester."
            ))
        }
        return issues
    }
}
