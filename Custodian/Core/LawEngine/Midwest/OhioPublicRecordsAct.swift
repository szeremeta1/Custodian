//
//  OhioPublicRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Ohio Public Records Act — R.C. 149.43 (version effective September 7,
//  2026) and R.C. 2743.75. Research, sources and verification dates:
//  Docs/Jurisdictions/OH.md.
//

import Foundation

nonisolated struct OhioPublicRecordsAct: PublicRecordsLaw {
    static let lawID = "us-oh-pra"

    var id: String { Self.lawID }
    var displayName: String { "Ohio Public Records Act" }
    var citation: String { "R.C. 149.43" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-OH", name: "Ohio", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Public Records Act",
            requestNoun: "Public Records Request",
            custodianTitle: "Person Responsible for Public Records",
            denialTerm: "Denial",
            appealVenues: [
                "Complaint to the Public Office",
                "Court of Claims",
                "Mandamus",
            ]
        )
    }

    /// R.C. 149.43(B)(1): records are "promptly prepared and made available
    /// for inspection", and copies are provided "within a reasonable period
    /// of time". No number of days, and no deemed denial.
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.ohio }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "oh-court-of-claims-complaint",
                name: "Court of Claims Public Records Complaint",
                summary: "The R.C. 2743.75 complaint form ($25 filing fee), filed with the Court of Claims or the county common pleas clerk.",
                isRequired: false
            ),
            FormDescriptor(
                id: "oh-noncommercial-certification",
                name: "Non-Commercial Certification",
                summary: "A written certification that records aren’t for commercial purposes, which lifts the ten-per-month limit on mailed records (R.C. 149.43(B)(7)(c)).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "oh-cure-complaint",
                name: "Complaint to the public office",
                summary: "Required before any lawsuit since April 9, 2025: serve a complaint on the office, which then has three business days to cure (R.C. 149.43(C)(1)). The suit must include a written affirmation that you did, or it’s dismissed.",
                filingWindow: nil,
                practiceNote: "Keep proof of when you sent it; wait three business days before filing."
            ),
            AppealVenue(
                id: "oh-court-of-claims",
                name: "Court of Claims",
                isCourt: true,
                summary: "A $25 complaint under R.C. 2743.75, sent to mediation, then a special master’s report on business-day timelines. No lawyer needed; attorney fees aren’t recoverable.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Choosing this route bars mandamus for the same request."
            ),
            AppealVenue(
                id: "oh-mandamus",
                name: "Mandamus",
                isCourt: true,
                summary: "A mandamus action in the common pleas court, court of appeals or Supreme Court (R.C. 149.43(C)(1)(b)). Statutory damages of $100 per business day up to $1,000 if the request was hand-delivered, sent electronically or by certified mail; attorney fees are discretionary.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Choosing this route bars the Court of Claims for the same request."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "oh-a1a", name: "Medical records", citation: "R.C. 149.43(A)(1)(a)",
                                summary: "Medical records."),
            ExemptionDescriptor(id: "oh-a1g", name: "Trial preparation records", citation: "R.C. 149.43(A)(1)(g)",
                                summary: "Trial preparation records."),
            ExemptionDescriptor(id: "oh-a1h", name: "Confidential law enforcement investigatory records", citation: "R.C. 149.43(A)(1)(h), (A)(2)",
                                summary: "Law enforcement records whose release would create a listed high probability of harm."),
            ExemptionDescriptor(id: "oh-a1p", name: "Public service worker residential information", citation: "R.C. 149.43(A)(1)(p)",
                                summary: "Residential and familial information of designated public service workers."),
            ExemptionDescriptor(id: "oh-a1v", name: "Prohibited by state or federal law", citation: "R.C. 149.43(A)(1)(v)",
                                summary: "Records whose release is prohibited by other law, including privilege, FERPA and HIPAA."),
            ExemptionDescriptor(id: "oh-a1dd", name: "Personal information", citation: "R.C. 149.43(A)(1)(dd)",
                                summary: "Personal information as defined in R.C. 149.45, such as Social Security and account numbers."),
            ExemptionDescriptor(id: "oh-a1jj", name: "Restricted camera recordings", citation: "R.C. 149.43(A)(1)(jj)",
                                summary: "Restricted portions of body-worn and dashboard camera recordings."),
            ExemptionDescriptor(id: "oh-a1yy", name: "License plate reader data", citation: "R.C. 149.43(A)(1)(yy)",
                                summary: "Images and data captured by automated license plate recognition systems."),
            ExemptionDescriptor(id: "oh-a1zz", name: "Attorney work product", citation: "R.C. 149.43(A)(1)(zz)",
                                summary: "Attorney work product records."),
            ExemptionDescriptor(id: "oh-a1aaa", name: "Future calendar entries", citation: "R.C. 149.43(A)(1)(aaa)",
                                summary: "Entries on an elected official’s public calendar for dates after the request."),
        ]
    }

    var appealGuidance: String {
        """
        A denial must explain its legal authority, in writing if your request \
        was written (R.C. 149.43(B)(3)). Before suing, serve a complaint on the \
        office and give it three business days to cure. Then choose one route: \
        a $25 complaint in the Court of Claims (mediation first, no attorney \
        fees) or a mandamus action (statutory damages and possible attorney \
        fees). You can’t pursue both for the same request.
        """
    }

    var practiceNotes: [String] {
        [
            "There’s no fixed deadline: inspection must be prompt and copies provided within a reasonable time. Set a follow-up date by hand.",
            "Send requests by email, portal, hand delivery or certified mail. Only those qualify for statutory damages (R.C. 149.43(C)(3)).",
            "Writing, identity and purpose aren’t required, and the office must tell you so before asking (R.C. 149.43(B)(4)–(5)).",
            "An overbroad request may be denied, but the office must let you revise it (R.C. 149.43(B)(2)).",
            "Copies are at actual cost; labor isn’t chargeable for ordinary requests.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "person responsible for public records")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The Public Records Act") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()

        if draft.submissionMethod == .mail || draft.submissionMethod == .fax {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Ordinary mail and fax don’t qualify for statutory damages.",
                suggestion: "Statutory damages require hand delivery, electronic submission or certified mail (R.C. 149.43(C)(3)). Send it by email or certified mail."
            ))
        }

        if MidwestLawChecks.containsAny(lowered, of: ["calendar", "schedule"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Future calendar entries are exempt.",
                suggestion: "Entries on an elected official’s calendar for dates after the request are excluded (R.C. 149.43(A)(1)(aaa)); ask for past entries."
            ))
        }

        if MidwestLawChecks.containsAny(lowered, of: ["within 10 days", "within ten days", "within 5 days", "within five days"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Ohio law sets no fixed number of days.",
                suggestion: "Cite R.C. 149.43(B)(1)’s “promptly” and “within a reasonable period of time” instead of a statutory deadline that doesn’t exist."
            ))
        }

        return issues
    }
}
