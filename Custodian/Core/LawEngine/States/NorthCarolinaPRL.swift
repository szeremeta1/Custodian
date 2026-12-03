//
//  NorthCarolinaPRL.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  North Carolina Public Records Law — N.C. Gen. Stat. ch. 132.
//  Research and sources: Docs/Jurisdictions/NC.md (verified 2026-11-30).
//

import Foundation

nonisolated struct NorthCarolinaPRL: PublicRecordsLaw {
    static let lawID = "us-nc-prl"

    var id: String { Self.lawID }
    var displayName: String { "North Carolina Public Records Law" }
    var citation: String { "N.C. Gen. Stat. ch. 132" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NC", name: "North Carolina", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PRL",
            requestNoun: "Public Records Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial of Access",
            appealVenues: ["Mediation (G.S. 7A-38.3E)", "Superior Court"]
        )
    }

    /// Copies must be furnished "as promptly as possible" — § 132-6(a).
    /// There is no day count, so no statutory due date is computed.
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// State-office closures set by the State Human Resources Commission
    /// (formerly G.S. 126-4(5); since October 1, 2026, ch. 126A). Saturday →
    /// Friday, Sunday → Monday. The Commission picks the three Christmas
    /// days each year, so only published years are listed. The longer
    /// G.S. 103-4 list includes days offices stay open and is not used.
    static let holidays = RuleBasedHolidayProvider(regionName: "North Carolina", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King, Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Good Friday", .goodFriday),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 24),
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
            HolidayExplicitDate(year: 2027, month: 12, day: 23),
        ]), observance: .none),
        HolidayRule("Christmas", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 25),
            HolidayExplicitDate(year: 2026, month: 12, day: 25),
            HolidayExplicitDate(year: 2027, month: 12, day: 24),
        ]), observance: .none),
        HolidayRule("Christmas", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 26),
            HolidayExplicitDate(year: 2026, month: 12, day: 28),
            HolidayExplicitDate(year: 2027, month: 12, day: 27),
        ]), observance: .none),
        // Years without a published schedule still close on Christmas Day.
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25), years: .through(2024)),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25), years: .from(2028)),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "nc-prl-agency-form",
                name: "Agency Request Form",
                summary: "No statewide form. Each agency runs its own channel (NC DOJ uses a web form or opengov@ncdoj.gov). Database requests and body-camera requests must be in writing.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nc-mediation",
                name: "Mediation (G.S. 7A-38.3E)",
                summary: "Voluntary before suit; mandatory within 30 days after responsive pleadings once a § 132-9 action is filed. The court has jurisdiction only if this is complied with.",
                filingWindow: nil,
                practiceNote: "Requesting mediation tolls limitation periods until 30 days after it ends. Fee disputes can also go to the State Chief Information Officer (§ 132-6.2(b))."
            ),
            AppealVenue(
                id: "nc-civil-action",
                name: "Civil action (G.S. 132-9)",
                isCourt: true,
                summary: "Action in the General Court of Justice to compel disclosure, set for immediate hearing. A party who substantially prevails is awarded attorney's fees.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Fees are mandatory for a prevailing requester unless the agency relied on a court order, published opinion or written AG opinion."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "nc-prl-attorney-client", name: "Attorney-client communications", citation: "N.C. Gen. Stat. § 132-1.1(a)", summary: "Confidential written communications from legal counsel to a public body."),
            ExemptionDescriptor(id: "nc-prl-tax-info", name: "Tax information", citation: "N.C. Gen. Stat. § 132-1.1(b)", summary: "State and local tax information."),
            ExemptionDescriptor(id: "nc-prl-trade-secrets", name: "Trade secrets", citation: "N.C. Gen. Stat. § 132-1.2(1)", summary: "Trade secrets designated confidential when submitted."),
            ExemptionDescriptor(id: "nc-prl-criminal-investigations", name: "Criminal investigations", citation: "N.C. Gen. Stat. § 132-1.4", summary: "Criminal investigation and intelligence records; listed arrest and incident facts stay public."),
            ExemptionDescriptor(id: "nc-prl-le-recordings", name: "Law-enforcement recordings", citation: "N.C. Gen. Stat. § 132-1.4A", summary: "Body-worn and dashboard camera recordings are not public records; release needs a court order."),
            ExemptionDescriptor(id: "nc-prl-911", name: "911 database", citation: "N.C. Gen. Stat. § 132-1.5", summary: "911 database information."),
            ExemptionDescriptor(id: "nc-prl-security", name: "Sensitive public security information", citation: "N.C. Gen. Stat. § 132-1.7", summary: "Security plans and critical-infrastructure details."),
            ExemptionDescriptor(id: "nc-prl-autopsy", name: "Autopsy recordings", citation: "N.C. Gen. Stat. § 132-1.8", summary: "Autopsy photographs and video or audio recordings."),
            ExemptionDescriptor(id: "nc-prl-trial-prep", name: "Trial preparation materials", citation: "N.C. Gen. Stat. § 132-1.9", summary: "Records prepared in anticipation of litigation."),
            ExemptionDescriptor(id: "nc-prl-pii", name: "Personal identifying information", citation: "N.C. Gen. Stat. § 132-1.10", summary: "Social security numbers and other identifying information."),
            ExemptionDescriptor(id: "nc-prl-economic-dev", name: "Business recruitment", citation: "N.C. Gen. Stat. § 132-6(d), (d1)", summary: "Recruitment and site-selection records, until announced or abandoned."),
            ExemptionDescriptor(id: "nc-prl-personnel", name: "Personnel records", citation: "N.C. Gen. Stat. ch. 126A; §§ 160A-168, 153A-98", summary: "Personnel files are confidential except listed public information such as name and salary."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "nc-statute", title: "N.C. Gen. Stat. ch. 132",
                        link: "https://www.ncleg.gov/EnactedLegislation/Statutes/HTML/ByChapter/Chapter_132.html", kind: .statute),
            LawResource(id: "nc-mediation-statute", title: "N.C. Gen. Stat. § 7A-38.3E (mediation)",
                        link: "https://www.ncleg.gov/EnactedLegislation/Statutes/HTML/BySection/Chapter_7A/GS_7A-38.3E.html", kind: .statute),
            LawResource(id: "nc-doj-open-government", title: "Department of Justice: Open Government",
                        link: "https://ncdoj.gov/open-government/", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        North Carolina has no administrative appeal. A requester denied access \
        can sue under G.S. 132-9, which gets an immediate hearing and mandatory \
        attorney's fees for a party who substantially prevails, but the court \
        has jurisdiction only if G.S. 7A-38.3E mediation is followed: voluntary \
        before suit, mandatory within 30 days after responsive pleadings. Fee \
        disputes can be mediated by the State Chief Information Officer.
        """
    }

    var practiceNotes: [String] {
        [
            "There is no day count: copies are due \u{201C}as promptly as possible\u{201D} (§ 132-6(a)). Custodian tracks follow-ups rather than a statutory deadline, so record every date in case delay becomes the issue.",
            "No purpose may be demanded (§ 132-6(b)) and any person may ask, resident or not.",
            "Copies cost no more than the actual cost of reproduction; extensive IT or clerical work can add a special service charge (§ 132-6.2(b)).",
            "Body-worn and dash-camera footage isn't a public record; disclosure and release run through § 132-1.4A and, for release, a superior court petition.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "records custodian")
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Public Records Law") {
            issues.append(questions)
        }
        if CommonRequestChecks.containsAny(lowered, of: ["body cam", "bodycam", "body-worn", "body worn", "dash cam", "dashcam", "dash-cam"]) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Law-enforcement recordings are outside the Public Records Law.",
                suggestion: "Under G.S. 132-1.4A, body-worn and dashboard camera recordings need a written request to the agency for disclosure, and release requires a superior court order."
            ))
        }
        if CommonRequestChecks.containsAny(lowered, of: ["database", "data export", "spreadsheet", "csv"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Database requests may be required in writing.",
                suggestion: "Send it in writing and name the medium you want; agencies can't refuse a medium they can provide (G.S. 132-6.2(a), (c))."
            ))
        }
        return issues
    }
}
