//
//  SouthDakotaOpenRecords.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  South Dakota open records law — SDCL ch. 1-27, with the request and
//  review procedure in 1-27-35 to 1-27-43. Research, sources and
//  verification dates: Docs/Jurisdictions/SD.md.
//

import Foundation

nonisolated struct SouthDakotaOpenRecords: PublicRecordsLaw {
    static let lawID = "us-sd-open-records"

    var id: String { Self.lawID }
    var displayName: String { "South Dakota Open Records Law" }
    var citation: String { "SDCL 1-27-1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-SD", name: "South Dakota", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Open Records Law",
            requestNoun: "Written Records Request",
            custodianTitle: "Public Record Officer",
            denialTerm: "Denial",
            appealVenues: ["Office of Hearing Examiners", "Circuit Court"]
        )
    }

    /// SDCL 1-27-37: after an informal request is denied, a written request
    /// to the public record officer must be answered "in no event later than
    /// ten business days from receipt of the request", or it is deemed
    /// denied. The informal request itself has no deadline.
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.southDakota }

    var submissionMethods: [SubmissionMethod] {
        [.mail, .email, .inPerson, .portal, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "sd-notice-of-review",
                name: "Notice of Review (SDCL 1-27-43)",
                summary: "The statutory form to request review by the Office of Hearing Examiners, sent by registered or certified mail with copies of your written request and any response.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "sd-ohe-review",
                name: "Office of Hearing Examiners",
                summary: "A notice of review sent by registered or certified mail (SDCL 1-27-38). The agency may respond within 10 business days; the office issues written findings and conclusions. Also covers objections to fee or time estimates.",
                filingWindow: .calendarDays(90),
                practiceNote: "Due within 90 days of the denial, including a deemed denial."
            ),
            AppealVenue(
                id: "sd-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "A civil action by summons instead of hearing-examiner review (SDCL 1-27-38), or an appeal of the hearing examiner’s decision under chapter 1-26 (SDCL 1-27-41).",
                filingWindow: .calendarDays(90),
                practiceNote: "A civil action is due within 90 days of the denial. An appeal of a hearing-examiner decision is due within 30 days after notice of that decision (SDCL 1-26-31)."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "sd-1.5-1", name: "Student records", citation: "SDCL 1-27-1.5(1)",
                                summary: "Personal information about students, prospective students and former students."),
            ExemptionDescriptor(id: "sd-1.5-2", name: "Medical records", citation: "SDCL 1-27-1.5(2)",
                                summary: "Medical records, including drug and alcohol testing and treatment."),
            ExemptionDescriptor(id: "sd-1.5-3", name: "Trade secrets and research", citation: "SDCL 1-27-1.5(3)",
                                summary: "Trade secrets and the specific details of bona fide research."),
            ExemptionDescriptor(id: "sd-1.5-4", name: "Attorney work product", citation: "SDCL 1-27-1.5(4)",
                                summary: "Records that consist of attorney work product."),
            ExemptionDescriptor(id: "sd-1.5-5", name: "Law enforcement records", citation: "SDCL 1-27-1.5(5)",
                                summary: "Records developed or received by law enforcement agencies."),
            ExemptionDescriptor(id: "sd-1.5-7", name: "Personnel information", citation: "SDCL 1-27-1.5(7)",
                                summary: "Personnel information other than salaries and routine directory information."),
            ExemptionDescriptor(id: "sd-1.5-8", name: "Security", citation: "SDCL 1-27-1.5(8)",
                                summary: "Security standards, procedures, plans and access lists."),
            ExemptionDescriptor(id: "sd-1.5-12", name: "Correspondence and working papers", citation: "SDCL 1-27-1.5(12)",
                                summary: "Correspondence, memoranda, calendars, logs of appointments and working papers."),
            ExemptionDescriptor(id: "sd-1.5-22", name: "Personal information", citation: "SDCL 1-27-1.5(22)",
                                summary: "Records whose disclosure would be an unreasonable release of personal information."),
            ExemptionDescriptor(id: "sd-1.5-27", name: "Closed by other law", citation: "SDCL 1-27-1.5(27)",
                                summary: "Records closed or confidential by state or federal statute or rule."),
        ]
    }

    var appealGuidance: String {
        """
        Within 90 days of a denial, including a deemed denial, send a notice \
        of review to the Office of Hearing Examiners by registered or certified \
        mail with copies of your written request and any response, or file a \
        civil action in circuit court (SDCL 1-27-38). A hearing examiner’s \
        decision can be appealed to circuit court within 30 days.
        """
    }

    var practiceNotes: [String] {
        [
            "Ask informally first. Only after an informal denial does a written request to the public record officer start the 10-business-day clock (SDCL 1-27-37).",
            "Within the 10 days the officer may instead acknowledge the request and estimate how long it will take. Missing that estimate without revising it is a deemed denial.",
            "If the officer asks you to clarify, answer in writing within 10 business days or the request is withdrawn.",
            "Each body’s public record officer is set by SDCL 1-27-42: for state agencies, the department secretary or the elected official in charge.",
            "Some offices, including the Attorney General’s, only accept formal requests on paper by mail.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "public record officer")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The open records law") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()

        if !MidwestLawChecks.containsAny(lowered, of: ["informal", "previously requested", "was denied", "earlier request"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "The request doesn’t mention an earlier informal request.",
                suggestion: "The 10-business-day deadline applies to a written request made after an informal request is denied (SDCL 1-27-37). Say when you asked and what you were told."
            ))
        }

        if draft.agencyName.lowercased().contains("attorney general") && draft.submissionMethod != .mail {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "The Attorney General’s office accepts formal requests only by mail.",
                suggestion: "Send a paper copy to 1302 S.D. Hwy 1889, Suite 1, Pierre, SD 57501-8501."
            ))
        }

        return issues
    }
}
