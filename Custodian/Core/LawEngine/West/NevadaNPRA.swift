//
//  NevadaNPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Nevada Public Records Act — NRS Chapter 239. Research and sources:
//  Docs/Jurisdictions/NV.md.
//

import Foundation

nonisolated struct NevadaNPRA: PublicRecordsLaw {
    static let lawID = "us-nv-npra"

    var id: String { Self.lawID }
    var displayName: String { "Nevada Public Records Act" }
    var citation: String { "NRS Chapter 239" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NV", name: "Nevada", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "NPRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Records Official",
            denialTerm: "Denial",
            appealVenues: ["District Court"]
        )
    }

    /// Five business days after the records custodian receives the
    /// request (NRS 239.0107(1)). Silence is not a deemed denial, but an
    /// unreasonable delay can go straight to court (NRS 239.011).
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.nevada }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson, .fax] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "nv-exec-form",
                name: "Nevada Public Records Request Form",
                summary: "The Department of Administration's form under NAC 239.863. Not required by statute, though some agencies ask for it.",
                isRequired: false
            ),
            FormDescriptor(
                id: "nv-ag-form",
                name: "Attorney General Public Records Request Form",
                summary: "Optional form for the Office of the Attorney General.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nv-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Application in the county where the record is held, for a denial, unreasonable delay or improper fee (NRS 239.011). Given priority; fees to a prevailing requester; no exhaustion.",
                filingWindow: nil,
                practiceNote: "No statutory filing window was found. Willful violations carry civil penalties under NRS 239.340."
            ),
        ]
    }

    var appealGuidance: String {
        "Nevada has no administrative appeal. A denial, an unreasonable delay or an excessive fee goes straight to the district court in the county where the record is kept, which must hear it with priority. A prevailing requester recovers fees and costs."
    }

    var practiceNotes: [String] {
        [
            "Within 5 business days the agency must provide the records, say it doesn't have them, deny with a legal citation, or give a date when they'll be available (NRS 239.0107).",
            "The clock starts when the person with custody receives the request; send it to the designated records official.",
            "Oral requests are valid, but a written one proves the date.",
            "Say whether you want to inspect, get copies or certified copies, on paper or electronically, and how to deliver them (NAC 239.863).",
            "Ask for a fee estimate if costs might exceed $25 (NAC 239.864).",
            "A denial must cite the specific statute or other legal authority for each withheld record (NRS 239.0107(1)(d)).",
        ]
    }

    var extensionTiers: [ExtensionTier] { [] }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "nv-npra-statutory", name: "Confidential by law", citation: "NRS 239.010(1)", summary: "Must cite the specific confidentiality statute."),
            ExemptionDescriptor(id: "nv-npra-general-balancing", name: "Balancing test", citation: "Reno Newspapers v. Gibbons, 127 Nev. 873 (2011)", summary: "Government must show its interest outweighs access."),
            ExemptionDescriptor(id: "nv-npra-privacy-balancing", name: "Personal privacy", citation: "CCSD v. LVRJ, 134 Nev. 700 (2018)", summary: "Nontrivial privacy interest against the public interest."),
            ExemptionDescriptor(id: "nv-npra-attorney-client", name: "Attorney-client privilege", citation: "NRS 49.095"),
            ExemptionDescriptor(id: "nv-npra-deliberative", name: "Deliberative process privilege", citation: "Common law"),
            ExemptionDescriptor(id: "nv-npra-informant", name: "Confidential informant", citation: "NRS 49.335"),
            ExemptionDescriptor(id: "nv-npra-bodycam", name: "Unredacted body-camera footage", citation: "NRS 289.025"),
            ExemptionDescriptor(id: "nv-npra-library-patron", name: "Library patron records", citation: "NRS 239.013"),
            ExemptionDescriptor(id: "nv-npra-online-pii", name: "Personal information collected online", citation: "NRS 239.014"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the record well enough for the agency to locate it (NAC 239.863(1)(c))."
        )
        let lowered = draft.bodyText.lowercased()
        if !lowered.contains("copy") && !lowered.contains("copies")
            && !lowered.contains("inspect") && !lowered.contains("electronic") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "The request doesn't say how you want the records.",
                suggestion: "Say whether you want to inspect them or receive copies, on paper or electronically (NAC 239.863(1)(d)–(e))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
