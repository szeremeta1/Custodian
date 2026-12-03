//
//  CaliforniaCPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  California Public Records Act — Gov. Code § 7920.000 et seq.
//  (recodified effective January 1, 2023). Research and sources:
//  Docs/Jurisdictions/CA.md.
//

import Foundation

nonisolated struct CaliforniaCPRA: PublicRecordsLaw {
    static let lawID = "us-ca-cpra"

    var id: String { Self.lawID }
    var displayName: String { "California Public Records Act" }
    var citation: String { "Cal. Gov. Code § 7920.000 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-CA", name: "California", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "CPRA",
            requestNoun: "Public Records Act Request",
            custodianTitle: "Public Records Act Coordinator",
            denialTerm: "Denial",
            appealVenues: ["Superior Court"]
        )
    }

    /// Ten calendar days after receipt to determine whether disclosable
    /// records exist and say so (Gov. Code § 7922.535(a)); production
    /// follows "promptly". Silence is not a deemed denial.
    var responsePeriod: ResponsePeriod { .calendarDays(10) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.californiaJudicial }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ca-doj-online-form",
                name: "Department of Justice online request form",
                summary: "Optional; the CPRA requires no form, and many agencies run NextRequest or GovQA portals.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ca-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Petition for a writ of mandate, or injunctive or declaratory relief (Gov. Code §§ 7923.000, 7923.100). No exhaustion; a prevailing requester recovers fees (§ 7923.115).",
                filingWindow: nil,
                practiceNote: "The CPRA sets no filing deadline."
            ),
            AppealVenue(
                id: "ca-appellate-writ",
                name: "Court of Appeal",
                isCourt: true,
                summary: "Review of the trial court's order is only by extraordinary writ (Gov. Code § 7923.500).",
                filingWindow: .calendarDays(20),
                practiceNote: "20 days from service of the notice of entry of the order; 5 more if it was served by mail, and up to 20 more for good cause."
            ),
        ]
    }

    var appealGuidance: String {
        "California has no administrative appeal. Petition the superior court for a writ of mandate; no statute sets a deadline, and a requester who prevails recovers attorney fees. A trial court's order can be reviewed only by writ to the Court of Appeal within 20 days."
    }

    var practiceNotes: [String] {
        [
            "The 10 days cover the agency's determination and notice, not delivery; records are then due promptly (Gov. Code § 7922.535).",
            "No reason, ID or residency is needed (§ 7921.300), and the request needn't be in writing, though writing proves the date.",
            "Ask for electronic records in the format the agency keeps them (§ 7922.570).",
            "Agencies must help you identify records and overcome reasons for denial (§ 7922.600).",
            "The Legislature and the courts aren't covered: use the Legislative Open Records Act or California Rules of Court 10.500.",
            "Arrestee and victim addresses require a declaration under penalty of perjury of a journalistic, scholarly, political or governmental purpose (§ 7923.620).",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ca-unusual-circumstances",
                name: "Unusual circumstances",
                window: .calendarDays(14),
                anchor: .originalDeadline,
                citation: "Cal. Gov. Code § 7922.535(b)–(c)",
                note: "Up to 14 more days by written notice from the agency head or designee, giving the reasons and a determination date. Grounds: field facilities, volume, consultation, data compilation, a cyberattack (from 2026) or a declared emergency."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ca-cpra-catchall", name: "Public interest balancing", citation: "Cal. Gov. Code § 7922.000", summary: "Including deliberative process; the interest in withholding must clearly outweigh disclosure."),
            ExemptionDescriptor(id: "ca-cpra-drafts", name: "Preliminary drafts and notes", citation: "Cal. Gov. Code § 7927.500"),
            ExemptionDescriptor(id: "ca-cpra-personnel-privacy", name: "Personnel, medical and similar files", citation: "Cal. Gov. Code § 7927.700"),
            ExemptionDescriptor(id: "ca-cpra-other-law-privilege", name: "Other law or privilege", citation: "Cal. Gov. Code § 7927.705", summary: "Incorporates other statutes and Evidence Code privileges."),
            ExemptionDescriptor(id: "ca-cpra-law-enforcement", name: "Investigatory and security files", citation: "Cal. Gov. Code § 7923.600", summary: "Subject to mandatory disclosures in §§ 7923.605–7923.615."),
            ExemptionDescriptor(id: "ca-cpra-critical-incident-av", name: "Critical-incident recordings", citation: "Cal. Gov. Code § 7923.625", summary: "Delay or redaction only."),
            ExemptionDescriptor(id: "ca-pen-832-7", name: "Peace officer personnel records", citation: "Cal. Penal Code § 832.7", summary: "Shootings, serious force, sustained dishonesty and sexual assault are public."),
            ExemptionDescriptor(id: "ca-cpra-pending-litigation", name: "Pending litigation", citation: "Cal. Gov. Code § 7927.200"),
            ExemptionDescriptor(id: "ca-cpra-employee-contact", name: "Employee home contact information", citation: "Cal. Gov. Code § 7928.300"),
            ExemptionDescriptor(id: "ca-cpra-trade-secrets", name: "Proprietary information", citation: "Cal. Gov. Code § 7927.605"),
            ExemptionDescriptor(id: "ca-cpra-appraisals", name: "Appraisals and engineering estimates", citation: "Cal. Gov. Code § 7928.705"),
            ExemptionDescriptor(id: "ca-cpra-infosec", name: "Information security records", citation: "Cal. Gov. Code § 7929.210"),
            ExemptionDescriptor(id: "ca-cpra-terrorism-vulnerability", name: "Vulnerability assessments", citation: "Cal. Gov. Code § 7929.200"),
            ExemptionDescriptor(id: "ca-cpra-governor-correspondence", name: "Governor's correspondence", citation: "Cal. Gov. Code § 7928.000"),
            ExemptionDescriptor(id: "ca-cpra-exam-data", name: "Exam questions and scoring keys", citation: "Cal. Gov. Code § 7929.605"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "A CPRA request must reasonably describe an identifiable record (Gov. Code § 7922.530(a))."
        )
        let agency = draft.agencyName.lowercased()
        if agency.contains("legislature") || agency.contains("assembly") || agency.contains("state senate") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "The Legislature isn't covered by the CPRA.",
                suggestion: "Use the Legislative Open Records Act (Gov. Code §§ 9070–9080)."
            ))
        }
        if agency.contains("court") && !agency.contains("county") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Courts aren't covered by the CPRA.",
                suggestion: "Judicial administrative records are requested under California Rules of Court, rule 10.500."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
