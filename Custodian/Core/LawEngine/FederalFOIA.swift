//
//  FederalFOIA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Federal Freedom of Information Act provider — 5 U.S.C. § 552, as
//  amended by the FOIA Improvement Act of 2016. Statutory citations in
//  the doc comments below map to Docs/FOIA.md, the research brief this
//  provider was built from. Where the law is genuinely unsettled (the
//  judicial limitations period), the prose says so instead of asserting
//  false precision.
//

import Foundation

/// FOIA requester fee categories, 5 U.S.C. § 552(a)(4)(A)(ii). The
/// category determines what an agency may charge and belongs in the
/// request letter, so it's stored per request (empty for OPRA).
nonisolated enum FOIAFeeCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case commercial
    case newsMedia = "news-media"
    case educational
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .commercial: "Commercial Use"
        case .newsMedia: "News Media"
        case .educational: "Educational / Scientific"
        case .other: "All Other Requesters"
        }
    }

    /// The sentence the generator drops into a request letter.
    var letterStatement: String {
        switch self {
        case .commercial:
            "For fee purposes, this request is made for commercial use."
        case .newsMedia:
            "For fee purposes, I am a representative of the news media; I therefore ask that fees be limited to reasonable duplication charges as provided by 5 U.S.C. § 552(a)(4)(A)(ii)(II)."
        case .educational:
            "For fee purposes, this request is made on behalf of an educational or noncommercial scientific institution; I therefore ask that fees be limited to reasonable duplication charges as provided by 5 U.S.C. § 552(a)(4)(A)(ii)(II)."
        case .other:
            "For fee purposes, I am an \u{201C}all other\u{201D} requester; I note that the first two hours of search time and the first 100 pages of duplication are provided without charge under 5 U.S.C. § 552(a)(4)(A)(iv)."
        }
    }
}

extension RecordsRequest {
    /// Typed accessor for the stored FOIA fee category; nil when unset or
    /// when the request isn't governed by a fee-category law.
    var foiaFeeCategory: FOIAFeeCategory? {
        get { FOIAFeeCategory(rawValue: feeCategoryRaw) }
        set { feeCategoryRaw = newValue?.rawValue ?? "" }
    }
}

nonisolated struct FederalFOIA: PublicRecordsLaw {
    /// Referenced by seeds, templates, and the agency directory.
    static let lawID = "us-foia"

    var id: String { Self.lawID }
    var displayName: String { "Federal FOIA" }
    var statuteName: String { "Freedom of Information Act" }
    var citation: String { "5 U.S.C. § 552" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US", name: "United States", level: .federal)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOIA",
            requestNoun: "FOIA Request",
            custodianTitle: "FOIA Officer",
            denialTerm: "Adverse Determination",
            appealVenues: [
                "Head of the agency (administrative appeal)",
                "Office of Government Information Services",
                "United States district court",
            ]
        )
    }

    /// "Within 20 days (excepting Saturdays, Sundays, and legal public
    /// holidays)" — § 552(a)(6)(A)(i).
    var responsePeriod: ResponsePeriod { .businessDays(20) }

    var holidayProvider: any HolidayProvider { FederalHolidayProvider() }

    /// Portal listed first: it's now the dominant channel, and some
    /// agencies (all of DHS since January 2026) accept nothing else.
    var submissionMethods: [SubmissionMethod] {
        [.portal, .email, .mail, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "foia-doj-361",
                name: "Certification of Identity (Form DOJ-361)",
                summary: "Required by DOJ components (FBI, DEA, ATF, …) for first-party requests — records about yourself are processed under FOIA and the Privacy Act together and need verified identity.",
                isRequired: false
            ),
            FormDescriptor(
                id: "foia-fee-waiver",
                name: "Fee Waiver Justification",
                summary: "Fees must be waived when disclosure is in the public interest because it is likely to contribute significantly to public understanding of government operations and is not primarily commercial — 5 U.S.C. § 552(a)(4)(A)(iii).",
                isRequired: false
            ),
            FormDescriptor(
                id: "foia-expedite",
                name: "Expedited Processing Justification",
                summary: "A certified statement of compelling need — imminent threat to life or safety, or urgency to inform the public about federal government activity — 5 U.S.C. § 552(a)(6)(E).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "foia-agency-appeal",
                name: "Agency FOIA Appeal",
                summary: "Administrative appeal to the head of the agency. Free, no attorney required, and a prerequisite to suit in most cases (exhaustion). The agency must decide within 20 working days.",
                filingWindow: .calendarDays(90),
                practiceNote: "The FOIA Improvement Act of 2016 guarantees at least 90 days from the adverse determination (5 U.S.C. § 552(a)(6)(A)(i)(III)(aa)). Custodian counts 90 calendar days from the letter date, the earliest any agency allows. Some give more (DHS and SBA: 90 working days), and some count when the appeal is received rather than sent (EPA, Interior, Commerce, Energy, SSA, SEC, CIA), so file early. Send it to the agency's appeal office, often a different address than request intake."
            ),
            AppealVenue(
                id: "foia-ogis",
                name: "OGIS Mediation",
                summary: "Non-binding dispute resolution by the FOIA ombudsman at the National Archives (5 U.S.C. § 552(h)). Voluntary for both sides; OGIS cannot compel release. Contact: ogis@nara.gov, 202-741-5770, or OGIS, 8601 Adelphi Road, College Park, MD 20740-6001.",
                filingWindow: nil,
                practiceNote: "No filing deadline, and you need not appeal first, though OGIS encourages it and won't take a matter already in court. Mediation does not stop or extend the appeal window or any court deadline; calendar those independently."
            ),
            AppealVenue(
                id: "foia-district-court",
                name: "United States District Court",
                isCourt: true,
                summary: "Suit under 5 U.S.C. § 552(a)(4)(B); the court reviews de novo and the government bears the burden. Substantially prevailing plaintiffs may recover fees.",
                filingWindow: nil,
                practiceNote: "If the agency misses its deadline you may sue without appealing (constructive exhaustion, § 552(a)(6)(C)(i)), but once it answers before you file, courts require the appeal first (Oglesby v. Department of the Army, D.C. Cir. 1990). FOIA sets no limitations period; courts apply the 6-year catch-all of 28 U.S.C. § 2401(a), but when it starts is unsettled (some courts start it when the agency first misses its deadline). Confirm current law or consult counsel well before relying on the outer bound."
            ),
        ]
    }

    /// The one-time "unusual circumstances" extension: ten more working
    /// days, with written notice required before the original twenty run
    /// out (5 U.S.C. § 552(a)(6)(B)).
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "foia-unusual",
                name: "Unusual circumstances",
                totalBusinessDays: 30,
                citation: "5 U.S.C. § 552(a)(6)(B)",
                note: "One-time ten-working-day extension for records at field facilities, voluminous requests, or inter-agency consultation. The agency's written notice must arrive within the original twenty working days.",
                lateNoticeConsequence: "A late notice doesn't extend the deadline: the twenty working days stand, you may sue without appealing (5 U.S.C. § 552(a)(6)(C)(i)), and the agency generally may not charge search fees (§ 552(a)(4)(A)(viii))."
            ),
        ]
    }

    /// § 552(a)(6)(A)(ii): the agency may stop the twenty-day clock once to
    /// ask the requester for information, and as needed to clarify fees;
    /// receiving the requester's answer ends the tolling period.
    var tollingRules: [TollingRule] {
        [
            TollingRule(
                id: "foia-information-request",
                name: "Request for information",
                citation: "5 U.S.C. § 552(a)(6)(A)(ii)(I)",
                note: "Allowed once per request. The clock restarts the day the agency receives your answer, so reply in writing and keep proof of delivery."
            ),
            TollingRule(
                id: "foia-fee-clarification",
                name: "Fee clarification",
                citation: "5 U.S.C. § 552(a)(6)(A)(ii)(II)",
                note: "Allowed as often as needed to settle fee issues, such as agreeing to pay an estimate. The clock restarts when the agency receives your answer."
            ),
        ]
    }

    /// Where federal requesters go. Each agency's own portal and FOIA.gov
    /// form live in the federal agency directory, per component.
    var officialResources: [LawResource] {
        [
            LawResource(id: "foia-statute", title: "5 U.S.C. § 552",
                        link: "https://www.law.cornell.edu/uscode/text/5/552", kind: .statute),
            LawResource(id: "foia-gov", title: "FOIA.gov",
                        link: "https://www.foia.gov/", kind: .portal,
                        summary: "The government-wide portal. Many agencies take requests through its form; others link to their own portal."),
            LawResource(id: "foia-gov-agency-search", title: "Find an agency on FOIA.gov",
                        link: "https://www.foia.gov/agency-search.html", kind: .portal,
                        summary: "Every agency component with its FOIA contacts, public liaison and request form."),
            LawResource(id: "foia-gov-how-to", title: "How to make a FOIA request",
                        link: "https://www.foia.gov/how-to.html", kind: .guidance),
            LawResource(id: "foia-doj-guide", title: "DOJ Guide to the Freedom of Information Act",
                        link: "https://www.justice.gov/oip/doj-guide-freedom-information-act-0", kind: .guidance,
                        summary: "The Office of Information Policy's chapter-by-chapter treatment of the statute and case law."),
            LawResource(id: "foia-doj-regs", title: "DOJ FOIA regulations (28 C.F.R. Part 16)",
                        link: "https://www.ecfr.gov/current/title-28/chapter-I/part-16", kind: .regulation,
                        summary: "Each agency publishes its own FOIA regulations; DOJ's are the common template."),
            LawResource(id: "foia-ogis", title: "Office of Government Information Services (OGIS)",
                        link: "https://www.archives.gov/ogis", kind: .appealBody,
                        summary: "The FOIA ombudsman at the National Archives: free mediation between requesters and agencies."),
        ].compactMap { $0 }
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(
                id: "foia-b1", name: "(b)(1) National security",
                citation: "5 U.S.C. § 552(b)(1)",
                summary: "Properly classified national defense or foreign policy information."
            ),
            ExemptionDescriptor(
                id: "foia-b2", name: "(b)(2) Internal agency rules",
                citation: "5 U.S.C. § 552(b)(2)",
                summary: "Records related solely to internal personnel rules and practices."
            ),
            ExemptionDescriptor(
                id: "foia-b3", name: "(b)(3) Other statutes",
                citation: "5 U.S.C. § 552(b)(3)",
                summary: "Information another statute specifically exempts from disclosure — the agency must name the statute."
            ),
            ExemptionDescriptor(
                id: "foia-b4", name: "(b)(4) Trade secrets / commercial",
                citation: "5 U.S.C. § 552(b)(4)",
                summary: "Trade secrets and confidential commercial or financial information."
            ),
            ExemptionDescriptor(
                id: "foia-b5", name: "(b)(5) Deliberative process / privileges",
                citation: "5 U.S.C. § 552(b)(5)",
                summary: "Inter/intra-agency memoranda: deliberative process, attorney-client, and work-product privileges. Post-2016, the agency must also show foreseeable harm."
            ),
            ExemptionDescriptor(
                id: "foia-b6", name: "(b)(6) Personal privacy",
                citation: "5 U.S.C. § 552(b)(6)",
                summary: "Personnel, medical, and similar files whose disclosure would clearly be an unwarranted privacy invasion."
            ),
            ExemptionDescriptor(
                id: "foia-b7", name: "(b)(7) Law-enforcement records",
                citation: "5 U.S.C. § 552(b)(7)",
                summary: "Law-enforcement records whose release could cause one of six enumerated harms, (b)(7)(A) interference through (b)(7)(F) endangerment. Note the subpart the agency cites."
            ),
            ExemptionDescriptor(
                id: "foia-b8", name: "(b)(8) Financial institutions",
                citation: "5 U.S.C. § 552(b)(8)",
                summary: "Records of agencies that regulate or supervise financial institutions."
            ),
            ExemptionDescriptor(
                id: "foia-b9", name: "(b)(9) Geological data",
                citation: "5 U.S.C. § 552(b)(9)",
                summary: "Geological and geophysical information concerning wells."
            ),
        ]
    }

    var appealGuidance: String {
        """
        An adverse determination may be appealed administratively to the \
        head of the agency — you have at least 90 calendar days, and in \
        most cases must exhaust this step before suing. OGIS mediation is \
        available at any point as a non-binding alternative that does not \
        pause any deadline. Suit lies in federal district court; FOIA \
        specifies no limitations period, and while courts generally apply \
        the six-year catch-all of 28 U.S.C. § 2401(a), its start date is \
        unsettled — do not treat it as a safe harbor.
        """
    }

    /// An administrative appeal and OGIS mediation are between a
    /// requester and an agency; district court is a civil action.
    func appealPacketProfile(for venue: AppealVenue?) -> AppealPacketProfile {
        var profile = AppealPacketProfile.standard(for: self, venue: venue)
        profile.filingName = "Freedom of Information Act Appeal"
        profile.respondentRole = "Agency"
        switch venue?.id {
        case "foia-agency-appeal":
            profile.citation = "5 U.S.C. § 552(a)(6)(A)"
        case "foia-ogis":
            profile.filingName = "Request for OGIS Mediation"
            profile.citation = "5 U.S.C. § 552(h)"
        case "foia-district-court":
            profile.filingName = "Complaint"
            profile.filerRole = "Plaintiff"
            profile.respondentRole = "Defendant"
            profile.citation = "5 U.S.C. § 552(a)(4)(B)"
        default:
            break
        }
        return profile
    }

    var practiceNotes: [String] {
        [
            "The 20-working-day clock excludes Saturdays, Sundays, and federal holidays; agencies may claim one extension of up to 10 additional working days for \u{201C}unusual circumstances\u{201D} by written notice (§ 552(a)(6)(B)).",
            "Most agencies use multitrack processing (§ 552(a)(6)(D)) — simple requests move much faster, so narrow, well-described requests can shave months.",
            "Non-commercial requesters get the first 2 hours of search and the first 100 pages free (§ 552(a)(4)(A)(iv)); news-media and educational requesters pay duplication only.",
            "Expedited processing requires a certified statement of compelling need; the agency must decide within 10 days, which DOJ counts as calendar days (§ 552(a)(6)(E); 28 C.F.R. § 16.5(e)).",
            "An agency that misses its deadline may not charge search fees, or any fees to news-media and educational requesters (§ 552(a)(4)(A)(viii)). Custodian flags this on the request's fees.",
            "The clock starts when the right component receives the request, but no later than ten days after any designated intake office gets it (§ 552(a)(6)(A)(ii)). Address the component that holds the records.",
            "Government shutdowns don't stop the clock: the statute excludes only weekends and legal public holidays (DOJ OIP, November 2025).",
            "Requests about yourself are processed under FOIA and the Privacy Act together; DOJ components require a Certification of Identity (Form DOJ-361).",
            "Portal-only intake is spreading: DHS and its components stopped accepting mail and email requests in January 2026; the FBI's electronic channel is its eFOIPA portal.",
            "Requests are routinely referred to another agency or component that originated the records — the receiving agency answers you directly; track it with the \u{201C}Referred\u{201D} status.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let body = draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = body.lowercased()

        if draft.agencyName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No agency is selected.",
                suggestion: "FOIA requests go to a specific agency — and often a specific component (the FBI processes its own requests, not DOJ generally)."
            ))
        }

        if body.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request does not describe any records.",
                suggestion: "FOIA requires that a request \u{201C}reasonably describes\u{201D} the records sought — enough for a professional employee familiar with the subject to locate them."
            ))
        }

        if lowered.contains("any and all") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "\u{201C}Any and all\u{201D} phrasing invites an overbreadth response and the slow track.",
                suggestion: "Name the record types, the offices likely to hold them, and a date range — narrower requests qualify for faster multitrack processing."
            ))
        }

        if !body.isEmpty && !containsYear(body) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "No date range detected.",
                suggestion: "A bounded timeframe speeds search and may qualify the request for the simple track."
            ))
        }

        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Commercial-use requests pay search, duplication, and review fees.",
                suggestion: "Set the fee category to Commercial Use so the letter states it accurately — misstating a category can delay processing."
            ))
        }

        if lowered.contains(" my ") || lowered.hasPrefix("my ")
            || lowered.contains("myself") || lowered.contains("about me") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "This may be a first-party (Privacy Act) request.",
                suggestion: "Records about yourself generally require identity verification — DOJ components use Form DOJ-361, Certification of Identity."
            ))
        }

        return issues
    }

    private func containsYear(_ text: String) -> Bool {
        text.ranges(of: /(19|20)\d{2}/).isEmpty == false
    }
}
