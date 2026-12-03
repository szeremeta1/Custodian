//
//  MichiganFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Michigan Freedom of Information Act, 1976 PA 442 — MCL 15.231 et seq.
//  Research, sources and verification dates: Docs/Jurisdictions/MI.md.
//

import Foundation

nonisolated struct MichiganFOIA: PublicRecordsLaw {
    static let lawID = "us-mi-foia"

    var id: String { Self.lawID }
    var displayName: String { "Michigan FOIA" }
    var statuteName: String { "Michigan Freedom of Information Act" }
    var citation: String { "MCL 15.231 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MI", name: "Michigan", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "FOIA Coordinator",
            denialTerm: "Final Determination to Deny",
            appealVenues: [
                "Head of the Public Body",
                "Circuit Court or Court of Claims",
            ]
        )
    }

    /// MCL 15.235(2): five business days after the public body receives
    /// the request. An emailed request isn't received until one business
    /// day after it's sent (MCL 15.235(1)); see `practiceNotes`.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.michigan }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .fax, .inPerson]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "mi-foia-agency-form",
                name: "Agency FOIA Request Form",
                summary: "Many departments offer a form (Michigan State Police: DIR-101). A written request in any form is valid if it includes your name, address and phone or email (MCL 15.233).",
                isRequired: false
            ),
            FormDescriptor(
                id: "mi-foia-indigency-affidavit",
                name: "Indigency Affidavit",
                summary: "Waives the first $20 of fees for an indigent requester (MCL 15.234(2)).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "mi-head-appeal",
                name: "Appeal to the head of the public body",
                summary: "A written appeal that uses the word “appeal” and says why the denial should be reversed (MCL 15.240(1)(a)). The head decides within 10 business days, extendable once by 10; a board decides at its next regular meeting.",
                filingWindow: nil,
                practiceNote: "No filing deadline, but the 180-day court deadline keeps running from the original denial."
            ),
            AppealVenue(
                id: "mi-court",
                name: "Circuit Court or Court of Claims",
                isCourt: true,
                summary: "An action to compel disclosure: the Court of Claims for a state body, otherwise the circuit court (MCL 15.240(1)(b)). A prevailing requester recovers attorney fees; an arbitrary and capricious denial adds a $1,000 fine and $1,000 in punitive damages.",
                filingWindow: .calendarDays(180),
                practiceNote: "File within 180 days of the public body’s final determination to deny."
            ),
            AppealVenue(
                id: "mi-fee-court",
                name: "Fee challenge in court",
                isCourt: true,
                summary: "An action to reduce an unlawful fee (MCL 15.240a), after any fee appeal the body’s procedures offer.",
                filingWindow: .calendarDays(45),
                practiceNote: "File within 45 days of receiving the fee notice or the decision on a fee appeal."
            ),
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "mi-ten-day",
                name: "Extension (up to 10 business days)",
                window: .businessDays(10),
                anchor: .originalDeadline,
                citation: "MCL 15.235(2)",
                note: "Only one extension is allowed. The written notice must give the reasons and the date the body will respond (MCL 15.235(7)).",
                requiresNoticeWithinOriginalWindow: true
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "mi-foia-a", name: "Personal privacy", citation: "MCL 15.243(1)(a)",
                                summary: "Information of a personal nature whose disclosure would be a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "mi-foia-b", name: "Law enforcement investigations", citation: "MCL 15.243(1)(b)",
                                summary: "Investigating records compiled for law enforcement purposes, to the extent disclosure would cause a listed harm."),
            ExemptionDescriptor(id: "mi-foia-d", name: "Exempt by statute", citation: "MCL 15.243(1)(d)",
                                summary: "Records specifically exempted from disclosure by another statute."),
            ExemptionDescriptor(id: "mi-foia-f", name: "Trade secrets", citation: "MCL 15.243(1)(f)",
                                summary: "Trade secrets or commercial or financial information voluntarily provided, under conditions."),
            ExemptionDescriptor(id: "mi-foia-g", name: "Attorney-client privilege", citation: "MCL 15.243(1)(g)",
                                summary: "Information subject to the attorney-client privilege."),
            ExemptionDescriptor(id: "mi-foia-h", name: "Other privileges", citation: "MCL 15.243(1)(h)",
                                summary: "Privileges recognized by statute or court rule."),
            ExemptionDescriptor(id: "mi-foia-m", name: "Frank communications", citation: "MCL 15.243(1)(m)",
                                summary: "Advisory communications within or between public bodies, subject to a public-interest balancing test."),
            ExemptionDescriptor(id: "mi-foia-s", name: "Law enforcement agency records", citation: "MCL 15.243(1)(s)",
                                summary: "Listed law enforcement records, including the agency’s personnel records."),
            ExemptionDescriptor(id: "mi-foia-u", name: "Security measures", citation: "MCL 15.243(1)(u)",
                                summary: "Records of a public body’s security measures."),
            ExemptionDescriptor(id: "mi-foia-w", name: "Social Security numbers", citation: "MCL 15.243(1)(w)",
                                summary: "Information that would disclose an individual’s Social Security number."),
            ExemptionDescriptor(id: "mi-foia-y", name: "Cybersecurity", citation: "MCL 15.243(1)(y)",
                                summary: "Cybersecurity plans, assessments or vulnerabilities."),
        ]
    }

    var appealGuidance: String {
        """
        A denial can be appealed in writing to the head of the public body \
        (use the word “appeal”), who has 10 business days to decide, or taken \
        straight to court: the Court of Claims for a state body, otherwise the \
        circuit court. A lawsuit must be filed within 180 days of the final \
        determination to deny. Fee disputes have their own 45-day court deadline.
        """
    }

    var practiceNotes: [String] {
        [
            "An emailed request isn’t received until one business day after it’s sent (MCL 15.235(1)), so the agency’s five business days effectively start a day later. Custodian counts from the date you enter; adjust it if you emailed.",
            "Put “FOIA Request” in the subject line or on the envelope. Then silence is a final denial you can appeal, and late responses cut labor fees by 5% a day (MCL 15.235(3), 15.234(9)).",
            "Include your full name, address and a phone number or email address (MCL 15.233), or the request can be refused.",
            "The Governor’s and Lieutenant Governor’s offices, the Legislature and the courts aren’t covered. Ask the department that holds the records.",
            "Fees follow a fixed itemization form; deposits are capped at half the estimate and only when it exceeds $50. Pay within 45 days or the request is abandoned.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "FOIA coordinator")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "FOIA") { issues.append(questions) }
        let lowered = (draft.title + "\n" + draft.bodyText).lowercased()
        let agency = draft.agencyName.lowercased()

        if MidwestLawChecks.isAnonymous(draft) {
            issues.append(ValidationIssue(
                severity: .error,
                message: "Michigan FOIA requests must include your name.",
                suggestion: "MCL 15.233 requires your complete name, address and a phone number or email address. Add your name in Settings → Requester."
            ))
        }

        let opening = String(lowered.prefix(2000))
        let labels = ["foia", "freedom of information", "15.231", "information", "copy"]
        if !MidwestLawChecks.containsAny(opening, of: labels) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "The request doesn’t identify itself as a FOIA request.",
                suggestion: "Say “FOIA Request” in the subject line or opening. Without it, an ignored request may not count as a denial you can appeal (MCL 15.235(3))."
            ))
        }

        if MidwestLawChecks.containsAny(agency, of: ["governor", "legislature", "house of representatives", "senate", "court"]) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This body may not be covered by Michigan FOIA.",
                suggestion: "The Governor’s and Lieutenant Governor’s offices, the Legislature and the judiciary are excluded (MCL 15.232). Request the records from the department that holds them."
            ))
        }

        return issues
    }
}
