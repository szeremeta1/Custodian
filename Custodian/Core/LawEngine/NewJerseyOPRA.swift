//
//  NewJerseyOPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  New Jersey Open Public Records Act provider — N.J.S.A. 47:1A-1 et seq.
//

import Foundation

nonisolated struct NewJerseyOPRA: PublicRecordsLaw {
    /// Referenced throughout the app as the default law identifier.
    static let lawID = "us-nj-opra"

    var id: String { Self.lawID }
    var displayName: String { "New Jersey OPRA" }
    var statuteName: String { "New Jersey Open Public Records Act" }
    var citation: String { "N.J.S.A. 47:1A-1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NJ", name: "New Jersey", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "OPRA",
            requestNoun: "OPRA Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial of Access",
            appealVenues: [
                "Government Records Council",
                "Superior Court of New Jersey",
            ]
        )
    }

    /// Seven business days after the custodian receives the request
    /// (N.J.S.A. 47:1A-5(i), (h)); the day of receipt is day zero. A
    /// commercial or Daniel's Law request runs 14, recorded as a tier.
    var responsePeriod: ResponsePeriod { .businessDays(7) }

    var holidayProvider: any HolidayProvider { NewJerseyHolidayProvider() }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "nj-opra-agency-form",
                name: "Agency OPRA Request Form",
                summary: "Requests go on the form the custodian adopted (N.J.S.A. 47:1A-5(g)). A letter or email works only if it has everything the form asks for, certifications included; otherwise it can be denied.",
                isRequired: false
            ),
            FormDescriptor(
                id: "nj-opra-commercial-certification",
                name: "Commercial Use Certification",
                summary: "Every requester must certify whether the records will be used for a commercial purpose before the request can be fulfilled (N.J.S.A. 47:1A-5(f)).",
                isRequired: true
            ),
            FormDescriptor(
                id: "nj-opra-conviction-certification",
                name: "Criminal Conviction Certification",
                summary: "Whether you have been convicted of an indictable offense. Asked on agency and GRC model forms; N.J.S.A. 47:1A-2.2 bars such a person from victims' personal information.",
                isRequired: false
            ),
            FormDescriptor(
                id: "nj-opra-legal-proceeding-certification",
                name: "Legal Proceeding Certification",
                summary: "Every requester must certify whether the records are sought in connection with a legal proceeding, and identify it, before the request can be fulfilled (N.J.S.A. 47:1A-5(g)).",
                isRequired: true
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nj-grc",
                name: "Government Records Council",
                summary: "Denial of Access Complaint under N.J.S.A. 47:1A-6. No filing fee, and requesters routinely file without a lawyer.",
                filingWindow: .calendarDays(45),
                practiceNote: "Within 45 days of the denial (N.J.S.A. 47:1A-6, as amended by P.L. 2024, c. 16), or of the end of the response period if the custodian never answered. Only a requester accurately identified by name may file."
            ),
            AppealVenue(
                id: "nj-superior-court",
                name: "Superior Court of New Jersey",
                isCourt: true,
                summary: "Summary action in the Law Division by verified complaint and order to show cause. Fees are discretionary, and mandatory only for an unreasonable, bad-faith or knowing and willful denial.",
                filingWindow: .calendarDays(45),
                practiceNote: "Within 45 days of the denial (N.J.S.A. 47:1A-6; earlier Mason v. City of Hoboken, 196 N.J. 51 (2008)). If the agency produces the records within seven business days of service, the case is dismissed without prejudice."
            ),
        ]
    }

    /// P.L. 2024, c. 16 (effective September 3, 2024), N.J.S.A. 47:1A-5(i).
    /// A commercial or Daniel's Law request takes 14 business days; records
    /// in storage up to 21 business days from the notice. The custodian
    /// must give notice within the original seven business days, and a
    /// failure to respond in time is a deemed denial. The open-ended
    /// "unforeseen circumstances" extension has no fixed length, so it is
    /// recorded as a custom date. Tier ids are persisted: "nj-redaction"
    /// keeps its id for the Daniel's Law track.
    static let lateNoticeConsequence = "Without timely notice, a failure to respond in time is a deemed denial (N.J.S.A. 47:1A-5(i), as amended by P.L. 2024, c. 16)."

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "nj-redaction",
                name: "Daniel's Law review",
                totalBusinessDays: 14,
                citation: "N.J.S.A. 47:1A-5(i), as amended by P.L. 2024, c. 16",
                note: "Fourteen business days from receipt when records must be reviewed for Daniel's Law (P.L. 2021, c. 371) addresses. Notice of the extra time must arrive within the original seven business days.",
                lateNoticeConsequence: Self.lateNoticeConsequence
            ),
            ExtensionTier(
                id: "nj-storage",
                name: "Records in storage or archived",
                window: .businessDays(21),
                anchor: .notice,
                citation: "N.J.S.A. 47:1A-5(i), as amended by P.L. 2024, c. 16",
                note: "Up to 21 business days from the date you're told the records are in storage, given within seven business days (14 for a commercial or Daniel's Law request). If they aren't available by then, access is deemed denied.",
                lateNoticeConsequence: Self.lateNoticeConsequence
            ),
            ExtensionTier(
                id: "nj-commercial",
                name: "Commercial-purpose request",
                totalBusinessDays: 14,
                citation: "N.J.S.A. 47:1A-5, as amended by P.L. 2024, c. 16",
                note: "Commercial requests get 14 business days from receipt, with notice of the extra time within seven. To get the records in seven, the custodian may charge up to twice the cost of production.",
                lateNoticeConsequence: Self.lateNoticeConsequence
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(
                id: "opra-acd",
                name: "Advisory, consultative, or deliberative",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Pre-decisional deliberative material — the most-cited OPRA exemption."
            ),
            ExemptionDescriptor(
                id: "opra-criminal-investigatory",
                name: "Criminal investigatory records",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Records held by law enforcement pertaining to a criminal investigation, not required by law to be kept."
            ),
            ExemptionDescriptor(
                id: "opra-ongoing-investigation",
                name: "Ongoing investigation",
                citation: "N.J.S.A. 47:1A-3(a)",
                summary: "Disclosure would be inimical to the public interest while an investigation is in progress."
            ),
            ExemptionDescriptor(
                id: "opra-privacy",
                name: "Reasonable expectation of privacy",
                citation: "N.J.S.A. 47:1A-1",
                summary: "Courts weigh disclosure against a citizen's reasonable expectation of privacy using the Burnett v. County of Bergen factors (from Doe v. Poritz)."
            ),
            ExemptionDescriptor(
                id: "opra-pii",
                name: "Personal identifying information",
                citation: "N.J.S.A. 47:1A-1.1, as amended by P.L. 2024, c. 16",
                summary: "Social Security, credit and debit card and bank account numbers, month and day of birth, telephone and driver's license numbers, and personal email addresses required for government services (expanded by the 2024 amendments). Home addresses are exempt only for judges, police, prosecutors and child protective investigators under Daniel's Law."
            ),
            ExemptionDescriptor(
                id: "opra-security",
                name: "Security measures and surveillance",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Security measures, emergency procedures, and surveillance techniques whose disclosure would create a risk."
            ),
            ExemptionDescriptor(
                id: "opra-footage",
                name: "Security camera footage",
                citation: "N.J.S.A. 47:1A-1.1, as amended by P.L. 2024, c. 16",
                summary: "Security system footage of a public building, facility or grounds is public only when the request names a specific incident, or a specific date and limited time, and release wouldn't compromise the system."
            ),
            ExemptionDescriptor(
                id: "opra-attorney-client",
                name: "Attorney-client privilege / work product",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Privileged communications and litigation work product."
            ),
            ExemptionDescriptor(
                id: "opra-personnel",
                name: "Personnel and pension records",
                citation: "N.J.S.A. 47:1A-10",
                summary: "Personnel records beyond name, title, position, salary, payroll record, length of service, date of and reason for separation, and the amount and type of any pension."
            ),
            ExemptionDescriptor(
                id: "opra-victim",
                name: "Victims' records",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Individually identifiable files held by a victims' rights agency, and domestic violence offense reports."
            ),
            ExemptionDescriptor(
                id: "opra-indecent-images",
                name: "Indecent or graphic images",
                citation: "N.J.S.A. 47:1A-1.1, 47:1A-5.2",
                summary: "Indecent or graphic images of a person's intimate parts, added by P.L. 2024, c. 16."
            ),
            ExemptionDescriptor(
                id: "opra-minor-pii",
                name: "Minors' personal identifying information",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Personal identifying information of anyone under 18, added by P.L. 2024, c. 16."
            ),
        ]
    }

    var appealGuidance: String {
        """
        A denial of access may be challenged in either of two venues within \
        45 days of the denial (N.J.S.A. 47:1A-6): a Denial of Access \
        Complaint with the Government Records Council (no filing fee), or \
        an action in the Superior Court of New Jersey. Only a requester \
        accurately identified by name may file.
        """
    }

    /// The GRC's own words for the two sides of a Denial of Access
    /// Complaint; Superior Court is an ordinary civil action.
    func appealPacketProfile(for venue: AppealVenue?) -> AppealPacketProfile {
        var profile = AppealPacketProfile.standard(for: self, venue: venue)
        profile.citation = "N.J.S.A. 47:1A-6"
        switch venue?.id {
        case "nj-grc":
            profile.filingName = "Denial of Access Complaint"
            profile.filerRole = "Complainant"
            profile.respondentRole = "Custodian of Record"
        case "nj-superior-court":
            profile.filingName = "Verified Complaint"
            profile.filerRole = "Plaintiff"
            profile.respondentRole = "Defendant"
        default:
            profile.filingName = "Challenge to a Denial of Access"
        }
        return profile
    }

    var practiceNotes: [String] {
        [
            "Budgets, bills, vouchers, contracts, and salary information are “immediate access” records — though under the 2024 amendments, immediate access no longer applies to records older than 24 months.",
            "Seven business days is the default. A commercial or Daniel's Law request gets 14; records in storage up to 21 more from the notice; a fire district with one custodian gets seven more. Notice of any extra time must arrive within the original seven business days.",
            "A reasonable extension for unforeseen circumstances is also allowed, with notice within seven business days; it has no fixed length, so record the date the custodian gives.",
            "Every request must say whether it's for a commercial purpose and whether it's connected to a legal proceeding, or it won't be fulfilled (N.J.S.A. 47:1A-5(f), (g)).",
            "During a declared state of emergency, public health emergency or local disaster emergency the deadlines don't apply; the custodian must make a reasonable effort to respond (P.L. 2024, c. 16).",
            "Special service charges now carry a rebuttable presumption of reasonableness (P.L. 2024, c. 16) — demand a written, itemized estimate before agreeing.",
            "Anonymous requests remain allowed, but anonymous requesters cannot appeal a denial to the GRC or in court, and a missed deadline isn't a deemed denial for them.",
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
                suggestion: "OPRA requests are directed to a specific public agency's records custodian."
            ))
        }

        if body.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request does not describe any records.",
                suggestion: "Identify the government records you seek as specifically as possible."
            ))
        }

        if lowered.contains("any and all") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "“Any and all” phrasing is a common ground for denial as overbroad.",
                suggestion: "Name the record type, the office that holds it, and a date range instead."
            ))
        }

        if !body.isEmpty && !containsYear(body) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "No date range detected.",
                suggestion: "Requests that bound the records by date are far less likely to be rejected as overbroad."
            ))
        }

        if lowered.contains("why") || lowered.contains("explain") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "OPRA reaches existing records, not answers to questions.",
                suggestion: "Agencies are not required to create records or explanations; ask for the documents themselves."
            ))
        }

        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request is marked for commercial use.",
                suggestion: "Certify the commercial purpose on the request. Commercial requests get 14 business days; to get the records in seven, the custodian may charge up to twice the cost of production (N.J.S.A. 47:1A-5(i))."
            ))
        }

        // P.L. 2024, c. 16 specificity rules — violations authorize the
        // custodian simply not to respond, so they are worth catching
        // before the request goes out.

        if containsAny(lowered, of: ["correspondence", "email", "e-mail", "letters", "communications",
                                     "text message", "texts", "social media"]) {
            let missingDate = !containsYear(body)
            issues.append(ValidationIssue(
                severity: missingDate ? .warning : .info,
                message: "Correspondence requests must satisfy the 2024 specificity rule.",
                suggestion: "Identify a specific job title or accounts to be searched, a specific subject matter, and a reasonable time period (N.J.S.A. 47:1A-5(g)). Without all three the custodian doesn't have to complete the request."
            ))
        }

        // The rule covers security-system footage of public buildings and
        // grounds; body-worn camera recordings have their own statute.
        let isBodyCamera = containsAny(lowered, of: ["bodycam", "body cam", "body-worn", "body worn"])
        if !isBodyCamera, containsAny(lowered, of: ["footage", "video", "camera", "cctv", "surveillance recording"]) {
            issues.append(ValidationIssue(
                severity: containsYear(body) ? .info : .warning,
                message: "Security-footage requests must identify a specific incident or time window.",
                suggestion: "Cite the specific incident, or give a specific date and a limited time period at a particular building or grounds (N.J.S.A. 47:1A-1.1). Open-ended footage requests may be denied outright."
            ))
        }

        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request would go out anonymously.",
                suggestion: "Under the 2024 amendments anonymous requesters cannot appeal a denial — to the GRC or in court. Add your name in Settings → Requester if you may need to appeal."
            ))
        }

        return issues
    }

    private func containsYear(_ text: String) -> Bool {
        text.ranges(of: /(19|20)\d{2}/).isEmpty == false
    }

    private func containsAny(_ haystack: String, of needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}
