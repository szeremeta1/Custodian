//
//  UnitedKingdomFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Freedom of Information Act 2000 (c. 36): requests to public
//  authorities in England, Wales and Northern Ireland and to UK-wide
//  bodies. Scottish public authorities answer under the Freedom of
//  Information (Scotland) Act 2002, which this provider does not model.
//  Research and sources: Docs/Jurisdictions/UK.md.
//

import Foundation

nonisolated struct UnitedKingdomFOIA: PublicRecordsLaw {
    static let lawID = "uk-foia"

    var id: String { Self.lawID }
    var displayName: String { "UK Freedom of Information Act 2000" }
    var statuteName: String { "Freedom of Information Act 2000" }
    var citation: String { "Freedom of Information Act 2000, c. 36" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "UK", name: "United Kingdom", level: .federal)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOI Act",
            requestNoun: "Freedom of Information Request",
            custodianTitle: "Freedom of Information Officer",
            denialTerm: "Refusal Notice",
            appealVenues: ["Internal Review", "Information Commissioner's Office", "First-tier Tribunal (Information Rights)"]
        )
    }

    /// "Promptly and in any event not later than the twentieth working
    /// day following the date of receipt" (s. 10(1)). A working day
    /// leaves out Saturdays, Sundays, Christmas Day, Good Friday and bank
    /// holidays in any part of the United Kingdom (s. 10(6)).
    var responsePeriod: ResponsePeriod { .businessDays(20) }

    var holidayProvider: any HolidayProvider { UnitedKingdomHolidayProvider() }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "uk-internal-review",
                name: "Internal Review",
                summary: "Ask the authority to review its refusal or its handling of the request. The Information Commissioner expects this first (s. 45 Code of Practice, part 5).",
                filingWindow: .businessDays(40),
                practiceNote: "The Code of Practice lets an authority refuse a review asked for more than 40 working days after its response. The authority should answer within 20 working days, 40 at most."
            ),
            AppealVenue(
                id: "uk-ico",
                name: "Information Commissioner's Office",
                summary: "Complaint under s. 50 that the request was not dealt with as the Act requires. The Commissioner issues a decision notice.",
                filingWindow: nil,
                practiceNote: "Complain without undue delay: the Commissioner may decline a complaint made more than six weeks after the internal review (s. 50(2)(b))."
            ),
            AppealVenue(
                id: "uk-first-tier-tribunal",
                name: "First-tier Tribunal (Information Rights)",
                isCourt: true,
                summary: "Appeal against the Commissioner's decision notice (s. 57).",
                filingWindow: .calendarDays(28),
                practiceNote: "28 days from the date the decision notice was sent (Tribunal Procedure Rules, r. 22)."
            ),
        ]
    }

    var appealGuidance: String {
        "Ask the authority for an internal review first, within 40 working days of its response. If the review upholds the refusal, or doesn't arrive, complain to the Information Commissioner's Office under section 50. A decision notice can be appealed to the First-tier Tribunal within 28 days."
    }

    var practiceNotes: [String] {
        [
            "The request must be in writing, give your name and an address for the reply, and describe the information (s. 8). An email address is enough.",
            "The 20 working days run from the day after the authority receives the request; a request that arrives on a weekend or bank holiday is received on the next working day (s. 10(1), (6)).",
            "A bank holiday anywhere in the United Kingdom is not a working day for any authority (s. 10(6)).",
            "If the authority needs to weigh the public interest, it may take longer, but must say so within the 20 working days and name the exemption (ss. 10(3), 17).",
            "A reasonable request to clarify stops the clock until you answer (s. 1(3)); a fees notice stops it until the fee is paid (s. 9).",
            "Environmental information is handled under the Environmental Information Regulations 2004: 20 working days, extendable to 40.",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "uk-public-interest",
                name: "Public interest test",
                totalBusinessDays: 40,
                citation: "Freedom of Information Act 2000, s. 10(3)",
                note: "The Act says only \"reasonable in the circumstances\"; the Information Commissioner's guidance is that the whole response should take no more than 40 working days. The authority must still say within 20 working days which exemption it is considering (s. 17(1)).",
                requiresNoticeWithinOriginalWindow: true
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "uk-foia-s12", name: "s. 12 Cost limit", citation: "Freedom of Information Act 2000, s. 12", summary: "Complying would exceed the appropriate limit (£600 central government, £450 others)."),
            ExemptionDescriptor(id: "uk-foia-s14", name: "s. 14 Vexatious or repeated", citation: "Freedom of Information Act 2000, s. 14"),
            ExemptionDescriptor(id: "uk-foia-s21", name: "s. 21 Accessible by other means", citation: "Freedom of Information Act 2000, s. 21"),
            ExemptionDescriptor(id: "uk-foia-s22", name: "s. 22 Intended for future publication", citation: "Freedom of Information Act 2000, s. 22"),
            ExemptionDescriptor(id: "uk-foia-s23", name: "s. 23 Security bodies", citation: "Freedom of Information Act 2000, s. 23"),
            ExemptionDescriptor(id: "uk-foia-s24", name: "s. 24 National security", citation: "Freedom of Information Act 2000, s. 24"),
            ExemptionDescriptor(id: "uk-foia-s27", name: "s. 27 International relations", citation: "Freedom of Information Act 2000, s. 27"),
            ExemptionDescriptor(id: "uk-foia-s30", name: "s. 30 Investigations and proceedings", citation: "Freedom of Information Act 2000, s. 30"),
            ExemptionDescriptor(id: "uk-foia-s31", name: "s. 31 Law enforcement", citation: "Freedom of Information Act 2000, s. 31"),
            ExemptionDescriptor(id: "uk-foia-s35", name: "s. 35 Formulation of government policy", citation: "Freedom of Information Act 2000, s. 35"),
            ExemptionDescriptor(id: "uk-foia-s36", name: "s. 36 Prejudice to the conduct of public affairs", citation: "Freedom of Information Act 2000, s. 36"),
            ExemptionDescriptor(id: "uk-foia-s40", name: "s. 40 Personal information", citation: "Freedom of Information Act 2000, s. 40"),
            ExemptionDescriptor(id: "uk-foia-s41", name: "s. 41 Information provided in confidence", citation: "Freedom of Information Act 2000, s. 41"),
            ExemptionDescriptor(id: "uk-foia-s42", name: "s. 42 Legal professional privilege", citation: "Freedom of Information Act 2000, s. 42"),
            ExemptionDescriptor(id: "uk-foia-s43", name: "s. 43 Commercial interests", citation: "Freedom of Information Act 2000, s. 43"),
            ExemptionDescriptor(id: "uk-foia-s44", name: "s. 44 Prohibited by other law", citation: "Freedom of Information Act 2000, s. 44"),
        ]
    }

    var officialResources: [LawResource] { [] }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: terminology.custodianTitle)
        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "A request under the Freedom of Information Act must give the applicant's name.",
                suggestion: "Add your name in Settings → Requester. A request without one isn't valid under section 8."
            ))
        }
        return issues
    }
}
