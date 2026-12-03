//
//  WisconsinPublicRecordsLaw.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Wisconsin Public Records Law — Wis. Stat. 19.31 to 19.39. Research,
//  sources and verification dates: Docs/Jurisdictions/WI.md.
//

import Foundation

nonisolated struct WisconsinPublicRecordsLaw: PublicRecordsLaw {
    static let lawID = "us-wi-prl"

    var id: String { Self.lawID }
    var displayName: String { "Wisconsin Public Records Law" }
    var citation: String { "Wis. Stat. 19.31–19.39" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-WI", name: "Wisconsin", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Public Records Law",
            requestNoun: "Public Records Request",
            custodianTitle: "Legal Custodian",
            denialTerm: "Denial",
            appealVenues: ["Mandamus", "District Attorney or Attorney General"]
        )
    }

    /// Wis. Stat. 19.35(4)(a): "as soon as practicable and without delay".
    /// The Department of Justice treats 10 business days as reasonable for
    /// a simple request, but that's guidance, not a statutory deadline.
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.wisconsin }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "wi-mandamus",
                name: "Mandamus",
                isCourt: true,
                summary: "A mandamus action in circuit court (Wis. Stat. 19.37(1)(a)). A requester who prevails in whole or substantial part recovers attorney fees and at least $100 in damages; punitive damages for arbitrary and capricious denials.",
                filingWindow: nil,
                practiceNote: "No general filing deadline, but the request must be in writing before suing. Incarcerated or committed requesters must file within 90 days of the denial."
            ),
            AppealVenue(
                id: "wi-da-ag",
                name: "District Attorney or Attorney General",
                summary: "A written request asking the district attorney of the county where the record is, or the Attorney General, to bring the mandamus action (Wis. Stat. 19.37(1)(b)).",
                filingWindow: nil
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "wi-balancing", name: "Balancing test", citation: "Wis. Stat. 19.35(1)(a)",
                                summary: "The public interest in nondisclosure outweighs the strong presumption of access; the custodian must give specific reasons."),
            ExemptionDescriptor(id: "wi-19.36-1", name: "Exempt by other law", citation: "Wis. Stat. 19.36(1)",
                                summary: "Records exempt under other state or federal law."),
            ExemptionDescriptor(id: "wi-19.36-2", name: "Federally confidential law enforcement records", citation: "Wis. Stat. 19.36(2)",
                                summary: "Investigative information that federal law or aid conditions require to be confidential."),
            ExemptionDescriptor(id: "wi-19.36-5", name: "Trade secrets", citation: "Wis. Stat. 19.36(5)",
                                summary: "Trade secrets."),
            ExemptionDescriptor(id: "wi-19.36-7", name: "Job applicants", citation: "Wis. Stat. 19.36(7)",
                                summary: "Identities of applicants for public positions, other than finalists."),
            ExemptionDescriptor(id: "wi-19.36-8", name: "Informants", citation: "Wis. Stat. 19.36(8)",
                                summary: "Law enforcement informants."),
            ExemptionDescriptor(id: "wi-19.36-10a", name: "Employee home contact information", citation: "Wis. Stat. 19.36(10)(a)",
                                summary: "Employees’ home addresses, personal email, phone numbers and Social Security numbers."),
            ExemptionDescriptor(id: "wi-19.36-10b", name: "Pending misconduct investigations", citation: "Wis. Stat. 19.36(10)(b)",
                                summary: "Information about current investigations of employee misconduct before disposition."),
            ExemptionDescriptor(id: "wi-19.36-13", name: "Account numbers", citation: "Wis. Stat. 19.36(13)",
                                summary: "Financial institution account numbers."),
        ]
    }

    var appealGuidance: String {
        """
        A written denial must state its reasons and that it is subject to \
        review by mandamus or on application to the Attorney General or a \
        district attorney (Wis. Stat. 19.35(4)(b)). Make sure your request was \
        in writing, then file a mandamus action or ask the district attorney \
        or Attorney General in writing to bring one.
        """
    }

    var practiceNotes: [String] {
        [
            "There’s no fixed deadline: the authority must respond “as soon as practicable and without delay”. DOJ guidance treats 10 business days as reasonable for a simple request. Set a follow-up date by hand.",
            "A request may be oral, but it must be in writing before you can sue (Wis. Stat. 19.35(1)(h)).",
            "If an oral request is denied orally, demand a written statement of reasons within 5 business days.",
            "Location fees apply only if locating the records costs $50 or more, and prepayment only above $5 (Wis. Stat. 19.35(3)). Ask for a public-interest waiver.",
            "State offices close on Christmas Eve and New Year’s Eve but stay open on Presidents Day, Juneteenth and Veterans Day.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "legal custodian")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The Public Records Law") { issues.append(questions) }

        if !MidwestLawChecks.containsYear(draft.bodyText) && !draft.bodyText.isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "A request without a reasonable limit on subject or time isn’t sufficient.",
                suggestion: "Wis. Stat. 19.35(1)(h) lets the authority refuse a request with no reasonable limitation as to subject matter or length of time. Add a date range."
            ))
        }

        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Put the request in writing too.",
                suggestion: "An oral request is valid, but you can’t sue over it until it’s in writing (Wis. Stat. 19.35(1)(h))."
            ))
        }

        return issues
    }
}
