//
//  WestVirginiaFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  West Virginia Freedom of Information Act — W. Va. Code § 29B-1-1 et seq.
//  Research and sources: Docs/Jurisdictions/WV.md (verified 2026-11-30).
//

import Foundation

nonisolated struct WestVirginiaFOIA: PublicRecordsLaw {
    static let lawID = "us-wv-foia"

    var id: String { Self.lawID }
    var displayName: String { "West Virginia FOIA" }
    var statuteName: String { "West Virginia Freedom of Information Act" }
    var citation: String { "W. Va. Code § 29B-1-1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-WV", name: "West Virginia", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "WV FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "Custodian",
            denialTerm: "Denial",
            appealVenues: ["Circuit Court"]
        )
    }

    /// "Within five days from the date of request", excluding Saturdays,
    /// Sundays and legal holidays, the custodian must furnish copies, set a
    /// time and place to inspect, or deny in writing — § 29B-1-3(d).
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// W. Va. Code § 2-2-1: Saturday → Friday, Sunday → Monday, except that
    /// election days and days the Governor proclaims are never moved.
    /// Statewide primary and general election days close offices. Half
    /// days (Christmas Eve, New Year's Eve) count as business days.
    static let holidays = RuleBasedHolidayProvider(regionName: "West Virginia", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King's Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("West Virginia Day", .fixed(month: 6, day: 20)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Columbus Day", .nthWeekday(2, weekday: 2, month: 10)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Lincoln's Day", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("General Election Day", .generalElectionDay, observance: .none, years: .evenYears),
        HolidayRule("Primary Election Day", .explicit([
            HolidayExplicitDate(year: 2026, month: 5, day: 12),
        ]), observance: .none),
        HolidayRule("Day proclaimed by the Governor", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 24),
            HolidayExplicitDate(year: 2026, month: 1, day: 2),
        ]), observance: .none),
        HolidayRule("Day proclaimed by the Governor", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 26),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .mail, .fax, .inPerson, .portal]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "wv-foia-written-request",
                name: "Written Request to the Custodian",
                summary: "No form is required. Write to the public body's custodian, describing the records with reasonable specificity, so the five-day clock is clear (§ 29B-1-3).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "wv-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "Injunctive or declaratory relief in the circuit court of the county where the record is kept, heard de novo with the burden on the public body (§ 29B-1-5). A requester who wins recovers attorney's fees and costs (§ 29B-1-7).",
                filingWindow: nil,
                practiceNote: "No administrative appeal and no statutory filing deadline. A willful violation is a misdemeanor (§ 29B-1-6)."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "wv-foia-trade-secrets", name: "Trade secrets", citation: "W. Va. Code § 29B-1-4(a)(1)", summary: "Unpatented business methods, formulas and data."),
            ExemptionDescriptor(id: "wv-foia-personal-privacy", name: "Personal privacy", citation: "W. Va. Code § 29B-1-4(a)(2)", summary: "Personal or medical information whose release would be a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "wv-foia-test-data", name: "Test data", citation: "W. Va. Code § 29B-1-4(a)(3)", summary: "Test questions, scoring keys and examination data."),
            ExemptionDescriptor(id: "wv-foia-law-enforcement", name: "Law enforcement", citation: "W. Va. Code § 29B-1-4(a)(4)", summary: "Records of crime detection and investigation, and internal law-enforcement records."),
            ExemptionDescriptor(id: "wv-foia-statutory", name: "Exempt by statute", citation: "W. Va. Code § 29B-1-4(a)(5)", summary: "Information specifically exempted by another statute."),
            ExemptionDescriptor(id: "wv-foia-internal-memoranda", name: "Internal memoranda", citation: "W. Va. Code § 29B-1-4(a)(8)", summary: "Internal memoranda and letters (the deliberative-process exemption)."),
            ExemptionDescriptor(id: "wv-foia-terrorism", name: "Terrorism response", citation: "W. Va. Code § 29B-1-4(a)(9)–(12)", summary: "Terrorism prevention and response records, vulnerability assessments and shared intelligence."),
            ExemptionDescriptor(id: "wv-foia-cybersecurity", name: "Security and IT", citation: "W. Va. Code § 29B-1-4(a)(13)–(16)", summary: "Network security records, passwords, disaster-recovery plans and facility access codes."),
            ExemptionDescriptor(id: "wv-foia-concealed-carry", name: "Concealed-weapon permits", citation: "W. Va. Code § 29B-1-4(a)(20)", summary: "Records identifying permit applicants and holders."),
            ExemptionDescriptor(id: "wv-foia-officer-personal", name: "Officers' personal information", citation: "W. Va. Code § 29B-1-4(a)(21)", summary: "Officers' and families' home addresses and personal contact information."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "wv-statute", title: "W. Va. Code ch. 29B, art. 1 (PDF)",
                        link: "https://code.wvlegislature.gov/pdf/29b-1/", kind: .statute),
            LawResource(id: "wv-sos-faq", title: "Secretary of State: FOIA FAQ",
                        link: "https://sos.wv.gov/foia-frequently-asked-questions-faq", kind: .guidance),
            LawResource(id: "wv-sos-database", title: "Secretary of State: FOIA requests",
                        link: "https://sos.wv.gov/freedom-information-act-foia-request", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        West Virginia has no administrative appeal; the Secretary of State's \
        FOIA database only records requests. A written denial must tell you \
        that you may seek injunctive or declaratory relief in the circuit court \
        of the county where the record is kept (§ 29B-1-5). The public body \
        bears the burden, and a requester who wins recovers attorney's fees \
        (§ 29B-1-7).
        """
    }

    var practiceNotes: [String] {
        [
            "Anyone may ask; no residency, purpose or form is required.",
            "Agencies may charge only for copies, not for search, retrieval or staff time (§ 29B-1-3(e)). Challenge any estimate that includes them.",
            "Within five business days the custodian must produce, set a time and place to inspect, or deny in writing. A date set for inspection is the only way to push production later.",
            "Statewide primary and general election days close state offices and don't count toward the five days.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "custodian")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "WV FOIA") {
            issues.append(questions)
        }
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Put the request in writing.",
                suggestion: "A written request fixes the date the five-day clock starts (§ 29B-1-3(d))."
            ))
        }
        return issues
    }
}
