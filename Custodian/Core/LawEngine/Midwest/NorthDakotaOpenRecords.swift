//
//  NorthDakotaOpenRecords.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  North Dakota open records law — N.D. Const. art. XI, § 6 and N.D.C.C.
//  44-04-17.1 et seq. Research, sources and verification dates:
//  Docs/Jurisdictions/ND.md.
//

import Foundation

nonisolated struct NorthDakotaOpenRecords: PublicRecordsLaw {
    static let lawID = "us-nd-open-records"

    var id: String { Self.lawID }
    var displayName: String { "North Dakota Open Records Law" }
    var citation: String { "N.D.C.C. 44-04-18" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-ND", name: "North Dakota", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Open Records Law",
            requestNoun: "Open Records Request",
            custodianTitle: "Records Contact",
            denialTerm: "Denial",
            appealVenues: ["Attorney General", "District Court"]
        )
    }

    /// No number of days: a violation occurs when access is "denied or
    /// unreasonably delayed" (44-04-18(8)); the Attorney General's guide
    /// asks for a response within a reasonable time.
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.northDakota }

    var submissionMethods: [SubmissionMethod] {
        [.email, .mail, .inPerson, .portal, .fax]
    }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nd-ag-opinion",
                name: "Attorney General opinion",
                summary: "Any interested person can ask for an opinion (44-04-21.1); anonymous requests aren’t accepted. If a violation is found, the entity has seven days to comply. Opinions generally take 120 to 180 days.",
                filingWindow: .calendarDays(30),
                practiceNote: "Due within 30 days of the alleged violation."
            ),
            AppealVenue(
                id: "nd-civil-action",
                name: "District Court",
                isCourt: true,
                summary: "A civil action in the county of the entity’s principal office, otherwise Burleigh County (44-04-21.2). Attorney fees, and $1,000 or actual damages for knowing violations.",
                filingWindow: .calendarDays(60),
                practiceNote: "Due within 60 days of when you knew of the violation, or 30 days after an AG opinion, whichever is later. Give three working days’ notice before suing for fees or damages."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "nd-18.1", name: "Employee personal information", citation: "N.D.C.C. 44-04-18.1",
                                summary: "Personal information in personnel records is exempt; medical and EAP records are confidential."),
            ExemptionDescriptor(id: "nd-18.4", name: "Trade secrets", citation: "N.D.C.C. 44-04-18.4",
                                summary: "Privileged trade secret, proprietary, commercial and financial information."),
            ExemptionDescriptor(id: "nd-18.7", name: "Active criminal investigations", citation: "N.D.C.C. 44-04-18.7",
                                summary: "Active criminal intelligence and investigative information."),
            ExemptionDescriptor(id: "nd-18.9", name: "Account numbers", citation: "N.D.C.C. 44-04-18.9",
                                summary: "Financial account numbers."),
            ExemptionDescriptor(id: "nd-19.1", name: "Attorney work product", citation: "N.D.C.C. 44-04-19.1",
                                summary: "Attorney work product and negotiation preparation."),
            ExemptionDescriptor(id: "nd-24", name: "Security plans", citation: "N.D.C.C. 44-04-24",
                                summary: "Security system plans and disaster and cybersecurity information."),
            ExemptionDescriptor(id: "nd-27", name: "IT security", citation: "N.D.C.C. 44-04-27",
                                summary: "Security codes, passwords and plans protecting electronic information."),
            ExemptionDescriptor(id: "nd-28", name: "Social Security numbers", citation: "N.D.C.C. 44-04-28",
                                summary: "Social Security numbers held by a public entity are confidential."),
        ]
    }

    var appealGuidance: String {
        """
        A denial must describe its legal authority and be in writing if you \
        ask (44-04-18(7)). Within 30 days of a denial or unreasonable delay, \
        ask the Attorney General for an opinion, or sue in district court \
        within 60 days of learning of the violation (30 days after an AG \
        opinion, if later).
        """
    }

    var practiceNotes: [String] {
        [
            "There’s no fixed response deadline; an unreasonable delay is itself a violation. Set a follow-up date by hand.",
            "The 30-day window for an Attorney General opinion is short. Calendar it from the denial or from when the delay became unreasonable.",
            "The entity can’t ask why you want records or require your identity beyond what it needs to deliver them.",
            "Electronic copies of records kept electronically are free under 44-04-18(3); ask to be told before fees exceed a set amount.",
            "Offices close for Good Friday and at noon on Christmas Eve.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "records contact")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The open records law") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()
        if MidwestLawChecks.containsAny(lowered, of: ["the reason for this request", "i need this because", "purpose of this request"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "You don’t have to say why you want the records.",
                suggestion: "North Dakota entities can’t require a reason for a request."
            ))
        }
        return issues
    }
}
