//
//  UtahGRAMA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Utah Government Records Access and Management Act — Utah Code Title
//  63G, Chapter 2. Research and sources: Docs/Jurisdictions/UT.md.
//

import Foundation

nonisolated struct UtahGRAMA: PublicRecordsLaw {
    static let lawID = "us-ut-grama"

    var id: String { Self.lawID }
    var displayName: String { "Utah GRAMA" }
    var statuteName: String { "Utah Government Records Access and Management Act" }
    var citation: String { "Utah Code Ann. tit. 63G, ch. 2" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-UT", name: "Utah", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "GRAMA",
            requestNoun: "GRAMA Request",
            custodianTitle: "Records Officer",
            denialTerm: "Notice of Denial",
            appealVenues: [
                "Chief Administrative Officer",
                "Director of the Government Records Office",
                "District Court",
            ]
        )
    }

    /// Ten business days after receipt; five when an expedited response
    /// benefits the public (§ 63G-2-204(4)(b)). Silence is a denial
    /// (§ 204(9)).
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.utah }

    var submissionMethods: [SubmissionMethod] { [.portal, .email, .mail, .fax, .inPerson] }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ut-archives-grama-request",
                name: "GRAMA Request Form (State Archives)",
                summary: "Optional statewide form; any written request with the § 204(1) details works. archives.utah.gov",
                isRequired: false
            ),
            FormDescriptor(
                id: "ut-orp",
                name: "Utah Open Records Portal",
                summary: "openrecords.utah.gov submits a request to most state and many local entities. Records delivered there are kept only 60 days.",
                isRequired: false
            ),
        ]
    }

    /// Every calendar-day window rolls a weekend or holiday last day to the
    /// next business day (§ 68-3-7(2)).
    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ut-cao",
                name: "Chief Administrative Officer",
                summary: "Mandatory first appeal of a denial, deemed denial, fee-waiver denial or extraordinary-circumstances notice (§ 63G-2-401).",
                filingWindow: .calendarDays(30),
                practiceNote: "The officer decides within 10 business days (5 if expedited); silence affirms the denial and opens the next appeal."
            ),
            AppealVenue(
                id: "ut-gro",
                name: "Director, Government Records Office",
                summary: "Free de novo appeal from the chief administrative officer's decision (§ 63G-2-403). Replaced the State Records Committee in 2025.",
                filingWindow: .calendarDays(30),
                practiceNote: "Hearing 16–64 days after filing; order within 7 business days of the hearing. Serve the agency the same day. Ombudsman mediation pauses this window."
            ),
            AppealVenue(
                id: "ut-local-board",
                name: "Local Appeals Board",
                summary: "Cities, counties and districts with a GRAMA ordinance may route appeals to their own board (§ 63G-2-701).",
                filingWindow: nil,
                practiceNote: "The window is set by the local ordinance, which must be filed with State Archives."
            ),
            AppealVenue(
                id: "ut-ombudsman",
                name: "Government Records Ombudsman",
                summary: "Voluntary mediation (§ 63A-12-204). Request it before the Director or court window runs out.",
                filingWindow: nil,
                practiceNote: "Mediation suspends the Director and district-court windows until the ombudsman certifies it has ended."
            ),
            AppealVenue(
                id: "ut-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Petition for judicial review, heard de novo (§ 63G-2-404).",
                filingWindow: .calendarDays(30),
                practiceNote: "Since 2025 H.B. 69, attorney fees need substantial prevailing plus a bad-faith finding (§ 63G-2-802)."
            ),
        ]
    }

    var appealGuidance: String {
        "Appeal a denial, a deemed denial (no answer by the deadline) or an extraordinary-circumstances notice to the agency's chief administrative officer within 30 days. From that decision, appeal within 30 days to the Director of the Government Records Office, or petition the district court. Ombudsman mediation pauses both windows."
    }

    var practiceNotes: [String] {
        [
            "Ask for an expedited response and say how release benefits the public: the clock drops to 5 business days, and journalists are presumed to qualify (§ 63G-2-204(5)).",
            "Include your name, mailing address, email and daytime phone, and describe the records with reasonable specificity (§ 204(1)).",
            "Send one entity per request; a single request may not go to several entities (§ 204(1)(b)).",
            "No answer by the deadline is a denial (§ 204(9)); the 30-day appeal clock starts then.",
            "Extensions for audits, volume or computer programming have no fixed end date; the agency's notice must give one, and you can appeal an unreasonable date.",
            "Cities, counties and school districts may set different response and appeal times by ordinance (§ 63G-2-701).",
            "Fee waivers: cite § 63G-2-203(4) (public benefit, subject of the record, or inability to pay).",
        ]
    }

    /// Fixed-length extraordinary-circumstance tracks (§ 63G-2-204(6)–(7)).
    /// The audit, volume and programming tracks have no statutory end date
    /// and are left to the agency's notice. Every notice must arrive inside
    /// the original window (§ 204(4)(b)(iv)).
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ut-ec-legal",
                name: "Legal issues need counsel",
                window: .businessDays(5),
                anchor: .originalDeadline,
                citation: "Utah Code § 63G-2-204(6)(f), (7)(d)",
                note: "Approve or deny within 5 business days after the original deadline."
            ),
            ExtensionTier(
                id: "ut-ec-editing",
                name: "Extensive editing to segregate",
                window: .businessDays(15),
                anchor: .submission,
                citation: "Utah Code § 63G-2-204(6)(g), (7)(e)",
                note: "Fulfil within 15 business days of the original request."
            ),
            ExtensionTier(
                id: "ut-ec-other-entity",
                name: "Record in use by another entity",
                window: .businessDays(5),
                anchor: .notice,
                citation: "Utah Code § 63G-2-204(6)(a), (7)(a)",
                note: "Strictly, the 5 business days run from the originating entity's request to get the record back; the notice date is the closest date Custodian knows."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ut-grama-other-law", name: "Restricted by other law", citation: "Utah Code § 63G-2-201(3)(b)", summary: "A statute, court rule or federal law restricts access."),
            ExemptionDescriptor(id: "ut-grama-personnel", name: "Employee and applicant records", citation: "Utah Code § 63G-2-302(2)(a)", summary: "Private when properly classified."),
            ExemptionDescriptor(id: "ut-grama-privacy", name: "Clearly unwarranted invasion of privacy", citation: "Utah Code § 63G-2-302(2)(d)", summary: "Private; weighed under § 201."),
            ExemptionDescriptor(id: "ut-grama-medical", name: "Medical and controlled records", citation: "Utah Code §§ 63G-2-302(1)(b), -304", summary: "Medical data private; harmful psychological data controlled."),
            ExemptionDescriptor(id: "ut-grama-trade-secret", name: "Trade secrets", citation: "Utah Code § 63G-2-305(1)", summary: "Needs a business-confidentiality claim under § 309."),
            ExemptionDescriptor(id: "ut-grama-commercial-info", name: "Commercial or financial information", citation: "Utah Code § 63G-2-305(2)", summary: "Release would cause competitive injury; needs a § 309 claim."),
            ExemptionDescriptor(id: "ut-grama-procurement", name: "Procurement", citation: "Utah Code § 63G-2-305(6)", summary: "Release would impair a procurement."),
            ExemptionDescriptor(id: "ut-grama-enforcement", name: "Investigative and enforcement records", citation: "Utah Code § 63G-2-305(10)", summary: "Interference with investigations, fair trial, sources or techniques."),
            ExemptionDescriptor(id: "ut-grama-safety", name: "Life or safety", citation: "Utah Code § 63G-2-305(11)", summary: "Release would jeopardize someone's life or safety."),
            ExemptionDescriptor(id: "ut-grama-security", name: "Security of government systems", citation: "Utah Code § 63G-2-305(12)", summary: "Property, programs or record-keeping systems."),
            ExemptionDescriptor(id: "ut-grama-attorney-client", name: "Attorney-client privilege", citation: "Utah Code § 63G-2-305(17)"),
            ExemptionDescriptor(id: "ut-grama-litigation", name: "Litigation work product", citation: "Utah Code § 63G-2-305(18)", summary: "Prepared in anticipation of litigation."),
            ExemptionDescriptor(id: "ut-grama-drafts", name: "Drafts", citation: "Utah Code § 63G-2-305(22)", summary: "Unless a draft is public under § 301(3)."),
            ExemptionDescriptor(id: "ut-grama-strategy", name: "Bargaining or litigation strategy", citation: "Utah Code § 63G-2-305(23)"),
            ExemptionDescriptor(id: "ut-grama-closed-meeting", name: "Closed-meeting records", citation: "Utah Code § 63G-2-305(32)"),
            ExemptionDescriptor(id: "ut-grama-settlement", name: "Settlement negotiations", citation: "Utah Code § 63G-2-305(33)", summary: "Final settlements are not covered."),
            ExemptionDescriptor(id: "ut-grama-shared-record", name: "Record held for another entity", citation: "Utah Code § 63G-2-204(2)", summary: "Denied with a referral to the entity that created the record."),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "GRAMA requires a description that identifies the record with reasonable specificity (§ 63G-2-204(1))."
        )
        if draft.requesterName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No requester name.",
                suggestion: "A GRAMA request must give your name, mailing address and daytime phone number (§ 63G-2-204(1)(a))."
            ))
        }
        let agencies = draft.agencyName.split(whereSeparator: { $0 == ";" || $0 == "\n" })
        if agencies.count > 1 {
            issues.append(ValidationIssue(
                severity: .error,
                message: "This request names more than one agency.",
                suggestion: "GRAMA forbids sending one request to several entities (§ 63G-2-204(1)(b)); file one request per entity."
            ))
        }
        let lowered = draft.bodyText.lowercased()
        if !lowered.contains("expedite") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Expedited handling isn't requested.",
                suggestion: "If release benefits the public, say so and ask for an expedited response: 5 business days instead of 10 (§ 63G-2-204(4)(b))."
            ))
        }
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
