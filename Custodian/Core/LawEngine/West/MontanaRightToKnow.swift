//
//  MontanaRightToKnow.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Montana's right to know — Mont. Const. art. II, § 9 and MCA § 2-6-1001
//  et seq. From July 1, 2026 (H.B. 100, ch. 479, L. 2025) state agencies
//  run on fixed deadlines while local governments still answer "in a
//  timely manner", so Montana is registered twice: once per clock.
//  Research and sources: Docs/Jurisdictions/MT.md.
//

import Foundation

nonisolated struct MontanaRightToKnow: PublicRecordsLaw {
    enum Agency: Sendable {
        case state
        case local
    }

    static let stateLawID = "us-mt-rtk"
    static let localLawID = "us-mt-rtk-local"

    let agency: Agency

    static let stateAgencies = MontanaRightToKnow(agency: .state)
    static let localGovernments = MontanaRightToKnow(agency: .local)

    var id: String {
        switch agency {
        case .state: Self.stateLawID
        case .local: Self.localLawID
        }
    }

    var displayName: String {
        switch agency {
        case .state: "Montana Right to Know (state agencies)"
        case .local: "Montana Right to Know (local government)"
        }
    }

    var statuteName: String { "Montana public records laws" }
    var citation: String { "Mont. Const. art. II, § 9; MCA § 2-6-1001 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MT", name: "Montana", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Right to Know",
            requestNoun: "Public Information Request",
            custodianTitle: "Designated Contact",
            denialTerm: "Written Explanation of Denial",
            appealVenues: ["District Court"]
        )
    }

    /// State agencies must acknowledge within 5 business days of the
    /// designated contact's receipt (MCA § 2-6-1006(3)(a)(i)); local
    /// governments must respond "in a timely manner" (§ 2-6-1006(2)).
    var responsePeriod: ResponsePeriod {
        switch agency {
        case .state: .businessDays(5)
        case .local: .noFixedDeadline
        }
    }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.montana }

    var submissionMethods: [SubmissionMethod] { [.portal, .email, .mail, .inPerson] }

    var forms: [FormDescriptor] {
        switch agency {
        case .state:
            [
                FormDescriptor(
                    id: "mt-opir-portal",
                    name: "Office of Public Information Requests portal",
                    summary: "Agencies reporting to the Governor take requests only through the OPIR portal (mt-pir.arkcase.us).",
                    isRequired: true
                ),
            ]
        case .local:
            []
        }
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "mt-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Complaint for a denial, or against a state agency for a missed deadline (MCA § 2-6-1009). The court may award fees to the prevailing party.",
                filingWindow: nil,
                practiceNote: "No statute sets a filing window."
            ),
        ]
    }

    var appealGuidance: String {
        "Montana has no administrative appeal. File a complaint in district court to challenge a denial, or a state agency's missed deadline. The constitution's right to know weighs against secrecy except where individual privacy clearly exceeds the merits of disclosure."
    }

    var practiceNotes: [String] {
        switch agency {
        case .state:
            [
                "After acknowledging, a state agency has 5 working days for a single, specific, readily available record, or 90 days from acknowledgment for anything else; 6 months if it explains in writing why 90 days isn't feasible (MCA § 2-6-1006(3)).",
                "Record the acknowledgment as an extension (Acknowledged: 90 days) so the 90-day clock runs from its date.",
                "The 5-working-day track doesn't cover requests about a specific person or property, such as licenses or permits (§ 2-6-1006(3)(a)(ii)).",
                "Agencies reporting to the Governor accept requests only through the OPIR portal, and OPIR rejects anonymous requests.",
                "Answer a clarification request within 30 days or the agency may close the request (§ 2-6-1006(3)(c)).",
                "MCA § 1-1-216 literally makes Saturday a business day; Custodian counts Monday to Friday.",
            ]
        case .local:
            [
                "Local governments have no fixed deadline; they must respond in a timely manner (MCA § 2-6-1006(2)).",
                "Follow the local government's posted request process.",
                "Phrase the request as a single, specific, clearly identifiable record where you can.",
            ]
        }
    }

    var extensionTiers: [ExtensionTier] {
        switch agency {
        case .state:
            [
                ExtensionTier(
                    id: "mt-acknowledged-90",
                    name: "Acknowledged: 90 days",
                    window: .calendarDays(90),
                    anchor: .notice,
                    citation: "MCA § 2-6-1006(3)(b)(i)(A)",
                    note: "Ninety days from the agency's acknowledgment. Use the acknowledgment's date as the notice date.",
                    requiresNoticeWithinOriginalWindow: true
                ),
                ExtensionTier(
                    id: "mt-single-record",
                    name: "Acknowledged: single record",
                    window: .businessDays(5),
                    anchor: .notice,
                    citation: "MCA § 2-6-1006(3)(a)(i)(B)",
                    note: "A single, specific, readily available record: 5 working days from the acknowledgment."
                ),
            ]
        case .local:
            []
        }
    }

    /// A state agency's clock is suspended while it waits for a fee
    /// payment or a clarification (MCA § 2-6-1006(3)(b)(ii), (3)(c)).
    var tollingRules: [TollingRule] {
        guard agency == .state else { return [] }
        return [
            TollingRule(id: "mt-fee-estimate", name: "Waiting for fee payment", citation: "MCA § 2-6-1006(3)(b)(ii)"),
            TollingRule(id: "mt-clarification", name: "Waiting for clarification", citation: "MCA § 2-6-1006(3)(c)", note: "The agency may close the request after 30 days without an answer."),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "mt-rtk-privacy", name: "Individual privacy", citation: "Mont. Const. art. II, §§ 9–10; MCA § 2-6-1002(1)(a)", summary: "Only where privacy clearly exceeds the merits of disclosure."),
            ExemptionDescriptor(id: "mt-rtk-judicial-deliberations", name: "Judicial deliberations", citation: "MCA § 2-6-1002(1)(b)"),
            ExemptionDescriptor(id: "mt-rtk-system-security", name: "Facility and IT security", citation: "MCA § 2-6-1002(1)(c)"),
            ExemptionDescriptor(id: "mt-rtk-statutory", name: "Confidential by statute or court decision", citation: "MCA § 2-6-1002(1)(d)"),
            ExemptionDescriptor(id: "mt-rtk-safety", name: "Individual or public safety", citation: "MCA § 2-6-1003(2)"),
            ExemptionDescriptor(id: "mt-rtk-donor-restrictions", name: "Private donor restrictions", citation: "MCA § 2-6-1003(3)"),
            ExemptionDescriptor(id: "mt-rtk-wildlife-location", name: "Wildlife location data", citation: "MCA § 2-6-1003(4)"),
            ExemptionDescriptor(id: "mt-rtk-ccji", name: "Confidential criminal justice information", citation: "MCA § 44-5-303"),
            ExemptionDescriptor(id: "mt-rtk-privileged", name: "Privileged information", citation: "MCA § 2-6-1006(3)(a)(i)", summary: "Attorney-client and work product."),
            ExemptionDescriptor(id: "mt-rtk-distribution-lists", name: "Distribution lists", citation: "MCA § 2-6-1017"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Identify the records clearly; date ranges, names and contract numbers help."
        )
        if agency == .state, draft.submissionMethod != nil, draft.submissionMethod != .portal {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Many Montana state agencies take requests only through the OPIR portal.",
                suggestion: "Agencies reporting to the Governor route every request through mt-pir.arkcase.us."
            ))
        }
        if agency == .state, draft.requesterName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "No requester name.",
                suggestion: "The OPIR portal rejects anonymous requests; give your name, address, phone and email."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
