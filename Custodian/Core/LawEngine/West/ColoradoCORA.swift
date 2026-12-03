//
//  ColoradoCORA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Colorado Open Records Act — C.R.S. §§ 24-72-200.1 to 24-72-206.
//  Research and sources: Docs/Jurisdictions/CO.md.
//

import Foundation

nonisolated struct ColoradoCORA: PublicRecordsLaw {
    static let lawID = "us-co-cora"

    var id: String { Self.lawID }
    var displayName: String { "Colorado Open Records Act" }
    var citation: String { "C.R.S. §§ 24-72-200.1 to 24-72-206" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-CO", name: "Colorado", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "CORA",
            requestNoun: "CORA Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial of Inspection",
            appealVenues: ["District Court"]
        )
    }

    /// Three working days, the day of receipt excluded (C.R.S.
    /// § 24-72-203(3)(b); § 2-4-108(1)). Repeated attempts to lengthen it
    /// (H.B. 24-1296, S.B. 25-077, S.B. 26-107) all failed.
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.colorado }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "co-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Application for an order to show cause (C.R.S. § 24-72-204(5)). A prevailing applicant recovers costs and attorney fees.",
                filingWindow: nil,
                practiceNote: "At least 14 days before filing (3 business days for an expedited hearing), give the custodian written notice of intent to sue; the custodian must meet or talk with you."
            ),
            AppealVenue(
                id: "co-ccjra-district-court",
                name: "District Court (criminal justice records)",
                isCourt: true,
                summary: "Review of a denial under the Criminal Justice Records Act (C.R.S. § 24-72-305(7)); fees only if the denial was arbitrary or capricious.",
                filingWindow: nil
            ),
        ]
    }

    var appealGuidance: String {
        "Colorado has no administrative appeal. Send the custodian written notice that you intend to go to court, wait 14 days (3 business days if you need an expedited hearing) and meet or talk with the custodian, then apply to the district court for an order to show cause. No statute sets a filing deadline."
    }

    var practiceNotes: [String] {
        [
            "The custodian has 3 working days, extendable by 7 more only with a written finding of extenuating circumstances sent within the first 3 (C.R.S. § 24-72-203(3)(b)).",
            "A request for a single, specifically identified document can't be extended (§ 24-72-203(3)(c)).",
            "Custodians may not require identification (§ 24-72-203(1)(a)).",
            "Ask for records in a searchable, sortable digital format when they're kept that way (§ 24-72-203(3.5)).",
            "Criminal justice records fall under a separate act (CCJRA, § 24-72-301 et seq.); requests for them must include a signed statement that they won't be used to solicit business (§ 24-72-305.5).",
            "Many state agencies take only written requests even though CORA doesn't require writing.",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "co-extenuating",
                name: "Extenuating circumstances",
                window: .businessDays(7),
                anchor: .originalDeadline,
                citation: "C.R.S. § 24-72-203(3)(b)",
                note: "Up to 7 more working days. The written finding must reach you within the original 3 working days."
            ),
            ExtensionTier(
                id: "co-election-clerk",
                name: "County clerk, election period",
                window: .businessDays(17),
                anchor: .originalDeadline,
                citation: "C.R.S. § 24-72-203(3)(d)",
                note: "Election records held by a county clerk in the 60 days before an election until certification: 7 plus 10 more working days. Not available against news media."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "co-cora-contrary-to-law", name: "Contrary to state or federal law", citation: "C.R.S. § 24-72-204(1)(a)–(b)"),
            ExemptionDescriptor(id: "co-cora-court-rule-order", name: "Court rule or order", citation: "C.R.S. § 24-72-204(1)(c)"),
            ExemptionDescriptor(id: "co-cora-law-enforcement-investigatory", name: "Investigative and intelligence files", citation: "C.R.S. § 24-72-204(2)(a)(I)", summary: "Discretionary; contrary to the public interest."),
            ExemptionDescriptor(id: "co-cora-security-critical-infrastructure", name: "Security and critical infrastructure", citation: "C.R.S. § 24-72-204(2)(a)(VIII)"),
            ExemptionDescriptor(id: "co-cora-civil-admin-investigation", name: "Ongoing civil or administrative investigation", citation: "C.R.S. § 24-72-204(2)(a)(IX)"),
            ExemptionDescriptor(id: "co-cora-deliberative-process", name: "Deliberative process", citation: "C.R.S. § 24-72-204(3)(a)(XIII)", summary: "Needs a sworn statement describing the records."),
            ExemptionDescriptor(id: "co-cora-personnel-files", name: "Personnel files", citation: "C.R.S. § 24-72-204(3)(a)(II)"),
            ExemptionDescriptor(id: "co-cora-medical-data", name: "Medical, mental-health and scholastic data", citation: "C.R.S. § 24-72-204(3)(a)(I)"),
            ExemptionDescriptor(id: "co-cora-trade-secrets", name: "Trade secrets and confidential commercial data", citation: "C.R.S. § 24-72-204(3)(a)(IV)"),
            ExemptionDescriptor(id: "co-cora-letters-of-reference", name: "Letters of reference", citation: "C.R.S. § 24-72-204(3)(a)(III)"),
            ExemptionDescriptor(id: "co-cora-applicants", name: "Non-finalist job applicants", citation: "C.R.S. § 24-72-204(3)(a)(XI)"),
            ExemptionDescriptor(id: "co-cora-sexual-harassment", name: "Sexual-harassment complaints", citation: "C.R.S. § 24-72-204(3)(a)(X)"),
            ExemptionDescriptor(id: "co-cora-work-product", name: "Elected officials' work product", citation: "C.R.S. § 24-72-202(6)(b)(II)"),
            ExemptionDescriptor(id: "co-cora-substantial-injury", name: "Substantial injury to the public interest", citation: "C.R.S. § 24-72-204(6)(a)", summary: "Only by court order on the custodian's application."),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the records specifically enough for the custodian to find them."
        )
        let lowered = draft.bodyText.lowercased()
        if !lowered.contains("electronic") && !lowered.contains("digital") && !lowered.contains("searchable") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "No format requested.",
                suggestion: "Ask for a searchable, sortable digital format if the records are kept that way (C.R.S. § 24-72-203(3.5))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
