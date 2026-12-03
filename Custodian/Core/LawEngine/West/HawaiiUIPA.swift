//
//  HawaiiUIPA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Hawaii Uniform Information Practices Act (Modified) — HRS ch. 92F, with
//  the Office of Information Practices' rules in HAR chs. 2-71 and 2-73
//  (proposed to become chs. 3-200 and 3-201; hearing December 1, 2026).
//  Research and sources: Docs/Jurisdictions/HI.md.
//

import Foundation

nonisolated struct HawaiiUIPA: PublicRecordsLaw {
    static let lawID = "us-hi-uipa"

    var id: String { Self.lawID }
    var displayName: String { "Hawaii UIPA" }
    var statuteName: String { "Hawaii Uniform Information Practices Act (Modified)" }
    var citation: String { "HRS ch. 92F; HAR chs. 2-71, 2-73" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-HI", name: "Hawaii", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "UIPA",
            requestNoun: "UIPA Record Request",
            custodianTitle: "UIPA Coordinator",
            denialTerm: "Denial of Access",
            appealVenues: ["Office of Information Practices", "Circuit Court"]
        )
    }

    /// Ten business days after receipt of a formal written request, the day
    /// of receipt excluded (HAR § 2-71-13; HRS § 1-29): the records for
    /// plainly public ones, otherwise a notice, with disclosure 5 business
    /// days after the notice or prepayment.
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.hawaii }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "hi-oip-request",
                name: "Request to Access a Government Record",
                summary: "OIP's model form (April 2026). Optional; an alias is acceptable and no ID or purpose is needed.",
                isRequired: false
            ),
            FormDescriptor(
                id: "hi-oip-rfa",
                name: "Request for Assistance to OIP",
                summary: "Asks the Office of Information Practices to help or to treat the matter as an appeal.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "hi-oip-appeal",
                name: "Office of Information Practices",
                summary: "Free appeal of a denial or non-response; no exhaustion needed (HRS § 92F-15.5; HAR § 2-73-12).",
                // One year; 365 days is a day early across a February 29.
                filingWindow: .calendarDays(365),
                practiceNote: "One year from the written denial, or from the last day of the agency's response period."
            ),
            AppealVenue(
                id: "hi-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "Action to compel, heard de novo; a prevailing requester recovers fees (HRS § 92F-15).",
                // Two years; 730 days is a day early across a February 29.
                filingWindow: .calendarDays(730),
                practiceNote: "Two years from the denial. Give OIP written notice when you file (HRS § 92F-15.3)."
            ),
        ]
    }

    var appealGuidance: String {
        "Appeal a denial, or the agency's failure to respond, to the Office of Information Practices within one year, free and without a lawyer. Or sue in circuit court within two years; a requester who wins recovers attorney fees. You don't have to go to OIP first."
    }

    var practiceNotes: [String] {
        [
            "Send a formal written request with your contact details, a reasonable description of the record, and whether you want to inspect or get copies (HAR § 2-71-12).",
            "In extenuating circumstances the agency may take up to 20 business days to send its notice, if it acknowledges within the first 10 (HAR § 2-71-13(c)).",
            "Voluminous requests may be released in increments of up to 20 business days each (HAR § 2-71-15(b)).",
            "If you don't respond within 20 business days after the agency's notice, the request may be treated as abandoned (HAR § 2-71-16).",
            "Ask for a fee waiver by describing how you'll share the records with the public (HAR § 2-71-32).",
            "OIP won't forward a request; send it to the agency that keeps the record.",
            "OIP's rules are being replaced (new HAR chs. 3-200 and 3-201); deadlines are expected to stay the same but fees to double.",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "hi-extenuating",
                name: "Extenuating circumstances",
                totalBusinessDays: 20,
                citation: "HAR §§ 2-71-13(c), 2-71-15(a)",
                note: "The agency's notice may come as late as 20 business days after receipt, if it acknowledged within the first 10."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "hi-uipa-privacy", name: "Clearly unwarranted invasion of privacy", citation: "HRS §§ 92F-13(1), 92F-14", summary: "Privacy balanced against the public interest."),
            ExemptionDescriptor(id: "hi-uipa-privacy-medical", name: "Medical and psychological information", citation: "HRS § 92F-14(b)(1)"),
            ExemptionDescriptor(id: "hi-uipa-privacy-criminal-investigation", name: "Criminal investigation information", citation: "HRS § 92F-14(b)(2)"),
            ExemptionDescriptor(id: "hi-uipa-privacy-social-services", name: "Social services eligibility", citation: "HRS § 92F-14(b)(3)"),
            ExemptionDescriptor(id: "hi-uipa-privacy-personnel", name: "Personnel files", citation: "HRS § 92F-14(b)(4)", summary: "Misconduct leading to suspension or discharge can become public."),
            ExemptionDescriptor(id: "hi-uipa-privacy-finances", name: "Personal finances", citation: "HRS § 92F-14(b)(6)"),
            ExemptionDescriptor(id: "hi-uipa-privacy-licensing", name: "License fitness inquiries", citation: "HRS § 92F-14(b)(7)"),
            ExemptionDescriptor(id: "hi-uipa-litigation", name: "Records not discoverable in litigation", citation: "HRS § 92F-13(2)"),
            ExemptionDescriptor(id: "hi-uipa-frustration", name: "Frustration of a legitimate government function", citation: "HRS § 92F-13(3)", summary: "Shown record by record; no blanket deliberative privilege (Peer News, 2018)."),
            ExemptionDescriptor(id: "hi-uipa-confidential-by-law", name: "Protected by law or court order", citation: "HRS § 92F-13(4)"),
            ExemptionDescriptor(id: "hi-uipa-legislative", name: "Legislative working papers", citation: "HRS § 92F-13(5)"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the record reasonably: its name, subject, date and location if known (HAR § 2-71-12(b)(2))."
        )
        let lowered = draft.bodyText.lowercased()
        if !lowered.contains("copy") && !lowered.contains("copies") && !lowered.contains("inspect") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "The request doesn't say whether you want to inspect or get copies.",
                suggestion: "A formal UIPA request should say which, and how you want them delivered (HAR § 2-71-12(b)(4))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
