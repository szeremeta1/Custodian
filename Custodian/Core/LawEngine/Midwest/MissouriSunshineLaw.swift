//
//  MissouriSunshineLaw.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Missouri Sunshine Law — RSMo ch. 610. Research, sources and
//  verification dates: Docs/Jurisdictions/MO.md.
//

import Foundation

nonisolated struct MissouriSunshineLaw: PublicRecordsLaw {
    static let lawID = "us-mo-sunshine"

    var id: String { Self.lawID }
    var displayName: String { "Missouri Sunshine Law" }
    var citation: String { "RSMo 610.010 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MO", name: "Missouri", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Sunshine Law",
            requestNoun: "Sunshine Request",
            custodianTitle: "Custodian of Records",
            denialTerm: "Denial",
            appealVenues: ["Attorney General", "Circuit Court"]
        )
    }

    /// RSMo 610.023.3: acted upon "in no event later than the end of the
    /// third business day following the date the request is received by
    /// the custodian of records". The receipt day doesn't count.
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.missouri }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "mo-agency-request-form",
                name: "Agency Sunshine Request Form",
                summary: "Some bodies offer a form or portal; a request reaching the custodian of records in any form starts the clock.",
                isRequired: false
            ),
            FormDescriptor(
                id: "mo-ag-complaint-form",
                name: "Attorney General Sunshine Law Complaint",
                summary: "The Attorney General’s complaint form. The AG can sue to enforce the law but can’t act as your lawyer.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "mo-ag-complaint",
                name: "Attorney General complaint",
                summary: "A complaint to the Attorney General, who may pursue enforcement. Not a binding review, and it doesn’t pause the deadline to sue.",
                filingWindow: nil
            ),
            AppealVenue(
                id: "mo-circuit-court",
                name: "Circuit Court",
                isCourt: true,
                summary: "Judicial enforcement in the circuit court of the county where the body has its principal place of business (RSMo 610.027). The body bears the burden of showing compliance. Penalties up to $1,000 for knowing and $5,000 for purposeful violations, with attorney fees.",
                filingWindow: .calendarDays(365),
                practiceNote: "Sue within one year of when the violation is ascertainable, and never more than two years after it (610.027.5). Custodian counts one year from the denial."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "mo-610.021-1", name: "Litigation and legal advice", citation: "RSMo 610.021(1)",
                                summary: "Legal actions and privileged communications with attorneys; settlements open after final disposition."),
            ExemptionDescriptor(id: "mo-610.021-2", name: "Real estate transactions", citation: "RSMo 610.021(2)",
                                summary: "Leasing, purchase or sale of real estate where disclosure would hurt the body’s position."),
            ExemptionDescriptor(id: "mo-610.021-3", name: "Hiring, firing and discipline", citation: "RSMo 610.021(3)",
                                summary: "Personnel actions about particular employees; the final vote is public within 72 hours."),
            ExemptionDescriptor(id: "mo-610.021-12", name: "Sealed bids", citation: "RSMo 610.021(12)",
                                summary: "Sealed bids and related documents until the bids are opened."),
            ExemptionDescriptor(id: "mo-610.021-13", name: "Personnel records", citation: "RSMo 610.021(13)",
                                summary: "Individually identifiable personnel records; names, positions, salaries and length of service stay open."),
            ExemptionDescriptor(id: "mo-610.021-14", name: "Protected by other law", citation: "RSMo 610.021(14)",
                                summary: "Records protected from disclosure by another law."),
            ExemptionDescriptor(id: "mo-610.021-19", name: "Security measures", citation: "RSMo 610.021(19)",
                                summary: "Security measures, GPS data and investigative information; closure needs a written public-interest statement."),
            ExemptionDescriptor(id: "mo-610.021-21", name: "Security systems and access codes", citation: "RSMo 610.021(21)",
                                summary: "Records identifying security systems or access codes."),
            ExemptionDescriptor(id: "mo-610.021-23", name: "Credentials and card numbers", citation: "RSMo 610.021(23)",
                                summary: "Credit card numbers, PINs, digital certificates and keys."),
            ExemptionDescriptor(id: "mo-610.100", name: "Active investigative reports", citation: "RSMo 610.100",
                                summary: "Investigative reports are closed until the investigation becomes inactive; incident and arrest reports are open."),
        ]
    }

    var appealGuidance: String {
        """
        Missouri has no administrative appeal. Ask the custodian for a written \
        statement of the grounds for denial, due by the end of the third \
        business day after your request for it (RSMo 610.023.4). You can \
        complain to the Attorney General, but only a court can impose \
        penalties: sue in circuit court within one year of when the violation \
        became ascertainable and never later than two years after it.
        """
    }

    var practiceNotes: [String] {
        [
            "The clock starts when the custodian of records receives the request, so address it to the custodian by title.",
            "The custodian can take longer “for reasonable cause” but must explain the delay within three business days and give the earliest date the records will be available.",
            "Since 2025, answer a clarification request or pay a fee invoice within 90 days (150 if fees exceed $1,000) or the request is deemed withdrawn (RSMo 610.026).",
            "Ask for a fee estimate up front and a public-interest waiver.",
            "Incident and arrest reports are open records (RSMo 610.100.2); investigative reports close only while an investigation is active.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "custodian of records")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The Sunshine Law") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()

        if draft.custodianName.trimmingCharacters(in: .whitespaces).isEmpty && !lowered.contains("custodian") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "The request isn’t addressed to the custodian of records.",
                suggestion: "The three-business-day clock starts only when the custodian of records receives the request (RSMo 610.023.3)."
            ))
        }

        if !MidwestLawChecks.containsAny(lowered, of: ["estimate", "waive", "waiver"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "No fee estimate or waiver is requested.",
                suggestion: "Ask for an estimate before work begins and for a public-interest fee waiver (RSMo 610.026)."
            ))
        }

        return issues
    }
}
