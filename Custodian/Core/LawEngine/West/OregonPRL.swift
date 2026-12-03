//
//  OregonPRL.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Oregon Public Records Law — ORS 192.311 to 192.478. Research and
//  sources: Docs/Jurisdictions/OR.md.
//

import Foundation

nonisolated struct OregonPRL: PublicRecordsLaw {
    static let lawID = "us-or-prl"

    var id: String { Self.lawID }
    var displayName: String { "Oregon Public Records Law" }
    var citation: String { "ORS 192.311–192.478" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-OR", name: "Oregon", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Oregon PRL",
            requestNoun: "Public Records Request",
            custodianTitle: "Public Records Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Attorney General",
                "District Attorney",
                "Public Records Advocate",
                "Circuit Court",
            ]
        )
    }

    /// The agency must acknowledge (or complete) within five business days
    /// of receipt (ORS 192.324(2)). "Business day" also excludes days no
    /// paid employee of the body works (ORS 192.311(1)), which only the
    /// agency knows; the holiday calendar covers the rest.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.oregon }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson, .fax] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "or-ag-petition",
                name: "Petition for Public Records Order (Attorney General)",
                summary: "Optional form for asking the Attorney General to review a state agency's denial; any petition with the ORS 192.422(1) details works.",
                isRequired: false
            ),
            FormDescriptor(
                id: "or-pra-support",
                name: "Public Records Advocate support request",
                summary: "Asks the Public Records Advocate for facilitated dispute resolution (oregon.gov/pra).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "or-ag-petition",
                name: "Attorney General (state agencies)",
                summary: "Petition for an order compelling disclosure (ORS 192.411). Required before suing a state agency, except one headed by an elected official.",
                filingWindow: nil,
                practiceNote: "The AG must decide within 7 days of receiving the petition (ORS 192.418); silence is a denial of the petition."
            ),
            AppealVenue(
                id: "or-da-petition",
                name: "District Attorney (local bodies)",
                summary: "Petition the county district attorney to review a local body's denial (ORS 192.415).",
                filingWindow: nil,
                practiceNote: "Same 7-day decision period as the Attorney General (ORS 192.418)."
            ),
            AppealVenue(
                id: "or-pra-fdr",
                name: "Public Records Advocate",
                summary: "Facilitated dispute resolution for state agencies (ORS 192.464).",
                filingWindow: nil,
                practiceNote: "Finishes within 21 days of the request unless the parties extend it."
            ),
            AppealVenue(
                id: "or-circuit",
                name: "Circuit Court",
                isCourt: true,
                summary: "De novo review after the AG or DA rules, or directly against an elected official (ORS 192.411(2), 192.415(1)(b), 192.431).",
                filingWindow: nil,
                practiceNote: "The statute sets no limitations period; a requester who prevails recovers attorney fees (ORS 192.431)."
            ),
        ]
    }

    var appealGuidance: String {
        "Oregon has no internal agency appeal. For a state agency, petition the Attorney General; for a city, county or district, petition the district attorney. Either must rule within 7 days. If the petition is denied, go to circuit court. Denials by elected officials go straight to circuit court. No statutory filing deadline applies to any of these."
    }

    var practiceNotes: [String] {
        [
            "The agency must acknowledge within 5 business days and then, within 10 more business days, complete the request or give a written estimated completion date (ORS 192.324, 192.329).",
            "Missing either deadline is treated as a denial you can petition (ORS 192.407(1)(a)).",
            "Requests must be in writing; follow the agency's posted procedure and address it to the person it names (ORS 192.324).",
            "Fees over $25 require a written estimate first, and the clock pauses until you pay or the agency waives; unpaid requests close after 60 days (ORS 192.324(4), 192.329(3)).",
            "Ask for a fee waiver by explaining how disclosure primarily benefits the general public (ORS 192.324(5)).",
            "If you're suing or have a tort claim against the body, also send the request to its attorney (ORS 192.314(2)).",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "or-acknowledged",
                name: "Acknowledged; completion or estimate due",
                window: .businessDays(10),
                anchor: .originalDeadline,
                citation: "ORS 192.329(5)",
                note: "Once acknowledged, the agency has 10 more business days to finish or send a written estimated completion date; record the estimated date with Grant Extension when it arrives.",
                lateNoticeConsequence: "A late acknowledgment is treated as a denial under ORS 192.407(1)(a)."
            ),
        ]
    }

    /// The clock pauses while the agency waits for fees or clarification;
    /// the request closes after 60 days without an answer (ORS 192.329).
    var tollingRules: [TollingRule] {
        [
            TollingRule(id: "or-fee-payment", name: "Waiting for fee payment or waiver", citation: "ORS 192.329(3)", note: "Closes if unpaid 60 days after the estimate."),
            TollingRule(id: "or-clarification", name: "Waiting for clarification", citation: "ORS 192.329(4)", note: "Closes if unanswered for 60 days."),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "or-prl-litigation", name: "Pending or likely litigation", citation: "ORS 192.345(1)", summary: "Conditional; ends when the litigation does."),
            ExemptionDescriptor(id: "or-prl-trade-secrets", name: "Trade secrets", citation: "ORS 192.345(2)", summary: "Conditional."),
            ExemptionDescriptor(id: "or-prl-criminal-investigatory", name: "Criminal investigatory information", citation: "ORS 192.345(3)", summary: "Conditional; arrest records and crime reports stay public."),
            ExemptionDescriptor(id: "or-prl-personnel-discipline", name: "Personnel discipline", citation: "ORS 192.345(12)", summary: "Conditional."),
            ExemptionDescriptor(id: "or-prl-security-measures", name: "Security measures", citation: "ORS 192.345(23)", summary: "Conditional."),
            ExemptionDescriptor(id: "or-prl-body-camera", name: "Body-worn camera recordings", citation: "ORS 192.345(40)", summary: "Conditional, with the subsection's own release rules."),
            ExemptionDescriptor(id: "or-prl-internal-advisory", name: "Internal advisory communications", citation: "ORS 192.355(1)", summary: "Pre-decisional opinion, not purely factual material."),
            ExemptionDescriptor(id: "or-prl-personal-privacy", name: "Personal privacy", citation: "ORS 192.355(2)", summary: "Unreasonable invasion of privacy unless clear and convincing public interest."),
            ExemptionDescriptor(id: "or-prl-employee-contact", name: "Public employee contact information", citation: "ORS 192.355(3)", summary: "Home address, personal phone and email; see ORS 192.363."),
            ExemptionDescriptor(id: "or-prl-confidential-submission", name: "Information submitted in confidence", citation: "ORS 192.355(4)"),
            ExemptionDescriptor(id: "or-prl-federal-law", name: "Prohibited by federal law", citation: "ORS 192.355(8)", summary: "The denial must name the federal law."),
            ExemptionDescriptor(id: "or-prl-state-law", name: "Confidential under Oregon law", citation: "ORS 192.355(9)", summary: "Includes privileges such as lawyer-client; the denial must name the law."),
            ExemptionDescriptor(id: "or-prl-cybersecurity", name: "Cybersecurity", citation: "ORS 192.355(47)"),
            ExemptionDescriptor(id: "or-prl-medical", name: "Medical and psychiatric records", citation: "ORS 192.398(1)", summary: "Under 75 years old, about a living person."),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the records specifically enough for the agency to find them."
        )
        let lowered = draft.bodyText.lowercased()
        if lowered.contains("waive") || lowered.contains("waiver") {
            if !lowered.contains("public interest") && !lowered.contains("benefit") {
                issues.append(ValidationIssue(
                    severity: .warning,
                    message: "The fee waiver request doesn't say how the public benefits.",
                    suggestion: "ORS 192.324(5) lets the agency waive fees when release primarily benefits the general public; explain how."
                ))
            }
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
