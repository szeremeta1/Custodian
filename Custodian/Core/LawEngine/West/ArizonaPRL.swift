//
//  ArizonaPRL.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Arizona Public Records Law — A.R.S. §§ 39-121 to 39-129 and 39-171.
//  Research and sources: Docs/Jurisdictions/AZ.md.
//

import Foundation

nonisolated struct ArizonaPRL: PublicRecordsLaw {
    static let lawID = "us-az-prl"

    var id: String { Self.lawID }
    var displayName: String { "Arizona Public Records Law" }
    var citation: String { "A.R.S. §§ 39-121 to 39-129, 39-171" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-AZ", name: "Arizona", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Arizona PRL",
            requestNoun: "Public Records Request",
            custodianTitle: "Custodian of Records",
            denialTerm: "Denial of Access",
            appealVenues: ["Superior Court (special action)", "Ombudsman-Citizens' Aide"]
        )
    }

    /// Records must be furnished "promptly" (A.R.S. § 39-121.01(D)(1));
    /// failing to do so is a deemed denial (§ 39-121.01(E)). No number of
    /// days is set.
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.arizona }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "az-ag-form",
                name: "Attorney General Public Records Request Form",
                summary: "Optional; the Attorney General's office also takes requests through its GovQA portal.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "az-special-action",
                name: "Superior Court (special action)",
                isCourt: true,
                summary: "Challenge a denial or deemed denial without exhausting any agency appeal; fees if you substantially prevail (A.R.S. § 39-121.02).",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline, but delay risks a laches defense; file promptly."
            ),
            AppealVenue(
                id: "az-ombudsman",
                name: "Ombudsman-Citizens' Aide",
                summary: "Free, non-binding investigation of a public-access complaint (A.R.S. §§ 41-1376.01, 41-1377).",
                filingWindow: nil,
                practiceNote: "The ombudsman may decline a complaint brought after an unreasonable delay."
            ),
        ]
    }

    var appealGuidance: String {
        "Arizona has no administrative appeal. A denial, or a failure to respond promptly, can be taken straight to superior court by special action, or to the Ombudsman-Citizens' Aide for a non-binding review. No statute sets a filing deadline, so act promptly."
    }

    var practiceNotes: [String] {
        [
            "There is no fixed deadline: records must be produced promptly, and an unreasonable delay is a deemed denial (A.R.S. § 39-121.01(E)).",
            "Agencies must acknowledge a request within 5 business days unless their portal sends an automatic receipt (A.R.S. § 39-171(B)).",
            "Since September 26, 2025, every request must say whether it is for a commercial purpose (A.R.S. § 39-121.01(D)(1)).",
            "Ask a state agency for an index of records it withholds (A.R.S. § 39-121.01(D)(2)).",
            "The Ombudsman-Citizens' Aide advises that agencies may not charge for search or redaction time (Hanania v. City of Tucson, 128 Ariz. 135 (App. 1980)).",
            "Common-law exemptions (privacy, confidentiality, best interests of the state) are weighed case by case under Carlson v. Pima County.",
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "az-prl-best-interests", name: "Best interests of the state", citation: "Carlson v. Pima County, 141 Ariz. 487 (1984)", summary: "Substantial, irreparable harm outweighs disclosure."),
            ExemptionDescriptor(id: "az-prl-privacy", name: "Privacy", citation: "Scottsdale USD v. KPNX, 191 Ariz. 297 (1998)", summary: "Privacy interest outweighs the public interest."),
            ExemptionDescriptor(id: "az-prl-confidential-statute", name: "Confidential by statute", citation: "A.R.S. § 41-151(2)(b)"),
            ExemptionDescriptor(id: "az-prl-attorney-client", name: "Attorney-client privilege and work product", citation: "Common law"),
            ExemptionDescriptor(id: "az-prl-eligible-person-address", name: "Protected persons' home address and phone", citation: "A.R.S. § 39-123", summary: "Officers, judges and other eligible persons."),
            ExemptionDescriptor(id: "az-prl-officer-photo", name: "Peace officer photographs", citation: "A.R.S. § 39-123(C)"),
            ExemptionDescriptor(id: "az-prl-crime-witness", name: "Crime witness identifying information", citation: "A.R.S. § 39-123.01"),
            ExemptionDescriptor(id: "az-prl-victim-image", name: "Victim and minor witness images", citation: "A.R.S. § 39-121.04"),
            ExemptionDescriptor(id: "az-prl-deceased-minor", name: "Deceased-minor images and 911 recordings", citation: "A.R.S. §§ 39-174, 39-175", summary: "Confidential from September 12, 2026."),
            ExemptionDescriptor(id: "az-prl-archaeology", name: "Archaeological and historic site locations", citation: "A.R.S. § 39-125"),
            ExemptionDescriptor(id: "az-prl-infrastructure-risk", name: "Infrastructure risk assessments", citation: "A.R.S. § 39-126"),
            ExemptionDescriptor(id: "az-prl-autopsy-images", name: "Autopsy images", citation: "A.R.S. § 11-597.02"),
            ExemptionDescriptor(id: "az-prl-purely-personal", name: "Purely personal records", citation: "Griffis v. Pinal County, 215 Ariz. 1 (2007)", summary: "Not public records at all."),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the records specifically enough for the custodian to find them."
        )
        let lowered = draft.bodyText.lowercased()
        if draft.isCommercialUse {
            if !lowered.contains("commercial purpose") {
                issues.append(ValidationIssue(
                    severity: .error,
                    message: "A commercial request must state its commercial purpose.",
                    suggestion: "A.R.S. § 39-121.03(A) requires a statement of the commercial purpose; commercial requesters may also be charged more."
                ))
            }
        } else if !lowered.contains("commercial") {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request doesn't say it's not for a commercial purpose.",
                suggestion: "Since September 26, 2025 every Arizona request must affirm that it is not for a commercial purpose (A.R.S. § 39-121.01(D)(1))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
