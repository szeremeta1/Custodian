//
//  NebraskaPublicRecords.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Nebraska public records statutes — Neb. Rev. Stat. 84-712 to 84-712.09,
//  as amended by LB43 (2024). Research, sources and verification dates:
//  Docs/Jurisdictions/NE.md.
//

import Foundation

nonisolated struct NebraskaPublicRecords: PublicRecordsLaw {
    static let lawID = "us-ne-public-records"

    var id: String { Self.lawID }
    var displayName: String { "Nebraska Public Records Statutes" }
    var citation: String { "Neb. Rev. Stat. 84-712 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NE", name: "Nebraska", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Public Records Statutes",
            requestNoun: "Public Records Request",
            custodianTitle: "Custodian",
            denialTerm: "Written Denial",
            appealVenues: ["Attorney General", "District Court"]
        )
    }

    /// Neb. Rev. Stat. 84-712(4): "as soon as is practicable and without
    /// delay, but not more than four business days after actual receipt of
    /// the request". Applies to written requests; the receipt day doesn't
    /// count. The statute's business day also excludes any day the
    /// custodian's office is closed.
    var responsePeriod: ResponsePeriod { .businessDays(4) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.nebraska }

    var submissionMethods: [SubmissionMethod] {
        [.email, .mail, .portal, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ne-ag-petition",
                name: "Attorney General Public Records Petition",
                summary: "The Attorney General’s petition form for review of a denial (84-712.03(1)(b)), mailed to 1445 K Street, Room 2115, Lincoln.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ne-ag-petition",
                name: "Attorney General petition",
                summary: "The Attorney General must decide within 15 calendar days of the petition. If the body still withholds, you can demand in writing that the AG sue, and the AG must file within 15 calendar days.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Not required before going to court."
            ),
            AppealVenue(
                id: "ne-district-court",
                name: "District Court (mandamus)",
                isCourt: true,
                summary: "A writ of mandamus in the district court where the custodian can be served (84-712.03(1)(a)). The public body bears the burden; a substantially prevailing requester may recover attorney fees (84-712.07).",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ne-712.05-1", name: "Student information", citation: "Neb. Rev. Stat. 84-712.05(1)",
                                summary: "Personal information in student records, other than routine directory information."),
            ExemptionDescriptor(id: "ne-712.05-2", name: "Medical records", citation: "Neb. Rev. Stat. 84-712.05(2)",
                                summary: "Medical records, other than records of births and deaths."),
            ExemptionDescriptor(id: "ne-712.05-3", name: "Trade secrets and research", citation: "Neb. Rev. Stat. 84-712.05(3)",
                                summary: "Trade secrets and unpublished academic and scientific research."),
            ExemptionDescriptor(id: "ne-712.05-4", name: "Attorney work product", citation: "Neb. Rev. Stat. 84-712.05(4)",
                                summary: "An attorney’s work product for litigation, labor relations or claims."),
            ExemptionDescriptor(id: "ne-712.05-5", name: "Law enforcement investigations", citation: "Neb. Rev. Stat. 84-712.05(5)",
                                summary: "Records developed or received by law enforcement for investigations."),
            ExemptionDescriptor(id: "ne-712.05-7", name: "Appraisals and negotiations", citation: "Neb. Rev. Stat. 84-712.05(7)",
                                summary: "Appraisals and negotiation records until the transaction closes."),
            ExemptionDescriptor(id: "ne-712.05-8", name: "Personnel information", citation: "Neb. Rev. Stat. 84-712.05(8)",
                                summary: "Personal information in personnel records; salaries and routine directory information stay open."),
            ExemptionDescriptor(id: "ne-712.05-9", name: "Security", citation: "Neb. Rev. Stat. 84-712.05(9)",
                                summary: "Information pertaining to the security of public property and persons."),
            ExemptionDescriptor(id: "ne-712.05-18", name: "Job applicants", citation: "Neb. Rev. Stat. 84-712.05(18)",
                                summary: "Application materials of applicants other than finalists."),
            ExemptionDescriptor(id: "ne-712.05-26", name: "Cybersecurity", citation: "Neb. Rev. Stat. 84-712.05(26)",
                                summary: "The nature, location or function of cybersecurity measures."),
        ]
    }

    var appealGuidance: String {
        """
        A denial must describe the records withheld, cite the specific statute \
        and subsection, name the official responsible and explain your review \
        rights (84-712.04). You may petition the Attorney General, who must \
        decide within 15 calendar days, or seek a writ of mandamus in district \
        court. Neither is required before the other.
        """
    }

    var practiceNotes: [String] {
        [
            "The four-business-day clock runs only on a written request, from the day it’s actually received.",
            "If the custodian can’t meet it, a written explanation within the four days must give the earliest practicable date and let you narrow or prioritize the request.",
            "Nebraska residents, including news media wherever based, get the first eight cumulative hours of staff time free; others can be charged, including for attorney review (84-712(3), LB43).",
            "A deposit can be required when copies exceed $50.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "custodian")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The public records statutes") { issues.append(questions) }

        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Only a written request starts the four-business-day clock.",
                suggestion: "Put an in-person request in writing too (84-712(4))."
            ))
        }

        let lowered = draft.bodyText.lowercased()
        if !MidwestLawChecks.containsAny(lowered, of: ["resident", "news media", "journalist", "reporter"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "The request doesn’t say whether you’re a Nebraska resident or news media.",
                suggestion: "Residents and news media get eight hours of staff time free (84-712(3)); say so if it applies."
            ))
        }

        return issues
    }
}
