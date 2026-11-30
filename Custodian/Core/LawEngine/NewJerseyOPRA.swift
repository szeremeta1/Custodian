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

    /// Seven business days after receipt (N.J.S.A. 47:1A-5(i)); the day of
    /// receipt is day zero.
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
                summary: "Most New Jersey agencies adopt their own official request form. Using the agency's form avoids procedural objections, though a records request cannot be denied solely for not using it.",
                isRequired: false
            ),
            FormDescriptor(
                id: "nj-opra-commercial-certification",
                name: "Commercial Use Certification",
                summary: "Certifies whether the records are sought for commercial purposes; required by the 2024 OPRA amendments for certain commercial requests.",
                isRequired: false
            ),
            FormDescriptor(
                id: "nj-opra-conviction-certification",
                name: "Criminal Conviction Certification",
                summary: "Certification under N.J.S.A. 47:1A-2.2 concerning convictions for indictable offenses, required when requesting certain personal-information records.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "nj-grc",
                name: "Government Records Council",
                summary: "Administrative denial-of-access complaint under N.J.S.A. 47:1A-6. No filing fee; no attorney required.",
                filingWindow: nil,
                practiceNote: "The GRC imposes no fixed statutory deadline, but file promptly — delay can weaken the record and the Council may decline stale complaints."
            ),
            AppealVenue(
                id: "nj-superior-court",
                name: "Superior Court of New Jersey",
                summary: "Summary action in the Law Division by verified complaint and order to show cause; prevailing requestors recover attorney's fees.",
                filingWindow: .calendarDays(45),
                practiceNote: "A 45-day limitations period applies (Mason v. City of Hoboken, 196 N.J. 51 (2008)) — calendar the deadline from the date of denial."
            ),
        ]
    }

    /// The 2024 amendments (P.L. 2024, c. 16, effective September 3, 2024)
    /// replaced ad-hoc extensions with statutory tracks. Each requires the
    /// custodian to notify the requester within the ORIGINAL seven
    /// business days — a late or missing notice is a deemed denial.
    static let lateNoticeConsequence = "A late or missing notice is a deemed denial under P.L. 2024, c. 16."

    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "nj-redaction",
                name: "Records require redaction",
                totalBusinessDays: 14,
                citation: "N.J.S.A. 47:1A-5(i), as amended by P.L. 2024, c. 16",
                note: "Applies when responsive records need conversion to another medium or redaction. Notice must arrive within the original seven business days.",
                lateNoticeConsequence: Self.lateNoticeConsequence
            ),
            ExtensionTier(
                id: "nj-storage",
                name: "Records in storage or archived",
                totalBusinessDays: 21,
                citation: "N.J.S.A. 47:1A-5(i), as amended by P.L. 2024, c. 16",
                note: "Applies when responsive records are in storage or archived. Notice must arrive within the original seven business days.",
                lateNoticeConsequence: Self.lateNoticeConsequence
            ),
            ExtensionTier(
                id: "nj-commercial",
                name: "Commercial-purpose request",
                totalBusinessDays: 14,
                citation: "N.J.S.A. 47:1A-5, as amended by P.L. 2024, c. 16",
                note: "Commercial requests run on a fourteen-business-day track; expedited commercial handling may cost up to twice the duplication fee.",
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
                summary: "The Doe v. Poritz balancing factors weigh disclosure against personal privacy."
            ),
            ExemptionDescriptor(
                id: "opra-pii",
                name: "Personal identifying information",
                citation: "N.J.S.A. 47:1A-1.1, as amended by P.L. 2024, c. 16",
                summary: "Expanded by the 2024 amendments to cover birth dates, personal email addresses, and home addresses."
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
                citation: "P.L. 2024, c. 16",
                summary: "Footage requests must identify a specific incident or a specific date and limited time period."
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
                summary: "Personnel records beyond name, title, position, salary, and dates of service."
            ),
            ExemptionDescriptor(
                id: "opra-victim",
                name: "Victims' records",
                citation: "N.J.S.A. 47:1A-1.1",
                summary: "Records concerning victims of crimes, including domestic violence."
            ),
        ]
    }

    var appealGuidance: String {
        """
        A denial of access may be challenged in either of two venues: \
        by filing a denial-of-access complaint with the Government Records \
        Council (no filing fee), or by filing an action in the Superior Court \
        of New Jersey. Court actions are generally subject to a 45-day \
        limitations period, so calendar promptly after any denial.
        """
    }

    var practiceNotes: [String] {
        [
            "Budgets, bills, vouchers, contracts, and salary information are “immediate access” records — though under the 2024 amendments, immediate access no longer applies to records older than 24 months.",
            "The 2024 amendments give custodians statutory extension tracks (14 days for redaction, 21 for storage, 14 for commercial) — but notice must arrive within the original seven business days, or the request is deemed denied.",
            "Special service charges now carry a rebuttable presumption of reasonableness (P.L. 2024, c. 16) — demand a written, itemized estimate before agreeing.",
            "Anonymous requests remain allowed, but anonymous requesters cannot appeal a denial to the GRC or in court.",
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
                suggestion: "Attach a Commercial Use Certification; commercial requests run on a 14-business-day track and expedited handling may cost up to twice the duplication fee (P.L. 2024, c. 16)."
            ))
        }

        // P.L. 2024, c. 16 specificity rules — violations authorize the
        // custodian simply not to respond, so they are worth catching
        // before the request goes out.

        if containsAny(lowered, of: ["correspondence", "email", "e-mail", "letters", "communications"]) {
            let missingDate = !containsYear(body)
            issues.append(ValidationIssue(
                severity: missingDate ? .warning : .info,
                message: "Correspondence requests must satisfy the 2024 specificity rule.",
                suggestion: "Name the specific individuals or job titles, the subject matter, and a discrete, limited time period (P.L. 2024, c. 16). Requests missing any of the three may be denied as improper."
            ))
        }

        if containsAny(lowered, of: ["footage", "video", "camera", "bodycam", "body-worn", "cctv", "surveillance recording"]) {
            issues.append(ValidationIssue(
                severity: containsYear(body) ? .info : .warning,
                message: "Camera-footage requests must identify a specific incident or time window.",
                suggestion: "Cite the specific incident, or give a specific date and a limited time period (P.L. 2024, c. 16). Open-ended footage requests may be denied outright."
            ))
        }

        if draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request would go out anonymously.",
                suggestion: "Under the 2024 amendments anonymous requesters cannot appeal a denial — to the GRC or in court. Add your name in Settings → General if you may need to appeal."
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
