//
//  FloridaPublicRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Florida Public Records Act — Fla. Stat. ch. 119; Fla. Const. art. I, § 24.
//  Research and sources: Docs/Jurisdictions/FL.md (verified 2026-11-30).
//

import Foundation

nonisolated struct FloridaPublicRecordsAct: PublicRecordsLaw {
    static let lawID = "us-fl-pra"

    var id: String { Self.lawID }
    var displayName: String { "Florida Public Records Act" }
    var citation: String { "Fla. Stat. ch. 119; Fla. Const. art. I, § 24" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-FL", name: "Florida", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Chapter 119",
            requestNoun: "Public Records Request",
            custodianTitle: "Custodian of Public Records",
            denialTerm: "Exemption Claimed",
            appealVenues: ["Attorney General Mediation", "Circuit Court"]
        )
    }

    /// The custodian "shall acknowledge requests … promptly and respond … in
    /// good faith" (§ 119.07(1)(c)); no number of days is set, and the
    /// Supreme Court allows only the delay needed to retrieve and redact
    /// (Tribune Co. v. Cannella, 458 So. 2d 1075 (Fla. 1984)).
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// Paid holidays of every state agency, § 110.117(1); Saturday → Friday,
    /// Sunday → Monday. The longer § 683.01 list of "legal holidays" doesn't
    /// close offices. Extra closures the Governor announced are listed only
    /// where an official release confirms them (FL.md § 5).
    static let holidays = RuleBasedHolidayProvider(regionName: "Florida", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King, Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Friday after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 2, day: 16),
        ]), observance: .none),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 7, day: 2),
        ]), observance: .none),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 7, day: 6),
        ]), observance: .none),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 11, day: 25),
        ]), observance: .none),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 12, day: 23),
        ]), observance: .none),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
        ]), observance: .none),
        HolidayRule("State offices closed by the Governor", .explicit([
            HolidayExplicitDate(year: 2026, month: 12, day: 31),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "fl-pra-agency-portal",
                name: "Agency Request Portal",
                summary: "Many agencies use an online portal, but a request may be oral or written and needs no form, name or reason. Put it in writing anyway to fix the date.",
                isRequired: false
            ),
            FormDescriptor(
                id: "fl-pra-presuit-notice",
                name: "Pre-suit Notice (§ 119.12)",
                summary: "Written notice identifying the request, delivered to the agency's custodian at least five business days before suing. Without it, attorney's fees can't be recovered.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "fl-ag-mediation",
                name: "Attorney General Open Government Mediation",
                summary: "Free, voluntary mediation by the Office of the Attorney General (§ 16.60). Both sides must agree.",
                filingWindow: nil,
                practiceNote: "Useful for a stalled request before suing; it doesn't pause anything or bar a later lawsuit."
            ),
            AppealVenue(
                id: "fl-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "Civil action to enforce chapter 119, set for an immediate hearing with priority (§ 119.11). Fees and costs are awarded on an unlawful refusal (§ 119.12).",
                filingWindow: nil,
                practiceNote: "To recover attorney's fees, deliver written notice to the custodian at least five business days before filing (§ 119.12(1)(b)). An agency must comply with an order within 48 hours."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "fl-pra-exam", name: "Examination questions", citation: "Fla. Stat. § 119.071(1)(a)", summary: "Examination questions and answer sheets."),
            ExemptionDescriptor(id: "fl-pra-sealed-bids", name: "Sealed bids", citation: "Fla. Stat. § 119.071(1)(b)", summary: "Sealed bids and proposals until the notice of intended decision or 30 days after opening."),
            ExemptionDescriptor(id: "fl-pra-attorney-work-product", name: "Attorney work product", citation: "Fla. Stat. § 119.071(1)(d)", summary: "Agency attorney's litigation records, until the litigation ends."),
            ExemptionDescriptor(id: "fl-pra-active-criminal-investigation", name: "Active criminal investigation", citation: "Fla. Stat. § 119.071(2)(c)", summary: "Active criminal intelligence and investigative information."),
            ExemptionDescriptor(id: "fl-pra-confidential-informant", name: "Confidential informant", citation: "Fla. Stat. § 119.071(2)(f)", summary: "Identity of a confidential informant or source."),
            ExemptionDescriptor(id: "fl-pra-victim-identity", name: "Victim identity", citation: "Fla. Stat. § 119.071(2)(h)", summary: "Identity of victims of child abuse, child trafficking and sexual offenses."),
            ExemptionDescriptor(id: "fl-pra-security-plans", name: "Security plans", citation: "Fla. Stat. § 119.071(3)(a)", summary: "Security and firesafety system plans."),
            ExemptionDescriptor(id: "fl-pra-le-personal-info", name: "Protected personnel information", citation: "Fla. Stat. § 119.071(4)(d)", summary: "Home addresses, phone numbers, birth dates and photographs of law enforcement, judges and other listed personnel."),
            ExemptionDescriptor(id: "fl-pra-ssn", name: "Social security numbers", citation: "Fla. Stat. § 119.071(5)(a)", summary: "Social security numbers held by an agency."),
            ExemptionDescriptor(id: "fl-pra-cybersecurity", name: "Cybersecurity information", citation: "Fla. Stat. § 119.0725", summary: "Cybersecurity, critical-infrastructure and credential information (rewritten by ch. 2026-120)."),
            ExemptionDescriptor(id: "fl-pra-dhsmv-personal-info", name: "Motor-vehicle personal information", citation: "Fla. Stat. § 119.0712(2)", summary: "Personal information in motor vehicle records."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "fl-statute-119-07", title: "Fla. Stat. § 119.07",
                        link: "https://www.flsenate.gov/Laws/Statutes/2026/119.07", kind: .statute),
            LawResource(id: "fl-statute-119-12", title: "Fla. Stat. § 119.12 (fees and pre-suit notice)",
                        link: "https://flsenate.gov/Laws/Statutes/2025/0119.12", kind: .statute),
            LawResource(id: "fl-ag-open-government", title: "Attorney General: Open Government",
                        link: "https://myfloridalegal.com/node/1334", kind: .guidance),
            LawResource(id: "fl-ag-faq", title: "Attorney General: Open Government FAQ",
                        link: "https://www.myfloridalegal.com/node/1335", kind: .guidance),
            LawResource(id: "fl-ag-mediation", title: "Attorney General: Open Government Mediation",
                        link: "https://myfloridalegal.com/node/1062", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Florida has no administrative appeal and no response deadline in days; \
        an unjustified delay can itself be an unlawful refusal. Ask the \
        custodian to cite the exemption and, under § 119.07(1)(f), to explain \
        it in writing. The Attorney General offers free voluntary mediation. To \
        sue in circuit court and recover fees, first deliver written notice to \
        the agency's custodian at least five business days before filing \
        (§ 119.12).
        """
    }

    var practiceNotes: [String] {
        [
            "No day count: the custodian must acknowledge promptly and respond in good faith (§ 119.07(1)(c)). Custodian tracks follow-ups instead of a statutory due date.",
            "Anyone may ask, anonymously, orally or in writing, and without giving a reason. Write anyway: it fixes the date for the 30-day hold on records claimed exempt (§ 119.07(1)(h)).",
            "Copies cost at most 15¢ a one-sided page and 20¢ two-sided; certified copies $1. Extensive IT or clerical work can add a special service charge, so ask for an estimate first (§ 119.07(4)).",
            "An exempt part must be redacted and the rest released (§ 119.07(1)(d)).",
            "The Governor often closes state offices around holidays; Custodian's Florida calendar lists the closures confirmed in official releases.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "records custodian")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "Chapter 119") {
            issues.append(questions)
        }
        let lowered = CommonRequestChecks.trimmedBody(draft).lowercased()
        if !CommonRequestChecks.containsAny(lowered, of: ["statutory", "exemption", "119.07"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Ask the custodian to cite any exemption.",
                suggestion: "Add a line asking that any exemption be cited by statute and, under § 119.07(1)(f), explained in writing with particularity."
            ))
        }
        return issues
    }
}
