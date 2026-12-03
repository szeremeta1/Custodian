//
//  ArkansasFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Arkansas Freedom of Information Act — Ark. Code Ann. § 25-19-101 et seq.
//  Research and sources: Docs/Jurisdictions/AR.md (verified 2026-11-30).
//

import Foundation

nonisolated struct ArkansasFOIA: PublicRecordsLaw {
    static let lawID = "us-ar-foia"

    var id: String { Self.lawID }
    var displayName: String { "Arkansas FOIA" }
    var statuteName: String { "Arkansas Freedom of Information Act" }
    var citation: String { "Ark. Code Ann. § 25-19-101 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-AR", name: "Arkansas", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "AR FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "Custodian",
            denialTerm: "Denial",
            appealVenues: ["Attorney General (personnel records)", "Circuit Court"]
        )
    }

    /// Records not in active use or storage must be provided immediately;
    /// otherwise the custodian must certify that in writing and set a date
    /// and hour "within three (3) working days" — § 25-19-105(e).
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// Ark. Code Ann. § 1-5-101, Saturday → Friday, Sunday → Monday. Robert
    /// E. Lee Day was dropped in 2017 (Act 561). Employees' birthday
    /// holidays don't close offices.
    static let holidays = RuleBasedHolidayProvider(regionName: "Arkansas", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Dr. Martin Luther King Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("George Washington's Birthday and Daisy Gatson Bates Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Eve", .fixed(month: 12, day: 24)),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .mail, .inPerson, .fax, .portal]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ar-foia-request",
                name: "Request to the Custodian",
                summary: "Requests may be in person, by phone, mail, fax or email; no form is required. Records are open only to Arkansas citizens, so say you are one.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ar-ag-personnel-opinion",
                name: "Attorney General opinion (personnel records)",
                summary: "For personnel and evaluation records only: the custodian decides within 24 hours, and you, the custodian or the employee may ask the AG for an opinion, issued within three working days (§ 25-19-105(c)(3)).",
                filingWindow: .businessDays(1),
                practiceNote: "The request must reach the AG before its office closes on the business day after the custodian's decision. Records stay sealed until the AG rules."
            ),
            AppealVenue(
                id: "ar-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "Any citizen denied may appeal immediately (§ 25-19-107); the court sets a hearing within seven days of a written application. Fees are awarded if you obtain a significant part of the records after suing.",
                filingWindow: nil,
                practiceNote: "State agencies: Pulaski County or your home circuit. Fees against the State go through a claim to the State Claims Commission within 60 days of the final disposition."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ar-foia-tax", name: "State income tax records", citation: "Ark. Code Ann. § 25-19-105(b)(1)", summary: "State income tax records."),
            ExemptionDescriptor(id: "ar-foia-medical-education", name: "Medical, adoption and education records", citation: "Ark. Code Ann. § 25-19-105(b)(2)", summary: "Medical, adoption and education records."),
            ExemptionDescriptor(id: "ar-foia-grand-jury", name: "Grand jury minutes", citation: "Ark. Code Ann. § 25-19-105(b)(4)", summary: "Grand jury minutes."),
            ExemptionDescriptor(id: "ar-foia-law-enforcement", name: "Undisclosed investigations", citation: "Ark. Code Ann. § 25-19-105(b)(6)", summary: "Undisclosed law-enforcement investigations of suspected criminal activity."),
            ExemptionDescriptor(id: "ar-foia-working-papers", name: "Working papers", citation: "Ark. Code Ann. § 25-19-105(b)(7)", summary: "Unpublished working papers of the Governor, legislators, appellate judges and the AG."),
            ExemptionDescriptor(id: "ar-foia-competitive", name: "Competitive advantage", citation: "Ark. Code Ann. § 25-19-105(b)(9)", summary: "Files that would give advantage to competitors or bidders."),
            ExemptionDescriptor(id: "ar-foia-computer-security", name: "Computer security", citation: "Ark. Code Ann. § 25-19-105(b)(11)", summary: "Computer security measures."),
            ExemptionDescriptor(id: "ar-foia-personnel", name: "Personnel records", citation: "Ark. Code Ann. § 25-19-105(b)(12)", summary: "Personnel records to the extent disclosure is a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "ar-foia-employee-contact", name: "Employee contact information", citation: "Ark. Code Ann. § 25-19-105(b)(13)", summary: "Home addresses and personal contact information of nonelected employees."),
            ExemptionDescriptor(id: "ar-foia-evaluations", name: "Employee evaluations", citation: "Ark. Code Ann. § 25-19-105(c)(1)", summary: "Open only after a final suspension or termination, if there is a compelling public interest."),
            ExemptionDescriptor(id: "ar-foia-security-services", name: "Security services", citation: "Ark. Code Ann. § 25-19-105(b) (Act 7 of 2023 Ex. Sess.)", summary: "Planning or provision of security for the Governor and other officials."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ar-statute-105", title: "Ark. Code Ann. § 25-19-105",
                        link: "https://law.justia.com/codes/arkansas/title-25/chapter-19/section-25-19-105/", kind: .statute),
            LawResource(id: "ar-statute-107", title: "Ark. Code Ann. § 25-19-107 (appeals)",
                        link: "https://law.justia.com/codes/arkansas/title-25/chapter-19/section-25-19-107/", kind: .statute),
            LawResource(id: "ar-ag-foia", title: "Attorney General: FOIA",
                        link: "https://arkansasag.gov/?p=45", kind: .appealBody),
            LawResource(id: "ar-ag-handbook", title: "Attorney General: FOIA Handbook, 22nd ed. (PDF)",
                        link: "https://media.ark.org/ag/APA-045-2026-FOIA-Handbook-22nd-Edition.pdf", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Any Arkansas citizen who is denied can appeal immediately to circuit \
        court (§ 25-19-107), which must set a hearing within seven days of a \
        written application; fees are awarded if you obtain a significant part \
        of the records after suing. For personnel and evaluation records, ask \
        the Attorney General for an opinion before the close of the next \
        business day after the custodian's decision.
        """
    }

    var practiceNotes: [String] {
        [
            "Records are open only to Arkansas citizens, which includes corporations (§ 25-19-105(a)(1)(A), upheld in principle by McBurney v. Young). State your citizenship.",
            "Records not in use must be provided immediately; records in use or storage within three working days, with a written certification.",
            "Copies cost actual cost only, with no charge for staff time; prepayment may be required above $25. Fees can be waived for noncommercial public-interest requests (§ 25-19-105(d)).",
            "Personnel-record requests run on a 24-hour decision clock, and the employee is notified.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "custodian")
        if let residency = CommonRequestChecks.residencyReminder(
            draft,
            stateName: "Arkansas",
            rule: "opens records only to its citizens.",
            citation: "Ark. Code Ann. § 25-19-105(a)(1)(A)"
        ) {
            issues.append(residency)
        }
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "Arkansas FOIA") {
            issues.append(questions)
        }
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if CommonRequestChecks.containsAny(lowered, of: ["personnel", "evaluation", "disciplin", "termination"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Personnel and evaluation records follow a separate track.",
                suggestion: "The custodian decides within 24 hours and notifies the employee; either side may ask the Attorney General for an opinion by the next business day (§ 25-19-105(c)(3))."
            ))
        }
        return issues
    }
}
