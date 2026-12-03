//
//  WyomingPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Wyoming Public Records Act — Wyo. Stat. Ann. §§ 16-4-201 to 16-4-205.
//  Research and sources: Docs/Jurisdictions/WY.md.
//

import Foundation

nonisolated struct WyomingPRA: PublicRecordsLaw {
    static let lawID = "us-wy-pra"

    var id: String { Self.lawID }
    var displayName: String { "Wyoming Public Records Act" }
    var citation: String { "Wyo. Stat. Ann. §§ 16-4-201 to 16-4-205" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-WY", name: "Wyoming", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Wyoming PRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Designated Public Records Person",
            denialTerm: "Written Statement of Grounds for Denial",
            appealVenues: ["Public Records Ombudsman", "District Court"]
        )
    }

    /// Thirty calendar days from the agency's acknowledged receipt
    /// (§ 16-4-202(c)(iii)). The act sets no deadline for acknowledging,
    /// so Custodian counts from submission; a late acknowledgment can be
    /// recorded as an extension from its date.
    var responsePeriod: ResponsePeriod { .calendarDays(30) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.wyoming }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .inPerson] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "wy-ombudsman",
                name: "Public Records Ombudsman",
                summary: "Governor-designated ombudsman who mediates, reviews records in camera, sets timelines and can waive fees (§ 16-4-203(f)(ii)). Optional.",
                filingWindow: nil,
                practiceNote: "Available at any time; not a prerequisite to court."
            ),
            AppealVenue(
                id: "wy-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Petition to compel disclosure or decide good cause for delay (§§ 16-4-202(c)(v), 16-4-203(f)(i)).",
                filingWindow: nil,
                practiceNote: "No fee shifting; the only statutory sanction is a penalty of up to $750 (§ 16-4-205)."
            ),
        ]
    }

    var appealGuidance: String {
        "Bring a denial or an unreasonable delay to the Public Records Ombudsman for mediation, or petition the district court. Neither has a filing deadline, and the ombudsman isn't required first. Wyoming doesn't shift attorney fees."
    }

    var practiceNotes: [String] {
        [
            "Get the acknowledgment in writing and keep its date: every clock runs from acknowledged receipt (§ 16-4-202).",
            "Within 7 business days of acknowledgment the agency must say if it doesn't hold the records or that they're in use or in storage (§ 16-4-202(b)–(c)).",
            "Readily available records are due immediately; everything else within 30 days unless the agency shows good cause and you agree a date (§ 16-4-202(c)).",
            "Send the request to the entity's designated public records person; verbal requests are at that person's discretion (§ 16-4-201(a)(ix)).",
            "Ask for a written statement of the grounds for any denial (§ 16-4-203(e)).",
            "Inspection itself can't be charged (§ 16-4-204(a)).",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "wy-acknowledged",
                name: "Counted from acknowledgment",
                window: .calendarDays(30),
                anchor: .notice,
                citation: "Wyo. Stat. § 16-4-202(c)(iii)",
                note: "Use when the agency acknowledged the request on a later day: 30 days from the acknowledgment.",
                requiresNoticeWithinOriginalWindow: false
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "wy-pra-other-law", name: "Contrary to law or court order", citation: "Wyo. Stat. § 16-4-203(a)"),
            ExemptionDescriptor(id: "wy-pra-law-enforcement", name: "Law enforcement investigations", citation: "Wyo. Stat. § 16-4-203(b)(i)", summary: "Discretionary."),
            ExemptionDescriptor(id: "wy-pra-exams", name: "Examination materials", citation: "Wyo. Stat. § 16-4-203(b)(ii)"),
            ExemptionDescriptor(id: "wy-pra-appraisals", name: "Pre-acquisition appraisals", citation: "Wyo. Stat. § 16-4-203(b)(iv)"),
            ExemptionDescriptor(id: "wy-pra-deliberative", name: "Inter- and intra-agency memoranda", citation: "Wyo. Stat. § 16-4-203(b)(v)", summary: "Discretionary."),
            ExemptionDescriptor(id: "wy-pra-security", name: "Security and terrorism vulnerability", citation: "Wyo. Stat. § 16-4-203(b)(vi)"),
            ExemptionDescriptor(id: "wy-pra-medical", name: "Medical and hospital records", citation: "Wyo. Stat. § 16-4-203(d)(i), (vii)"),
            ExemptionDescriptor(id: "wy-pra-personnel", name: "Personnel files", citation: "Wyo. Stat. § 16-4-203(d)(iii)", summary: "Employment contracts stay public."),
            ExemptionDescriptor(id: "wy-pra-reference-letters", name: "Letters of reference", citation: "Wyo. Stat. § 16-4-203(d)(iv)"),
            ExemptionDescriptor(id: "wy-pra-trade-secrets", name: "Trade secrets and confidential commercial data", citation: "Wyo. Stat. § 16-4-203(d)(v)"),
            ExemptionDescriptor(id: "wy-pra-student", name: "Student records", citation: "Wyo. Stat. § 16-4-203(d)(viii)"),
            ExemptionDescriptor(id: "wy-pra-internal-investigations", name: "Internal personnel investigations", citation: "Wyo. Stat. § 16-4-203(d)(xi)"),
            ExemptionDescriptor(id: "wy-pra-it-security", name: "IT and physical security systems", citation: "Wyo. Stat. § 16-4-203(d)(xii)"),
            ExemptionDescriptor(id: "wy-pra-body-camera", name: "Peace officer recordings", citation: "Wyo. Stat. § 16-4-203(d)(xviii)"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the records specifically enough for the agency to find them."
        )
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
