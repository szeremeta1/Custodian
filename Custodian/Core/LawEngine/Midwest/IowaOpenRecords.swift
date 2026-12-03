//
//  IowaOpenRecords.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Iowa open records law — Iowa Code ch. 22, with the Iowa Public
//  Information Board in ch. 23. Research, sources and verification dates:
//  Docs/Jurisdictions/IA.md.
//

import Foundation

nonisolated struct IowaOpenRecords: PublicRecordsLaw {
    static let lawID = "us-ia-open-records"

    var id: String { Self.lawID }
    var displayName: String { "Iowa Open Records Law" }
    var citation: String { "Iowa Code ch. 22" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-IA", name: "Iowa", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Chapter 22",
            requestNoun: "Open Records Request",
            custodianTitle: "Lawful Custodian",
            denialTerm: "Denial",
            appealVenues: ["Iowa Public Information Board", "District Court"]
        )
    }

    /// No fixed number of days. A good-faith delay to decide whether a
    /// record is confidential "shall not exceed twenty calendar days and
    /// ordinarily should not exceed ten business days" (22.8(4)).
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.iowa }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ia-ipib-complaint",
                name: "IPIB Complaint Form",
                summary: "The Iowa Public Information Board’s complaint form (Iowa Code 23.7).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ia-ipib",
                name: "Iowa Public Information Board",
                summary: "A complaint to the board (Iowa Code 23.7), an alternative to court: if both are filed, the court case is stayed.",
                filingWindow: .calendarDays(60),
                practiceNote: "Due within 60 days of the violation or of when you reasonably could have discovered it."
            ),
            AppealVenue(
                id: "ia-district-court",
                name: "District Court",
                isCourt: true,
                summary: "An action to enforce chapter 22 (Iowa Code 22.10). Attorney fees are mandatory for a successful plaintiff; damages of $100 to $2,500 against responsible officials.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline in 22.10."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ia-22.7-1", name: "Student records", citation: "Iowa Code 22.7(1)",
                                summary: "Personal information about students, prospective students and former students."),
            ExemptionDescriptor(id: "ia-22.7-2", name: "Medical and counseling records", citation: "Iowa Code 22.7(2)",
                                summary: "Hospital, medical and professional counselor records."),
            ExemptionDescriptor(id: "ia-22.7-3", name: "Trade secrets", citation: "Iowa Code 22.7(3)",
                                summary: "Trade secrets recognized and protected by law."),
            ExemptionDescriptor(id: "ia-22.7-4", name: "Attorney work product", citation: "Iowa Code 22.7(4)",
                                summary: "An attorney’s work product related to litigation."),
            ExemptionDescriptor(id: "ia-22.7-5", name: "Peace officers’ investigative reports", citation: "Iowa Code 22.7(5)",
                                summary: "Investigative reports, but the date, time, location and immediate facts of an incident must be released."),
            ExemptionDescriptor(id: "ia-22.7-6", name: "Competitive information", citation: "Iowa Code 22.7(6)",
                                summary: "Reports that would give competitors an advantage and serve no public purpose."),
            ExemptionDescriptor(id: "ia-22.7-11", name: "Personnel records", citation: "Iowa Code 22.7(11)",
                                summary: "Confidential personnel records, except listed items such as name, compensation and dates of employment."),
            ExemptionDescriptor(id: "ia-22.7-18", name: "Voluntary outside communications", citation: "Iowa Code 22.7(18)",
                                summary: "Communications from outsiders who would be discouraged from writing if they were public."),
            ExemptionDescriptor(id: "ia-22.7-50", name: "Security and infrastructure", citation: "Iowa Code 22.7(50)",
                                summary: "Physical infrastructure, cybersecurity and emergency preparedness information."),
        ]
    }

    var appealGuidance: String {
        """
        Complain to the Iowa Public Information Board within 60 days of the \
        violation, or sue in district court (Iowa Code 22.10), where a \
        successful plaintiff recovers attorney fees. Filing with the board \
        doesn’t bar a suit, but a court case on the same matter is stayed \
        while the board acts.
        """
    }

    var practiceNotes: [String] {
        [
            "There’s no fixed deadline. A delay to decide whether a record is confidential can’t exceed 20 calendar days and ordinarily shouldn’t exceed 10 business days (Iowa Code 22.8(4)). Set a follow-up date by hand.",
            "Ask for a fee estimate; custodians can charge for staff time beyond routine copying.",
            "Only the listed personnel items are public (Iowa Code 22.7(11)); since July 1, 2026 that includes severance and the last day worked.",
            "For police files, ask for the immediate facts and circumstances, which must be released (Iowa Code 22.7(5)).",
            "Since July 1, 2026 a court can restrict a vexatious requester (Iowa Code 22.8A).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "lawful custodian")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "Chapter 22") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()

        if MidwestLawChecks.containsAny(lowered, of: ["personnel file", "disciplinary", "personnel record"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Most personnel records are confidential in Iowa.",
                suggestion: "Ask for the items Iowa Code 22.7(11) makes public: name, compensation, dates of employment, positions held and final disciplinary actions."
            ))
        }

        return issues
    }
}
