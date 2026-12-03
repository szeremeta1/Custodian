//
//  WashingtonPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Washington Public Records Act — RCW 42.56. Research and sources:
//  Docs/Jurisdictions/WA.md.
//

import Foundation

nonisolated struct WashingtonPRA: PublicRecordsLaw {
    static let lawID = "us-wa-pra"

    var id: String { Self.lawID }
    var displayName: String { "Washington Public Records Act" }
    var citation: String { "RCW 42.56" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-WA", name: "Washington", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Public Records Officer",
            denialTerm: "Claim of Exemption",
            appealVenues: [
                "Agency internal review",
                "Attorney General review",
                "Superior Court",
            ]
        )
    }

    /// Five business days after receipt, the day of receipt excluded
    /// (RCW 42.56.520(1); WAC 44-14-040). The response may be the records,
    /// an acknowledgment with a reasonable estimate, a request for
    /// clarification, or a denial. Silence is a violation, not a deemed
    /// denial.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.washington }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson, .fax] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "wa-internal-review",
                name: "Agency internal review",
                summary: "Ask the agency to review its denial (RCW 42.56.520(4)).",
                filingWindow: nil,
                practiceNote: "Review is deemed complete at the end of the second business day after the denial, so it never blocks a lawsuit for long."
            ),
            AppealVenue(
                id: "wa-ag-review",
                name: "Attorney General review",
                summary: "For state agencies' claims of exemption only: the AG issues a written opinion (RCW 42.56.530; WAC 44-06-160).",
                filingWindow: nil,
                practiceNote: "Email publicrecords@atg.wa.gov. The opinion is advisory, and it's unsettled whether asking for it pauses the one-year limit; assume it doesn't."
            ),
            AppealVenue(
                id: "wa-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Action to compel disclosure; a prevailing requester recovers costs and fees, and the court may award up to $100 a day (RCW 42.56.550).",
                // One year (RCW 42.56.550(6)); 365 days is a day early across
                // a February 29, which errs on the safe side.
                filingWindow: .calendarDays(365),
                practiceNote: "The year runs from the agency's claim of exemption or its last installment of records, not from your request."
            ),
        ]
    }

    var appealGuidance: String {
        "Ask the agency to review the denial; that review is deemed done after two business days. For state agencies you can also ask the Attorney General for an advisory opinion. To enforce, sue in superior court within one year of the claim of exemption or the last installment of records."
    }

    var practiceNotes: [String] {
        [
            "The 5-business-day response is usually an acknowledgment with an estimate; there is no fixed production deadline, only a reasonable one you can challenge in court.",
            "Ask for records you can identify; a request for all or substantially all of an agency's records can be refused (RCW 42.56.080(1)).",
            "You don't need to give a reason or ID, but lists of individuals can't be used for commercial purposes (RCW 42.56.070(8)).",
            "Agencies may deny bot-generated requests when several arrive from the same requester within 24 hours (RCW 42.56.080(3)); don't batch-file to one agency by script.",
            "Records may come in installments; if you don't pick one up or pay for it, the agency may stop (RCW 42.56.120(4)).",
            "Every withholding must cite a specific exemption with a brief explanation (RCW 42.56.210(3)).",
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "wa-pra-other-statute", name: "Other statutes", citation: "RCW 42.56.070(1)", summary: "Exempted by another statute, including attorney-client privilege."),
            ExemptionDescriptor(id: "wa-pra-commercial-lists", name: "Lists of individuals for commercial use", citation: "RCW 42.56.070(8)"),
            ExemptionDescriptor(id: "wa-pra-personal-info", name: "Personal information", citation: "RCW 42.56.230", summary: "Students, patients, welfare recipients and more."),
            ExemptionDescriptor(id: "wa-pra-investigative", name: "Investigative records", citation: "RCW 42.56.240(1)", summary: "Nondisclosure essential to law enforcement or privacy."),
            ExemptionDescriptor(id: "wa-pra-witness-victim", name: "Witness, victim or complainant identity", citation: "RCW 42.56.240(2)"),
            ExemptionDescriptor(id: "wa-pra-employment", name: "Employment and licensing", citation: "RCW 42.56.250", summary: "Test questions, job applications, some personnel information."),
            ExemptionDescriptor(id: "wa-pra-real-estate", name: "Real estate appraisals", citation: "RCW 42.56.260"),
            ExemptionDescriptor(id: "wa-pra-proprietary", name: "Financial, commercial and proprietary", citation: "RCW 42.56.270"),
            ExemptionDescriptor(id: "wa-pra-deliberative", name: "Deliberative process", citation: "RCW 42.56.280", summary: "Until the record is cited in a final agency action."),
            ExemptionDescriptor(id: "wa-pra-controversy", name: "Agency party to a controversy", citation: "RCW 42.56.290", summary: "Not discoverable under civil discovery rules."),
            ExemptionDescriptor(id: "wa-pra-health-care", name: "Health care information", citation: "RCW 42.56.360"),
            ExemptionDescriptor(id: "wa-pra-security", name: "Security", citation: "RCW 42.56.420", summary: "Vulnerability assessments and response plans."),
            ExemptionDescriptor(id: "wa-pra-election-security", name: "Election security", citation: "RCW 42.56.425"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "The PRA covers identifiable records; describe them well enough for the agency to find them (RCW 42.56.080(1))."
        )
        let lowered = draft.bodyText.lowercased()
        if lowered.contains("all records") && !WesternLawChecks.mentionsYear(lowered) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "\u{201C}All records\u{201D} without limits may be refused as overbroad.",
                suggestion: "An agency need not answer a request for all or substantially all of its records (RCW 42.56.080(1)(a)); add subjects, offices and dates."
            ))
        }
        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Commercial use: lists of individuals can't be released for it.",
                suggestion: "RCW 42.56.070(8) bars releasing lists of individuals for commercial purposes."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
