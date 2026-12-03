//
//  AlabamaOpenRecordsLaw.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Alabama Open Records Law — Ala. Code §§ 36-12-40 to 36-12-46, with the
//  response timelines of Act 2024-278 (effective October 1, 2024).
//  Research and sources: Docs/Jurisdictions/AL.md (verified 2026-11-30).
//

import Foundation

nonisolated struct AlabamaOpenRecordsLaw: PublicRecordsLaw {
    static let lawID = "us-al-orl"

    var id: String { Self.lawID }
    var displayName: String { "Alabama Open Records Law" }
    var citation: String { "Ala. Code §§ 36-12-40 to 36-12-46" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-AL", name: "Alabama", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Open Records Law",
            requestNoun: "Public Records Request",
            custodianTitle: "Public Officer",
            denialTerm: "Denial",
            appealVenues: ["Circuit Court"]
        )
    }

    /// "The public officer shall acknowledge a proper request within 10
    /// days of receiving the request" — § 36-12-44(a)(3). The statute says
    /// "days" here and "business days" elsewhere, so the acknowledgment is
    /// counted in calendar days. The substantive response follows within 15
    /// business days of the acknowledgment (see `extensionTiers`).
    var responsePeriod: ResponsePeriod { .calendarDays(10) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// Ala. Code § 1-3-8, Saturday → Friday, Sunday → Monday; Juneteenth from
    /// June 1, 2025 (Act 2025-303). Mardi Gras closes offices only in Baldwin
    /// and Mobile Counties, so it is left out. The day after Thanksgiving
    /// and other extra days are Governor's designations, listed by year.
    static let holidays = RuleBasedHolidayProvider(regionName: "Alabama", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr.'s and Robert E. Lee's Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("George Washington's and Thomas Jefferson's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Confederate Memorial Day", .nthWeekday(4, weekday: 2, month: 4)),
        HolidayRule("National Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Jefferson Davis' Birthday", .nthWeekday(1, weekday: 2, month: 6)),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2025)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day, Fraternal Day and American Indian Heritage Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("Day after Thanksgiving (Governor)", .explicit([
            HolidayExplicitDate(year: 2025, month: 11, day: 28),
            HolidayExplicitDate(year: 2026, month: 11, day: 27),
        ]), observance: .none),
        HolidayRule("Day after Christmas (Governor)", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 26),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "al-orl-agency-form",
                name: "Agency Request Form and Procedures",
                summary: "An office may require its own form and transmission method (§ 36-12-45); a request that doesn't follow them may not be \u{201C}proper\u{201D} and starts no clock. Time-intensive requests must use them.",
                isRequired: true
            ),
            FormDescriptor(
                id: "al-orl-residency-certification",
                name: "Alabama Residency Certification",
                summary: "Only Alabama residents have the right of access; the model form asks you to certify residency, and the officer may ask for proof such as a driver license or voter registration (§§ 36-12-40(a), 36-12-44(f)).",
                isRequired: true
            ),
        ]
    }

    /// Act 2024-278's later clocks run from the acknowledgment or the
    /// requester's election, not from submission, so they anchor on the
    /// notice date.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "al-substantive-response",
                name: "Substantive response after acknowledgment",
                window: .businessDays(15),
                anchor: .notice,
                citation: "Ala. Code § 36-12-44(a)(4)",
                note: "A standard request must be fulfilled or denied within 15 business days of the acknowledgment. The officer may extend in further 15-business-day steps by written notice.",
                requiresNoticeWithinOriginalWindow: false
            ),
            ExtensionTier(
                id: "al-time-intensive",
                name: "Time-intensive request",
                window: .businessDays(45),
                anchor: .notice,
                citation: "Ala. Code § 36-12-44(b)(4)",
                note: "Requests needing more than eight hours of staff time: acknowledgment in 10 business days, a time-intensive notice with fees within 15 business days after that, and a response 45 business days after you elect to proceed. Extendable in 45-business-day steps.",
                requiresNoticeWithinOriginalWindow: false
            ),
        ]
    }

    /// § 36-12-44(g): a request for clarification stops every clock, which
    /// restarts when the clarification arrives.
    var tollingRules: [TollingRule] {
        [
            TollingRule(
                id: "al-clarification",
                name: "Request for clarification",
                citation: "Ala. Code § 36-12-44(g)",
                note: "The clocks restart on receipt of your clarification, so answer in writing and keep proof of delivery."
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "al-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "The Act creates no appeal or fee shifting; a request left unanswered is presumed denied (§ 36-12-44(a)(5)), and the remedy is a circuit-court action under general law.",
                filingWindow: nil,
                practiceNote: "A standard request is presumed denied with no substantive response within 30 business days or 60 calendar days of acknowledgment, whichever comes first. The procedural vehicle and any limitations period are not settled in the research notes."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "al-orl-library", name: "Library records", citation: "Ala. Code § 36-12-40(a)", summary: "Library registration and circulation records."),
            ExemptionDescriptor(id: "al-orl-security", name: "Security plans", citation: "Ala. Code § 36-12-40(a)", summary: "Security plans, procedures and infrastructure whose disclosure could harm public safety."),
            ExemptionDescriptor(id: "al-orl-other-law", name: "Confidential under other law", citation: "Ala. Code §§ 36-12-40(a), 36-12-43(c)", summary: "Information made private or privileged by other law."),
            ExemptionDescriptor(id: "al-orl-litigation", name: "Not a substitute for discovery", citation: "Ala. Code § 36-12-46", summary: "Requests by parties to pending or threatened litigation."),
            ExemptionDescriptor(id: "al-orl-le-investigative", name: "Law-enforcement investigative reports", citation: "Ala. Code § 12-21-3.1", summary: "Investigative reports and materials (secondary source only)."),
            ExemptionDescriptor(id: "al-orl-stone-privacy", name: "Stone v. Consolidated Publishing exceptions", citation: "404 So. 2d 678 (Ala. 1981)", summary: "Judicial exceptions for sensitive personnel records, pending investigations and confidences (secondary source only)."),
            ExemptionDescriptor(id: "al-orl-financial-redaction", name: "Financial account numbers", citation: "SB 272 (2026)", summary: "Account, tax ID, routing and employee ID numbers redacted from public-contract records."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "al-act-2024-278", title: "Act 2024-278 (SB 270), enrolled",
                        link: "https://legiscan.com/AL/text/SB270/id/2994713/Alabama-2024-SB270-Enrolled.pdf", kind: .statute),
            LawResource(id: "al-governor-2024-reforms", title: "Governor's summary of the 2024 records reforms",
                        link: "https://governor.alabama.gov/newsroom/2024/05/governor-ivey-signs-public-records-reforms-continues-to-deliver-on-inaugural-promise-to-promote-transparency-and-accountability-in-government", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Alabama's law has no administrative appeal and no fee shifting. A \
        proper request that gets no substantive response within the earlier of \
        30 business days or 60 calendar days after acknowledgment is presumed \
        denied (180 business or 270 calendar days for time-intensive \
        requests). The remedy is an action in circuit court. Note that only \
        Alabama residents have the statutory right of access.
        """
    }

    var practiceNotes: [String] {
        [
            "Only Alabama residents have a right of access (§ 36-12-40(a)); certify residency and be ready to prove it.",
            "Follow the office's published form and procedures, or the request may not be \u{201C}proper\u{201D} and no clock runs.",
            "Three clocks for a standard request: acknowledgment within 10 days, a substantive response within 15 business days of that, and a presumed denial at 30 business or 60 calendar days. Record the acknowledgment date as the extension notice date.",
            "Keep it under eight hours of staff time if you can; time-intensive requests need prepaid fees and run on 45-business-day cycles.",
            "Answer clarification questions quickly: a clarification request pauses every clock until you reply (§ 36-12-44(g)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "public officer")
        if let residency = CommonRequestChecks.residencyReminder(
            draft,
            stateName: "Alabama",
            rule: "gives the right of access only to its residents.",
            citation: "Ala. Code § 36-12-40(a)"
        ) {
            issues.append(residency)
        }
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Open Records Law") {
            issues.append(questions)
        }
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if CommonRequestChecks.containsAny(lowered, of: ["court", "judge", "clerk of court"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Judicial-branch offices aren't covered by the 2024 procedures.",
                suggestion: "Court records follow court rules instead of the §§ 36-12-43 to -45 timelines (§ 36-12-40(b))."
            ))
        }
        return issues
    }
}
