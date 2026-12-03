//
//  IdahoPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Idaho Public Records Act — Idaho Code §§ 74-101 to 74-127. Since
//  July 1, 2025 (H. 253) the response clock depends on whether the
//  requester is an Idaho resident, so Idaho is registered twice: once per
//  clock. Research and sources: Docs/Jurisdictions/ID.md.
//

import Foundation

nonisolated struct IdahoPRA: PublicRecordsLaw {
    enum Requester: Sendable {
        case resident
        case nonresident
    }

    static let residentLawID = "us-id-pra"
    static let nonresidentLawID = "us-id-pra-nonresident"

    let requester: Requester

    static let resident = IdahoPRA(requester: .resident)
    static let nonresident = IdahoPRA(requester: .nonresident)

    var id: String {
        switch requester {
        case .resident: Self.residentLawID
        case .nonresident: Self.nonresidentLawID
        }
    }

    var displayName: String {
        switch requester {
        case .resident: "Idaho Public Records Act (resident)"
        case .nonresident: "Idaho Public Records Act (nonresident)"
        }
    }

    var statuteName: String { "Idaho Public Records Act" }
    var citation: String { "Idaho Code §§ 74-101 to 74-127" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-ID", name: "Idaho", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "Idaho PRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Notice of Denial",
            appealVenues: ["District Court"]
        )
    }

    /// Residents: 3 working days. Nonresidents (not employed by a
    /// resident): 21 days, which the statute leaves unqualified and the
    /// Attorney General's manual reads as calendar days (§ 74-103(2)).
    /// Silence is a deemed denial (§ 74-103(3)).
    var responsePeriod: ResponsePeriod {
        switch requester {
        case .resident: .businessDays(3)
        case .nonresident: .calendarDays(21)
        }
    }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.idaho }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "id-ag-request-form",
                name: "Attorney General Public Records Request Form",
                summary: "Includes the residency attestation agencies may require (§ 74-102(4)).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "id-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Petition in the county where the records are (Idaho Code § 74-115); the only remedy. Hearing within 28 days of filing.",
                filingWindow: .calendarDays(180),
                practiceNote: "180 days from the date the denial was mailed. Fees are awarded only for frivolous conduct; a $1,000 penalty applies to bad-faith denials (§§ 74-116, 74-117)."
            ),
        ]
    }

    var appealGuidance: String {
        "Idaho has no administrative appeal. Petition the district court in the county where the records are kept within 180 days of the date the denial was mailed. The court must hear the case within 28 days."
    }

    var practiceNotes: [String] {
        [
            "Residents get an answer in 3 working days (10 with written notice); nonresidents not employed by a resident get 21 days (35 with notice) (Idaho Code § 74-103(2)). Pick the matching Idaho law for the request.",
            "Agencies may require you to attest under oath whether you're an Idaho resident (§ 74-102(4)).",
            "Say clearly that it's a public records request and send it to the agency's designated custodian (§ 74-103(1)).",
            "Give a specific date range and subject; agencies may ask for name, mailing address, email and phone (§ 74-102(4)).",
            "Lists obtained under the act may not be used as mailing or telephone lists (§ 74-120).",
            "Requests to the legislature go to the Speaker or President Pro Tem, copied the same day to the Legislative Services Office (§ 74-126).",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        switch requester {
        case .resident:
            [
                ExtensionTier(
                    id: "id-ext-resident",
                    name: "Longer time to locate or retrieve",
                    totalBusinessDays: 10,
                    citation: "Idaho Code § 74-103(2)",
                    note: "Up to 10 working days from the request, with written notice."
                ),
            ]
        case .nonresident:
            [
                ExtensionTier(
                    id: "id-ext-nonresident",
                    name: "Longer time to locate or retrieve",
                    window: .calendarDays(35),
                    anchor: .submission,
                    citation: "Idaho Code § 74-103(2)",
                    note: "Up to 35 days from the request, with written notice. The statute says only \u{201C}days\u{201D}; the Attorney General's manual calls them working days, so the agency may claim later."
                ),
            ]
        }
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "id-pra-other-law", name: "Exempt by other law", citation: "Idaho Code § 74-104(1)(a)"),
            ExemptionDescriptor(id: "id-pra-court-files", name: "Court files closed by rule", citation: "Idaho Code § 74-104(1)(b)"),
            ExemptionDescriptor(id: "id-pra-law-enforcement", name: "Law enforcement investigatory records", citation: "Idaho Code §§ 74-105(1), 74-124", summary: "Harm-based; inactive files are open."),
            ExemptionDescriptor(id: "id-pra-corrections", name: "Corrections records", citation: "Idaho Code § 74-105(4)(a)"),
            ExemptionDescriptor(id: "id-pra-critical-infrastructure", name: "Critical infrastructure", citation: "Idaho Code § 74-105(4)(b)"),
            ExemptionDescriptor(id: "id-pra-personnel", name: "Personnel records", citation: "Idaho Code § 74-106(1)", summary: "Pay, status and workplace stay public."),
            ExemptionDescriptor(id: "id-pra-personal-identifiers", name: "Personal data identifiers", citation: "Idaho Code § 74-106(4)(g)–(h)"),
            ExemptionDescriptor(id: "id-pra-tax", name: "Tax return information", citation: "Idaho Code § 74-106(5)"),
            ExemptionDescriptor(id: "id-pra-licensing-fitness", name: "Licensing fitness inquiries", citation: "Idaho Code § 74-106(9)"),
            ExemptionDescriptor(id: "id-pra-medical", name: "Medical records", citation: "Idaho Code § 74-106(13)"),
            ExemptionDescriptor(id: "id-pra-trade-secrets", name: "Trade secrets", citation: "Idaho Code § 74-107(1)"),
            ExemptionDescriptor(id: "id-pra-appraisals", name: "Pre-acquisition appraisals", citation: "Idaho Code § 74-107(3)"),
            ExemptionDescriptor(id: "id-pra-litigation-risk", name: "Anticipated litigation", citation: "Idaho Code § 74-107(11)"),
            ExemptionDescriptor(id: "id-pra-library-patron", name: "Library patron records", citation: "Idaho Code § 74-108(4)"),
            ExemptionDescriptor(id: "id-pra-exams", name: "Examination materials", citation: "Idaho Code § 74-108(6)"),
            ExemptionDescriptor(id: "id-pra-legislative", name: "Draft legislation and legislator communications", citation: "Idaho Code § 74-109"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Give a specific subject and date range (Idaho Code § 74-102(4))."
        )
        let lowered = draft.bodyText.lowercased()
        if !lowered.contains("public records request") && !lowered.contains("public record request") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "The request doesn't say it's a public records request.",
                suggestion: "Idaho Code § 74-103(1) runs the clock from a request that is clearly a public records request; say so in the first line."
            ))
        }
        if !lowered.contains("resident") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "No residency statement.",
                suggestion: "Agencies may require you to affirm under oath whether you're an Idaho resident; the answer sets the deadline (§ 74-102(4), § 74-103(2))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
