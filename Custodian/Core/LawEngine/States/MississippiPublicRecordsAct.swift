//
//  MississippiPublicRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Mississippi Public Records Act of 1983 — Miss. Code Ann. § 25-61-1 et seq.
//  Research and sources: Docs/Jurisdictions/MS.md (verified 2026-11-30).
//

import Foundation

nonisolated struct MississippiPublicRecordsAct: PublicRecordsLaw {
    static let lawID = "us-ms-pra"

    var id: String { Self.lawID }
    var displayName: String { "Mississippi Public Records Act" }
    var citation: String { "Miss. Code Ann. § 25-61-1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MS", name: "Mississippi", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Public Records Officer",
            denialTerm: "Denial",
            appealVenues: ["Mississippi Ethics Commission", "Chancery Court"]
        )
    }

    /// No public body may produce or deny "later than seven (7) working days
    /// from the date of the receipt of the request" — § 25-61-5(1)(a). A body
    /// with no written procedures must answer within one working day.
    var responsePeriod: ResponsePeriod { .businessDays(7) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// Miss. Code Ann. § 3-3-7(1). The statute moves only Sunday holidays;
    /// Saturday observance is declared by the Governor, and state agencies
    /// observed Friday, July 3, 2026, so Saturday → Friday is used. Days the
    /// Governor leaves to each agency head's discretion are not counted.
    static let holidays = RuleBasedHolidayProvider(regionName: "Mississippi", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Robert E. Lee's and Martin Luther King Jr.'s Birthdays", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Washington's Birthday", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Confederate Memorial Day", .lastWeekday(weekday: 2, month: 4)),
        HolidayRule("National Memorial Day and Jefferson Davis' Birthday", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Armistice Day (Veterans' Day)", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ms-pra-written-request",
                name: "Written Request",
                summary: "Each public body adopts written procedures, often with a form. Without procedures, access is due one working day after a written request (§ 25-61-5(1)(a)).",
                isRequired: false
            ),
            FormDescriptor(
                id: "ms-pra-ethics-complaint",
                name: "Ethics Commission Public Records Complaint",
                summary: "Online at ms.accessgov.com; attach any written denial. The public body has 14 days to answer.",
                isRequired: false
            ),
        ]
    }

    /// § 25-61-5(1)(b): a written explanation, given within the seven
    /// working days and saying with particularity why, allows production up
    /// to 14 working days from receipt; longer only by mutual agreement.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ms-written-explanation",
                name: "Written explanation of delay",
                totalBusinessDays: 14,
                citation: "Miss. Code Ann. § 25-61-5(1)(b)",
                note: "The explanation must arrive by the seventh working day and say with particularity why the records can't be produced. Fourteen working days from receipt is the limit unless you agree to more."
            ),
        ]
    }

    /// § 25-61-5(4), added by SB 2486 (2024): deadlines pause while the body
    /// prepares or conducts a competitive procurement.
    var tollingRules: [TollingRule] {
        [
            TollingRule(
                id: "ms-procurement",
                name: "Competitive procurement under way",
                citation: "Miss. Code Ann. § 25-61-5(4)",
                note: "Tolled until the body decides not to issue the procurement, cancels it, or names its intended awardee."
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ms-ethics-commission",
                name: "Mississippi Ethics Commission",
                summary: "Free complaint under § 25-61-13. The public body must answer within 14 days; the Commission can mediate, hold a hearing and issue orders.",
                filingWindow: nil,
                practiceNote: "Attach the written denial. Prior orders are searchable at ms.gov/msec/ethics/publicrecord."
            ),
            AppealVenue(
                id: "ms-chancery-court",
                name: "Chancery Court",
                isCourt: true,
                summary: "Petition in the chancery court of the county where the public body sits, to enforce the Act or appeal a Commission order, reviewed de novo. Exhausting the Commission isn't required.",
                filingWindow: nil,
                practiceNote: "A person who wrongly denies access or charges an unreasonable fee is personally liable for up to $100 per violation plus your reasonable expenses (§ 25-61-15)."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ms-pra-trade-secrets", name: "Third-party trade secrets", citation: "Miss. Code Ann. § 25-61-9", summary: "Trade secrets and confidential commercial information, after notice to the third party (21 days to seek a protective order)."),
            ExemptionDescriptor(id: "ms-pra-other-law", name: "Exempt by other law", citation: "Miss. Code Ann. § 25-61-11", summary: "Records exempt or privileged under other law."),
            ExemptionDescriptor(id: "ms-pra-firearm-permits", name: "Weapon permit holders", citation: "Miss. Code Ann. § 25-61-11.1", summary: "Personal information of weapon-permit holders."),
            ExemptionDescriptor(id: "ms-pra-le-personal-info", name: "Officers' personal information", citation: "Miss. Code Ann. § 25-61-12(1)", summary: "Personal information of law enforcement officers, judges and prosecutors and their families."),
            ExemptionDescriptor(id: "ms-pra-investigative-reports", name: "Investigative reports", citation: "Miss. Code Ann. § 25-61-12(2)", summary: "Law-enforcement investigative reports; incident reports stay public."),
            ExemptionDescriptor(id: "ms-pra-personnel", name: "Personnel records", citation: "Miss. Code Ann. § 25-1-100", summary: "Personnel records and job applications (secondary source only)."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ms-statute", title: "Miss. Code Ann. § 25-61-1 et seq. (Ethics Commission)",
                        link: "https://www.ethics.ms.gov/title-25-chapter-61-public-access-public-records", kind: .statute),
            LawResource(id: "ms-ethics-public-records", title: "Ethics Commission: Public Records",
                        link: "https://www.ethics.ms.gov/publicrecords", kind: .guidance),
            LawResource(id: "ms-ethics-complaint", title: "Ethics Commission: public records complaint",
                        link: "https://ms.accessgov.com/mec/Forms/Page/mec/public-records-complaint/", kind: .appealBody),
            LawResource(id: "ms-model-rules", title: "Model Public Records Rules (PDF)",
                        link: "https://www.ethics.ms.gov/sites/ethics/files/Ethics-Documents/MississippiModelPublicRecordsRules3-5-2010.pdf", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A denial must be in writing and cite the specific exemption \
        (§ 25-61-5(3)). You can file a free complaint with the Mississippi \
        Ethics Commission, which gives the public body 14 days to answer, or \
        petition the county's chancery court directly (§ 25-61-13). Officials \
        who wrongly deny access are personally liable for up to $100 per \
        violation plus your reasonable expenses.
        """
    }

    var practiceNotes: [String] {
        [
            "Check whether the body has adopted written procedures: if it hasn't, access is due one working day after a written request, not seven (§ 25-61-5(1)(a)).",
            "Day 7 (working) is when records or a written, particular explanation are due; day 14 is the outer limit without your agreement.",
            "Fees are collected in advance and can't exceed actual cost, with staff time at the lowest competent employee's rate (§ 25-61-7).",
            "Deadlines pause while a competitive procurement is under way, until the intended award is named (§ 25-61-5(4), 2024).",
            "Section 25-61-5 is set to repeal on July 1, 2028 unless reenacted.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "public records officer")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Public Records Act") {
            issues.append(questions)
        }
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if CommonRequestChecks.containsAny(lowered, of: ["rfp", "request for proposals", "proposal", "procurement", "solicitation", "bid"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Procurement requests may be paused.",
                suggestion: "Deadlines are tolled while a competitive procurement is under way, and third-party trade-secret notice can add 21 days (§§ 25-61-5(4), 25-61-9)."
            ))
        }
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Put the request in writing.",
                suggestion: "The one-working-day rule for bodies without procedures runs from a written request (§ 25-61-5(1)(a))."
            ))
        }
        return issues
    }
}
