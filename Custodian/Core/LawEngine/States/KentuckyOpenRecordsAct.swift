//
//  KentuckyOpenRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Kentucky Open Records Act — KRS 61.870 to 61.884.
//  Research and sources: Docs/Jurisdictions/KY.md (verified 2026-11-30).
//

import Foundation

nonisolated struct KentuckyOpenRecordsAct: PublicRecordsLaw {
    static let lawID = "us-ky-ora"

    var id: String { Self.lawID }
    var displayName: String { "Kentucky Open Records Act" }
    var citation: String { "KRS 61.870 to 61.884" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-KY", name: "Kentucky", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "ORA",
            requestNoun: "Open Records Request",
            custodianTitle: "Official Custodian",
            denialTerm: "Denial",
            appealVenues: ["Attorney General", "Circuit Court"]
        )
    }

    /// A written determination is due "within five (5) days, excepting
    /// Saturdays, Sundays, and legal holidays, after the receipt" — KRS
    /// 61.880(1), as amended by 2021 HB 312.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// State-office closures under KRS 18A.190 (Saturday → Friday, Sunday →
    /// Monday), plus Juneteenth by executive order. The statute gives an
    /// extra day at New Year's, Thanksgiving and Christmas, which the
    /// Personnel Cabinet sets each year; those are listed from its memos.
    /// Good Friday is a half day and counts as a business day. The longer
    /// KRS 2.110 list includes days offices stay open and is not used.
    static let holidays = RuleBasedHolidayProvider(regionName: "Kentucky", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King, Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2024)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Presidential Election Day", .generalElectionDay, years: .every(4, from: 2024)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("New Year's extra day", .explicit([
            HolidayExplicitDate(year: 2024, month: 12, day: 31),
            HolidayExplicitDate(year: 2026, month: 1, day: 2),
            HolidayExplicitDate(year: 2027, month: 12, day: 30),
        ]), observance: .none),
        HolidayRule("New Year's extra day", .explicit([
            HolidayExplicitDate(year: 2026, month: 12, day: 31),
        ]), observance: .none),
        HolidayRule("Christmas extra day", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 26),
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
            HolidayExplicitDate(year: 2027, month: 12, day: 23),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .mail, .fax, .inPerson]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ky-ora-standard-form",
                name: "Standardized Open Records Request Form (AG)",
                summary: "Agencies must accept the Attorney General's standardized form and can't reject a request for not using their own (KRS 61.872(2)(c)). The request must be written, signed and state how you are a Kentucky resident.",
                isRequired: false
            ),
            FormDescriptor(
                id: "ky-ora-commercial-certification",
                name: "Commercial Purpose Statement",
                summary: "Records sought for a commercial purpose must say so; the agency can charge more and require a contract (KRS 61.874(4)).",
                isRequired: false
            ),
        ]
    }

    /// KRS 61.872(5): a record in active use, in storage or otherwise
    /// unavailable may be produced later only with a detailed explanation
    /// and the earliest date it will be available. No cap, so it is
    /// recorded as the agency's own date.
    var extensionTiers: [ExtensionTier] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ky-ag-appeal",
                name: "Attorney General",
                summary: "Send the AG your written request and the agency's response (or just the request if it didn't answer). The AG decides within 20 business days, extendable by 30 work days (KRS 61.880(2)).",
                filingWindow: nil,
                practiceNote: "Email oagappeals@ky.gov. There is no filing deadline for open-records appeals except for inmates. An AG decision not appealed has the force of law."
            ),
            AppealVenue(
                id: "ky-circuit-court-appeal",
                name: "Circuit Court (appeal of AG decision)",
                isCourt: true,
                summary: "Any party may appeal the Attorney General's decision to circuit court, reviewed de novo (KRS 61.880(5), 61.882).",
                filingWindow: .calendarDays(30),
                practiceNote: "Thirty days from the day the AG renders the decision. Measure this window from the AG's decision date, not the agency's denial."
            ),
            AppealVenue(
                id: "ky-circuit-court",
                name: "Circuit Court (direct action)",
                isCourt: true,
                summary: "Sue directly without going to the AG (KRS 61.882). Fees plus up to $25 a day if records were willfully withheld.",
                filingWindow: nil,
                practiceNote: "Venue: the county of the agency's principal place of business or where the record is kept."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ky-ora-61.878-1a", name: "Personal privacy", citation: "KRS 61.878(1)(a)", summary: "Personal information whose disclosure is a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "ky-ora-61.878-1c", name: "Confidential commercial information", citation: "KRS 61.878(1)(c)", summary: "Proprietary records that would give competitors an unfair advantage."),
            ExemptionDescriptor(id: "ky-ora-61.878-1f", name: "Appraisals", citation: "KRS 61.878(1)(f)", summary: "Real estate appraisals and estimates until the acquisition is complete."),
            ExemptionDescriptor(id: "ky-ora-61.878-1h", name: "Law enforcement", citation: "KRS 61.878(1)(h)", summary: "Records whose disclosure could pose an articulable risk of harm to the agency or its investigation (loosened by 2025 HB 520)."),
            ExemptionDescriptor(id: "ky-ora-61.878-1i", name: "Preliminary drafts and notes", citation: "KRS 61.878(1)(i)", summary: "Preliminary drafts, notes and correspondence with private individuals."),
            ExemptionDescriptor(id: "ky-ora-61.878-1j", name: "Preliminary recommendations", citation: "KRS 61.878(1)(j)", summary: "Preliminary recommendations and memoranda expressing opinions."),
            ExemptionDescriptor(id: "ky-ora-61.878-1k", name: "Federal law", citation: "KRS 61.878(1)(k)", summary: "Records whose disclosure federal law prohibits."),
            ExemptionDescriptor(id: "ky-ora-61.878-1l", name: "Confidential by statute", citation: "KRS 61.878(1)(l)", summary: "Records made confidential by an act of the General Assembly."),
            ExemptionDescriptor(id: "ky-ora-61.878-1m", name: "Public safety vulnerabilities", citation: "KRS 61.878(1)(m)", summary: "Terrorism and public-safety vulnerability records."),
            ExemptionDescriptor(id: "ky-ora-61.878-1o", name: "Procurement", citation: "KRS 61.878(1)(o)", summary: "Procurement records until award or cancellation."),
            ExemptionDescriptor(id: "ky-ora-61.878-1s", name: "Purely personal communications", citation: "KRS 61.878(1)(s)", summary: "Communications of a purely personal nature unrelated to any governmental function."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ky-statute", title: "KRS 61.870 to 61.884",
                        link: "https://apps.legislature.ky.gov/LAW/STATUTES/chapter.aspx?id=37294", kind: .statute),
            LawResource(id: "ky-ag-form", title: "Attorney General: Standardized Open Records Request Form (PDF)",
                        link: "https://www.ag.ky.gov/Open%20Records%20Advisory/2021_Standardized_Open_Records_Request_Form_V3.pdf", kind: .form),
            LawResource(id: "ky-ag-orom", title: "Attorney General: Open Records and Open Meetings",
                        link: "https://ag.ky.gov/resources/orom", kind: .appealBody),
            LawResource(id: "ky-ag-guide", title: "Attorney General: 2025 Open Records and Meetings Guide (PDF)",
                        link: "https://www.ag.ky.gov/Press%20Release%20Attachments/2025%20Open%20Records%20Open%20Meetings%20Guide.pdf", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Within five business days the agency must decide in writing, citing \
        the exception and explaining how it applies (KRS 61.880(1)). Appeal a \
        denial, or silence, to the Attorney General by sending your request \
        and any response to oagappeals@ky.gov; the AG decides within 20 \
        business days. Either side may take the AG's decision to circuit court \
        within 30 days. You can also sue directly under KRS 61.882.
        """
    }

    var practiceNotes: [String] {
        [
            "Only Kentucky residents have a right of access, a term that includes people and businesses in the state, property owners, people who work in Kentucky and news-gathering organizations (KRS 61.870(10)). Say which applies.",
            "The request must be written and signed with your printed name (KRS 61.872(2)(a)). Email to the agency's posted records address counts.",
            "A record in use or in storage can be delayed only with a detailed explanation and the earliest date it will be ready (KRS 61.872(5)).",
            "Commercial use must be disclosed and costs more (KRS 61.874(4)); news and litigation use aren't commercial.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "official custodian")
        if let residency = CommonRequestChecks.residencyReminder(
            draft,
            stateName: "Kentucky",
            rule: "opens records only to residents of the Commonwealth.",
            citation: "KRS 61.870(10), 61.872(2)(a)"
        ) {
            issues.append(residency)
        }
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Open Records Act") {
            issues.append(questions)
        }
        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "Kentucky requests must be signed with your printed name.",
                suggestion: "Add your name in Settings → Requester (KRS 61.872(2)(a))."
            ))
        }
        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Commercial use must be disclosed.",
                suggestion: "State the commercial purpose; the agency can charge reasonable fees and require a contract (KRS 61.874(4))."
            ))
        }
        return issues
    }
}
