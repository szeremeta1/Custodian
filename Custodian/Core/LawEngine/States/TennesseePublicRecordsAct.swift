//
//  TennesseePublicRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Tennessee Public Records Act — Tenn. Code Ann. § 10-7-501 et seq.
//  Research and sources: Docs/Jurisdictions/TN.md (verified 2026-11-30).
//

import Foundation

nonisolated struct TennesseePublicRecordsAct: PublicRecordsLaw {
    static let lawID = "us-tn-tpra"

    var id: String { Self.lawID }
    var displayName: String { "Tennessee Public Records Act" }
    var citation: String { "Tenn. Code Ann. § 10-7-501 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-TN", name: "Tennessee", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "TPRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial",
            appealVenues: ["Office of Open Records Counsel (informal)", "Chancery or Circuit Court"]
        )
    }

    /// Records not promptly available: within seven business days the
    /// custodian must produce, deny in writing, or state in writing the time
    /// reasonably needed — § 10-7-503(a)(2)(B). The day of receipt isn't
    /// counted (Office of Open Records Counsel Op. 09-05).
    var responsePeriod: ResponsePeriod { .businessDays(7) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// State-office closures: Tenn. Code Ann. § 15-1-101 and § 4-4-105,
    /// Saturday → Friday, Sunday → Monday. Columbus Day offices stay open;
    /// the Governor moves it to the Friday after Thanksgiving. Election days
    /// are legal holidays but offices stay open. Days the Governor adds are
    /// listed from the official calendar.
    static let holidays = RuleBasedHolidayProvider(regionName: "Tennessee", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr. Day", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Good Friday", .goodFriday),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Juneteenth", .fixed(month: 6, day: 19), years: .from(2023)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Columbus Day (observed after Thanksgiving)", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("Added day of State office closure", .explicit([
            HolidayExplicitDate(year: 2026, month: 1, day: 2),
        ]), observance: .none),
        HolidayRule("Added day of State office closure", .explicit([
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
        ]), observance: .none),
        HolidayRule("Added day of State office closure", .explicit([
            HolidayExplicitDate(year: 2026, month: 12, day: 31),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "tn-tpra-records-request-form",
                name: "Records Request Form (OORC)",
                summary: "The Office of Open Records Counsel's standard form. Requests for copies may have to be in writing or on the entity's form; inspection can't require either.",
                isRequired: false
            ),
            FormDescriptor(
                id: "tn-tpra-photo-id",
                name: "Proof of Tennessee Citizenship",
                summary: "A custodian may require a government-issued photo ID showing Tennessee residence (§ 10-7-503(a)(7)).",
                isRequired: false
            ),
        ]
    }

    /// § 10-7-503(a)(2)(B)(iii): the only extension is a written statement,
    /// within the seven days, of the time reasonably necessary. The statute
    /// sets no cap, so the agency's stated date is recorded as given.
    var extensionTiers: [ExtensionTier] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "tn-oorc",
                name: "Office of Open Records Counsel",
                summary: "The Comptroller's office answers questions, gives informal advisory opinions and can mediate. Optional; it pauses nothing.",
                filingWindow: nil,
                practiceNote: "Ask online at apps.cot.tn.gov/openrecordsinquiry. Courts may consider OORC guidance when deciding willfulness."
            ),
            AppealVenue(
                id: "tn-court-petition",
                name: "Chancery or Circuit Court petition",
                isCourt: true,
                summary: "Petition by a Tennessee citizen under § 10-7-505 for a show-cause order; the entity must justify nondisclosure by a preponderance of the evidence.",
                filingWindow: nil,
                practiceNote: "State records: Davidson County, the county where the records are, or your county of residence. Fees only if the entity knew the record was public and willfully refused. No statutory filing deadline."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "tn-tpra-medical", name: "Medical records", citation: "Tenn. Code Ann. § 10-7-504(a)(1)(A)", summary: "Patients' records in public hospitals and publicly funded treatment."),
            ExemptionDescriptor(id: "tn-tpra-tbi-investigative", name: "TBI and investigative files", citation: "Tenn. Code Ann. § 10-7-504(a)(2)(A)", summary: "Tennessee Bureau of Investigation and certain other investigative files."),
            ExemptionDescriptor(id: "tn-tpra-student", name: "Student records", citation: "Tenn. Code Ann. § 10-7-504(a)(4)(A)", summary: "Public school and college student records."),
            ExemptionDescriptor(id: "tn-tpra-ag-litigation", name: "Attorney General litigation files", citation: "Tenn. Code Ann. § 10-7-504(a)(5)(A)", summary: "AG files on pending or contemplated proceedings, including work product."),
            ExemptionDescriptor(id: "tn-tpra-procurement", name: "Sealed bids and proposals", citation: "Tenn. Code Ann. § 10-7-504(a)(7)", summary: "Until the state completes its evaluation."),
            ExemptionDescriptor(id: "tn-tpra-citizen-pii", name: "Identifying numbers", citation: "Tenn. Code Ann. § 10-7-504(a)(29)", summary: "Social security and driver license numbers, biometrics and similar identifiers."),
            ExemptionDescriptor(id: "tn-tpra-employee-personal", name: "Employee personal information", citation: "Tenn. Code Ann. § 10-7-504(f)", summary: "Public employees' home addresses, phone, bank and license information."),
            ExemptionDescriptor(id: "tn-tpra-security", name: "Security information", citation: "Tenn. Code Ann. § 10-7-504(i), (m)", summary: "Security codes, vulnerability and critical-infrastructure information, building security plans and surveillance recordings."),
            ExemptionDescriptor(id: "tn-tpra-alpr", name: "License plate reader data", citation: "Tenn. Code Ann. § 10-7-504(a)(32)", summary: "Captured automatic license plate reader data."),
            ExemptionDescriptor(id: "tn-tpra-brady-list", name: "Brady lists", citation: "2026 Pub. Ch. 770", summary: "Brady lists and the records used to make them."),
            ExemptionDescriptor(id: "tn-tpra-rule16", name: "Pending criminal case", citation: "Tenn. R. Crim. P. 16", summary: "Records relevant to a pending or contemplated criminal case (case law; citations unverified)."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "tn-statute", title: "Tenn. Code Ann. § 10-7-503",
                        link: "https://law.justia.com/codes/tennessee/title-10/chapter-7/part-5/section-10-7-503/", kind: .statute),
            LawResource(id: "tn-request-form", title: "OORC Records Request Form (PDF)",
                        link: "https://www.comptroller.tn.gov/content/dam/cot/orc/documents/oorc/policies-and-guidelines/RecordsRequestForm.pdf", kind: .form),
            LawResource(id: "tn-oorc-faq", title: "Open Records Counsel: TPRA FAQs",
                        link: "https://comptroller.tn.gov/office-functions/open-records-counsel/open-meetings/frequently-asked-questions/tennessee-public-records-act-faqs.html", kind: .guidance),
            LawResource(id: "tn-oorc-inquiry", title: "Open Records Counsel: inquiry form",
                        link: "https://apps.cot.tn.gov/openrecordsinquiry/", kind: .appealBody),
            LawResource(id: "tn-reasonable-charges", title: "OORC Schedule of Reasonable Charges (PDF)",
                        link: "https://www.comptroller.tn.gov/content/dam/cot/orc/documents/oorc/policies-and-guidelines/ScheduleofReasonableCharges.pdf", kind: .guidance),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Tennessee has no administrative appeal. If the custodian doesn't \
        respond within seven business days, that is a denial \
        (§ 10-7-503(a)(3)). A Tennessee citizen may petition chancery or \
        circuit court under § 10-7-505 for a show-cause order; fees are \
        awarded only for a willful refusal. The Office of Open Records Counsel \
        gives free informal opinions and mediation.
        """
    }

    var practiceNotes: [String] {
        [
            "Only Tennessee citizens have a right of access; a custodian may ask for photo ID showing Tennessee residence (§ 10-7-503(a)(2)(A), (a)(7)).",
            "Inspection is free and can't require a written request; copies may need a written request on the entity's form.",
            "The custodian's only extension is a written statement of the time reasonably needed, given within seven business days. There's no cap, but an unreasonable estimate can be challenged as a denial.",
            "Two or more inspection requests in six months that you don't view within 15 business days can lock you out for six months (§ 10-7-503(a)(7)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "records custodian")
        if let residency = CommonRequestChecks.residencyReminder(
            draft,
            stateName: "Tennessee",
            rule: "opens records only to its citizens.",
            citation: "Tenn. Code Ann. § 10-7-503(a)(2)(A)"
        ) {
            issues.append(residency)
        }
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The TPRA") {
            issues.append(questions)
        }
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if !CommonRequestChecks.containsAny(lowered, of: ["inspect", "copies", "copy", "electronic"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Say whether you want to inspect the records, get copies, or both.",
                suggestion: "Inspection is free and needs no written request; copies can be charged and may need the entity's form (§ 10-7-503(a)(7))."
            ))
        }
        return issues
    }
}
