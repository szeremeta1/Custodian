//
//  NewMexicoIPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  New Mexico Inspection of Public Records Act — NMSA 1978, §§ 14-2-1 to
//  14-2-12. Research and sources: Docs/Jurisdictions/NM.md.
//

import Foundation

nonisolated struct NewMexicoIPRA: PublicRecordsLaw {
    static let lawID = "us-nm-ipra"

    var id: String { Self.lawID }
    var displayName: String { "New Mexico IPRA" }
    var statuteName: String { "New Mexico Inspection of Public Records Act" }
    var citation: String { "NMSA 1978, §§ 14-2-1 to 14-2-12" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NM", name: "New Mexico", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "IPRA",
            requestNoun: "IPRA Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Written Explanation of Denial",
            appealVenues: ["District Court", "Department of Justice"]
        )
    }

    /// Fifteen days after the custodian's office receives a written
    /// request (§ 14-2-8(D)); the Department of Justice and the Governor's
    /// Office read them as calendar days. Silence is a deemed denial
    /// (§ 14-2-11). Whether a 15th day on a weekend rolls forward is
    /// unsettled; the engine's last-day rule rolls it (see NM.md § 2).
    var responsePeriod: ResponsePeriod { .calendarDays(15) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.newMexico }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "nm-sos-ipra-form",
                name: "Secretary of State IPRA Request Form",
                summary: "Optional fillable form; several agencies (Health, Public Safety, the courts) use their own online portals instead.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nm-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Mandamus or injunction; no exhaustion. A successful requester recovers damages, costs and fees, and up to $100 a day for an untimely written denial (§§ 14-2-11, 14-2-12).",
                filingWindow: nil,
                practiceNote: "IPRA sets no filing deadline; a general limitations period may apply."
            ),
            AppealVenue(
                id: "nm-doj-complaint",
                name: "Department of Justice",
                summary: "Complaint to the Government Counsel and Accountability division, which can mediate or sue (§ 14-2-12(A)(1)).",
                filingWindow: nil
            ),
        ]
    }

    var appealGuidance: String {
        "A denial, or no answer within 15 days, can go straight to district court; IPRA has no administrative appeal. The Department of Justice also takes complaints and can enforce the act. A requester who wins recovers fees, and up to $100 a day when the agency failed to give a timely written denial."
    }

    var practiceNotes: [String] {
        [
            "If the records aren't produced at once, the custodian must acknowledge a written request within 3 business days (§ 14-2-8(D)).",
            "Include your name, address and phone number, and identify the records with reasonable particularity; you don't have to give a reason (§ 14-2-8(C)).",
            "Oral requests are allowed but don't start the clock; put it in writing (§ 14-2-8(A)).",
            "For an excessively burdensome request the custodian may take a reasonable time, but must say so in writing within 15 days (§ 14-2-10).",
            "For police audio or video, give the CAD or report number, or the date with the officer, time or location (§ 14-2-1.2(B)).",
            "Ask for electronic copies explicitly if you want them (§ 14-2-9(B)).",
        ]
    }

    /// The burdensome-request extension (§ 14-2-10) is "a reasonable
    /// period" with no number of days, so it has no tier here.
    var extensionTiers: [ExtensionTier] { [] }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "nm-ipra-confined-medical", name: "Medical records of confined persons", citation: "NMSA § 14-2-1(A)"),
            ExemptionDescriptor(id: "nm-ipra-letters-of-reference", name: "Letters of reference", citation: "NMSA § 14-2-1(B)"),
            ExemptionDescriptor(id: "nm-ipra-opinion-personnel", name: "Opinion matter in personnel or student files", citation: "NMSA § 14-2-1(C)"),
            ExemptionDescriptor(id: "nm-ipra-law-enforcement", name: "Law enforcement records", citation: "NMSA §§ 14-2-1(D), 14-2-1.2", summary: "Only the listed categories; the rest of the record is public."),
            ExemptionDescriptor(id: "nm-ipra-confidential-materials", name: "Confidential Materials Act", citation: "NMSA § 14-2-1(E)"),
            ExemptionDescriptor(id: "nm-ipra-trade-secrets", name: "Trade secrets", citation: "NMSA § 14-2-1(F)"),
            ExemptionDescriptor(id: "nm-ipra-attorney-client", name: "Attorney-client privilege", citation: "NMSA § 14-2-1(G)"),
            ExemptionDescriptor(id: "nm-ipra-tactical-response", name: "Tactical and security response plans", citation: "NMSA § 14-2-1(I)"),
            ExemptionDescriptor(id: "nm-ipra-it-vulnerabilities", name: "IT system vulnerabilities", citation: "NMSA § 14-2-1(J)"),
            ExemptionDescriptor(id: "nm-ipra-competitive-grant", name: "Competitive grant, lease and scholarship submissions", citation: "NMSA § 14-2-1(K)"),
            ExemptionDescriptor(id: "nm-ipra-otherwise-provided-by-law", name: "As otherwise provided by law", citation: "NMSA § 14-2-1(N)"),
            ExemptionDescriptor(id: "nm-ipra-personal-identifiers", name: "Protected personal identifiers", citation: "NMSA §§ 14-2-1.1, 14-2-6(F)"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "IPRA requires the records to be identified with reasonable particularity (§ 14-2-8(C))."
        )
        if draft.requesterName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No requester name.",
                suggestion: "A written IPRA request must give your name, address and telephone number (§ 14-2-8(C))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
