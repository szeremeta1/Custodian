//
//  IllinoisFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Illinois Freedom of Information Act — 5 ILCS 140. Research, sources and
//  verification dates: Docs/Jurisdictions/IL.md.
//

import Foundation

nonisolated struct IllinoisFOIA: PublicRecordsLaw {
    static let lawID = "us-il-foia"

    var id: String { Self.lawID }
    var displayName: String { "Illinois FOIA" }
    var statuteName: String { "Illinois Freedom of Information Act" }
    var citation: String { "5 ILCS 140" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-IL", name: "Illinois", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "FOIA Officer",
            denialTerm: "Denial",
            appealVenues: ["Public Access Counselor", "Circuit Court"]
        )
    }

    /// 5 ILCS 140/3(d): "within 5 business days after its receipt of the
    /// request". Day one is the first business day after receipt, and
    /// silence is a denial.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.illinois }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .fax, .inPerson]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "il-pac-request-for-review",
                name: "PAC Request for Review",
                summary: "A signed written request to the Public Access Counselor with a copy of your FOIA request and every response (5 ILCS 140/9.5(a)).",
                isRequired: false
            ),
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "il-five-day",
                name: "Extension (5 business days)",
                window: .businessDays(5),
                anchor: .originalDeadline,
                citation: "5 ILCS 140/3(e)–(f)",
                note: "Allowed only on one of the seven grounds in section 3(e), by written notice within the original five business days stating the reason and the new date.",
                requiresNoticeWithinOriginalWindow: true,
                lateNoticeConsequence: "Without a timely extension notice, failing to respond is a denial, and the body can’t charge for copies or call the request unduly burdensome (5 ILCS 140/3(d))."
            ),
            ExtensionTier(
                id: "il-commercial",
                name: "Commercial-purpose request (21 working days)",
                window: .businessDays(21),
                anchor: .submission,
                citation: "5 ILCS 140/3.1",
                note: "Within 21 working days the body must provide the records, an estimate of the time required, a denial, or a chance to narrow the request.",
                requiresNoticeWithinOriginalWindow: false
            ),
            ExtensionTier(
                id: "il-recurrent",
                name: "Recurrent requester (21 business days)",
                window: .businessDays(21),
                anchor: .submission,
                citation: "5 ILCS 140/3.2",
                note: "The body must tell you within five business days that it’s treating you as a recurrent requester; it then has 21 business days after receipt.",
                requiresNoticeWithinOriginalWindow: true
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "il-pac",
                name: "Public Access Counselor",
                summary: "A request for review by the Attorney General’s Public Access Counselor (5 ILCS 140/9.5). Optional; it can issue a binding opinion. It can’t review the Attorney General’s own denials.",
                filingWindow: .calendarDays(60),
                practiceNote: "Due within 60 calendar days of the final denial. Email public.access@ilag.gov with your request and every response."
            ),
            AppealVenue(
                id: "il-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "A suit for injunctive or declaratory relief (5 ILCS 140/11); no need to go to the PAC first. A prevailing requester is awarded attorney fees; willful violations carry a $2,500–$5,000 civil penalty.",
                filingWindow: nil,
                practiceNote: "Section 11 sets no filing deadline. Suing ends any pending PAC review of the same denial."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "il-7-1-a", name: "Prohibited by other law", citation: "5 ILCS 140/7(1)(a)",
                                summary: "Information specifically prohibited from disclosure by federal or state law."),
            ExemptionDescriptor(id: "il-7-1-b", name: "Private information", citation: "5 ILCS 140/7(1)(b)",
                                summary: "Social Security, driver’s license and account numbers, home addresses and personal contacts."),
            ExemptionDescriptor(id: "il-7-1-c", name: "Personal privacy", citation: "5 ILCS 140/7(1)(c)",
                                summary: "Personal information whose disclosure would be a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "il-7-1-d", name: "Law enforcement and enforcement proceedings", citation: "5 ILCS 140/7(1)(d)",
                                summary: "Records whose disclosure would interfere with proceedings or cause another listed harm."),
            ExemptionDescriptor(id: "il-7-1-f", name: "Deliberative material", citation: "5 ILCS 140/7(1)(f)",
                                summary: "Drafts, notes and memoranda expressing opinions, unless publicly cited."),
            ExemptionDescriptor(id: "il-7-1-g", name: "Trade secrets", citation: "5 ILCS 140/7(1)(g)",
                                summary: "Trade secrets and confidential commercial or financial information."),
            ExemptionDescriptor(id: "il-7-1-h", name: "Bids and proposals", citation: "5 ILCS 140/7(1)(h)",
                                summary: "Proposals and bids until a final selection is made."),
            ExemptionDescriptor(id: "il-7-1-m", name: "Attorney and auditor communications", citation: "5 ILCS 140/7(1)(m)",
                                summary: "Privileged communications with the body’s attorney or auditor."),
            ExemptionDescriptor(id: "il-7-1-n", name: "Employee discipline", citation: "5 ILCS 140/7(1)(n)",
                                summary: "Adjudication of grievances and discipline; the final outcome is public when discipline is imposed."),
            ExemptionDescriptor(id: "il-7-1-v", name: "Security plans", citation: "5 ILCS 140/7(1)(v)",
                                summary: "Vulnerability assessments, security measures and response plans."),
        ]
    }

    var appealGuidance: String {
        """
        A denial must be in writing and cite the specific exemption. You may \
        ask the Attorney General’s Public Access Counselor to review it within \
        60 calendar days of the final denial, or sue in circuit court without \
        going to the PAC first. A prevailing requester recovers attorney fees.
        """
    }

    var practiceNotes: [String] {
        [
            "Day one is the first business day after the body receives the request; a request sent on a weekend is received the next business day.",
            "Silence after five business days is a denial, and a body that misses the deadline can’t charge for copies or call the request unduly burdensome.",
            "Commercial requests run on a 21-working-day track and must say they’re commercial (5 ILCS 140/3.1).",
            "Requests over five categories or 500 pages are “voluminous” and follow their own notice and narrowing steps (5 ILCS 140/3.6).",
            "Paste the request into the email body rather than attaching it.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "FOIA officer")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "FOIA") { issues.append(questions) }

        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Commercial requests must say so and run on a 21-working-day clock.",
                suggestion: "State that the request is for a commercial purpose (5 ILCS 140/3.1); misrepresenting it is a violation."
            ))
        }

        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Illinois FOIA requests should be in writing.",
                suggestion: "Oral requests can be refused; put it in writing by email, mail, fax or portal."
            ))
        }

        return issues
    }
}
