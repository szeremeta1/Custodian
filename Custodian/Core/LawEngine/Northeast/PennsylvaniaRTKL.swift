//
//  PennsylvaniaRTKL.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Pennsylvania Right-to-Know Law provider — Act 3 of 2008, 65 P.S.
//  §§ 67.101–67.3104. Research brief with sources:
//  Docs/Jurisdictions/PA.md.
//

import Foundation

nonisolated struct PennsylvaniaRTKL: PublicRecordsLaw {
    static let lawID = "us-pa-rtkl"

    var id: String { Self.lawID }
    var displayName: String { "Pennsylvania RTKL" }
    var statuteName: String { "Pennsylvania Right-to-Know Law" }
    var citation: String { "65 P.S. § 67.101 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-PA", name: "Pennsylvania", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "RTKL",
            requestNoun: "Right-to-Know Request",
            custodianTitle: "Agency Open Records Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Office of Open Records",
                "Commonwealth Court or Court of Common Pleas",
            ]
        )
    }

    /// "The time for response shall not exceed five business days from the
    /// date the written request is received by the open-records officer"
    /// — § 67.901. Silence is a deemed denial.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.pennsylvania }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .fax, .inPerson, .portal] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "pa-oor-standard-request",
                name: "Standard Right-to-Know Request Form",
                summary: "The Office of Open Records' form, accepted by every agency. Includes the U.S. residency affirmation; leaving it unchecked can lead to denial and dismissal of an appeal.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "pa-oor",
                name: "Office of Open Records",
                summary: "Appeal of a denial or deemed denial by a Commonwealth or local agency (§ 67.1101). Decided within 30 days unless you agree otherwise; silence is a deemed denial.",
                filingWindow: .businessDays(15),
                practiceNote: "15 business days from the mailing date of the response or from the deemed denial. State why the records are public and answer every ground the agency gave. Criminal investigative records of a local agency go to the county District Attorney's appeals officer instead; the Attorney General, Treasurer, Auditor General, courts and legislature have their own appeals officers."
            ),
            AppealVenue(
                id: "pa-court",
                name: "Commonwealth Court or Court of Common Pleas",
                isCourt: true,
                summary: "Petition for review of the appeals officer's final determination: Commonwealth Court for Commonwealth, legislative and judicial agencies (§ 67.1301); the county Court of Common Pleas for local agencies (§ 67.1302).",
                filingWindow: nil,
                practiceNote: "Within 30 days of the mailing date of the final determination — counted from that determination, not from the agency's denial. Serve notice on the Office of Open Records."
            ),
        ]
    }

    /// § 67.902(b)(2): the expected response date may be up to 30 days
    /// "following the five business days allowed for in section 901";
    /// later only with the requester's written agreement.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "pa-thirty-day",
                name: "30-day extension (redaction, remote records, staffing, legal review, …)",
                window: .calendarDays(30),
                anchor: .originalDeadline,
                citation: "65 P.S. § 67.902",
                note: "Written notice within the five business days, with the reason and a reasonable expected date no more than 30 days past the fifth business day. A later date needs your written agreement. If the agency misses the date in its notice, the request is deemed denied the next day.",
                lateNoticeConsequence: "Without a timely notice the request was deemed denied after five business days (65 P.S. § 67.901)."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "pa-b1", name: "(b)(1) Loss of funds or personal security", citation: "65 P.S. § 67.708(b)(1)"),
            ExemptionDescriptor(id: "pa-b2", name: "(b)(2) Public safety and law enforcement", citation: "65 P.S. § 67.708(b)(2)"),
            ExemptionDescriptor(id: "pa-b3", name: "(b)(3) Infrastructure security", citation: "65 P.S. § 67.708(b)(3)"),
            ExemptionDescriptor(id: "pa-b5", name: "(b)(5) Medical information", citation: "65 P.S. § 67.708(b)(5)"),
            ExemptionDescriptor(id: "pa-b6", name: "(b)(6) Personal identification information", citation: "65 P.S. § 67.708(b)(6)",
                                summary: "SSNs, driver's license numbers, financial details, home phone and personal email; officials' names and salaries stay public."),
            ExemptionDescriptor(id: "pa-b7", name: "(b)(7) Employee records", citation: "65 P.S. § 67.708(b)(7)",
                                summary: "Performance reviews, discipline, grievances and similar records."),
            ExemptionDescriptor(id: "pa-b8", name: "(b)(8) Labor relations strategy", citation: "65 P.S. § 67.708(b)(8)"),
            ExemptionDescriptor(id: "pa-b9", name: "(b)(9) Drafts", citation: "65 P.S. § 67.708(b)(9)"),
            ExemptionDescriptor(id: "pa-b10", name: "(b)(10) Internal predecisional deliberations", citation: "65 P.S. § 67.708(b)(10)"),
            ExemptionDescriptor(id: "pa-b11", name: "(b)(11) Trade secrets", citation: "65 P.S. § 67.708(b)(11)"),
            ExemptionDescriptor(id: "pa-b12", name: "(b)(12) Personal notes and working papers", citation: "65 P.S. § 67.708(b)(12)"),
            ExemptionDescriptor(id: "pa-b16", name: "(b)(16) Criminal investigation records", citation: "65 P.S. § 67.708(b)(16)"),
            ExemptionDescriptor(id: "pa-b17", name: "(b)(17) Noncriminal investigation records", citation: "65 P.S. § 67.708(b)(17)"),
            ExemptionDescriptor(id: "pa-b18", name: "(b)(18) 911 recordings", citation: "65 P.S. § 67.708(b)(18)",
                                summary: "Emergency dispatch audio and transcripts; time-response logs stay public."),
            ExemptionDescriptor(id: "pa-b26", name: "(b)(26) Procurement proposals", citation: "65 P.S. § 67.708(b)(26)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "pa-statute", title: "Right-to-Know Law (Act 3 of 2008)",
                        link: "https://www.legis.state.pa.us/WU01/LI/LI/US/HTM/2008/0/0003..HTM", kind: .statute),
            LawResource(id: "pa-oor-form", title: "Standard Right-to-Know Request Form",
                        link: "https://openrecords.pa.gov/Documents/RTKL/RTKRequestForm.pdf", kind: .form),
            LawResource(id: "pa-aoro-search", title: "Find an Agency Open Records Officer",
                        link: "https://www.openrecords.pa.gov/RTKL/AOROSearch.cfm", kind: .guidance),
            LawResource(id: "pa-citizens-guide", title: "Office of Open Records: Citizens' Guide",
                        link: "https://www.openrecords.pa.gov/RTKL/CitizensGuide.cfm", kind: .guidance),
            LawResource(id: "pa-oor-appeal", title: "File an appeal with the Office of Open Records",
                        link: "https://www.openrecords.pa.gov/Appeals/AppealForm.cfm", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Appeal a denial, or a deemed denial after five business days, to the \
        Office of Open Records within 15 business days. Its final \
        determination can be taken to Commonwealth Court (state agencies) or \
        the Court of Common Pleas (local agencies) within 30 days.
        """
    }

    var practiceNotes: [String] {
        [
            "Address the written request to the Agency Open Records Officer; only written requests carry appeal rights (§§ 67.702, 67.703).",
            "Only legal residents of the United States may use the RTKL's remedies; the OOR form asks you to affirm residency (§ 67.102).",
            "Ask for records, not answers to questions. Electronic delivery and redaction are free; prepayment can be required only above $100 (§ 67.1307).",
            "Criminal investigative records held by a local agency (such as a police department) are appealed to the county District Attorney, not the Office of Open Records.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = NortheastLawChecks.commonIssues(
            draft, officialTitle: "Agency Open Records Officer", describeStandard: "identify or describe with sufficient specificity"
        )
        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request would go out without your name and address.",
                suggestion: "An anonymous request can be fulfilled, but only a written request with the name and address for the response can be appealed (65 P.S. § 67.703). Add your name in Settings → Requester."
            ))
        }
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Verbal requests carry no appeal rights.",
                suggestion: "Submit the request in writing so a denial can be appealed (65 P.S. § 67.702)."
            ))
        }
        return issues
    }
}
