//
//  KansasKORA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Kansas Open Records Act — K.S.A. 45-215 et seq. Research, sources and
//  verification dates: Docs/Jurisdictions/KS.md.
//

import Foundation

nonisolated struct KansasKORA: PublicRecordsLaw {
    static let lawID = "us-ks-kora"

    var id: String { Self.lawID }
    var displayName: String { "Kansas KORA" }
    var statuteName: String { "Kansas Open Records Act" }
    var citation: String { "K.S.A. 45-215 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-KS", name: "Kansas", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "KORA",
            requestNoun: "KORA Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial",
            appealVenues: [
                "Attorney General",
                "County or District Attorney",
                "District Court",
            ]
        )
    }

    /// K.S.A. 45-218(d): a request "shall be acted upon as soon as
    /// possible, but not later than the end of the third business day
    /// following the date that the request is received." Acting on it can
    /// mean explaining the delay and naming the earliest date the records
    /// will be ready, not necessarily producing them.
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.kansas }

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ks-kora-agency-form",
                name: "Agency KORA Request Form",
                summary: "Agencies may require a written request but may not require any particular form (K.S.A. 45-220(b)).",
                isRequired: false
            ),
            FormDescriptor(
                id: "ks-kora-commercial-certification",
                name: "Names and Addresses Certification",
                summary: "Agencies may require a written certification that names and addresses won’t be used to sell or offer goods or services (K.S.A. 45-220(c)(2), 45-230).",
                isRequired: false
            ),
            FormDescriptor(
                id: "ks-ag-kora-complaint",
                name: "Attorney General KORA Complaint",
                summary: "The Attorney General’s complaint form, attested under penalty of perjury.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ks-ag-complaint",
                name: "Attorney General complaint",
                summary: "A sworn complaint to the Attorney General, who can investigate, enter consent orders and impose civil penalties (K.S.A. 45-251). KORA has no administrative appeal within the agency.",
                filingWindow: nil,
                practiceNote: "No filing deadline is set by statute. The AG says investigations take weeks to months."
            ),
            AppealVenue(
                id: "ks-county-attorney",
                name: "County or District Attorney",
                summary: "A complaint to the county or district attorney, who may investigate with subpoena power (K.S.A. 45-228).",
                filingWindow: nil
            ),
            AppealVenue(
                id: "ks-district-court",
                name: "District Court",
                isCourt: true,
                summary: "An action to enforce KORA in the district court of the county where the records are (K.S.A. 45-222). Attorney fees are awarded if the denial was not in good faith and lacked a reasonable basis.",
                filingWindow: nil,
                practiceNote: "KORA sets no limitations period; a general statute of limitations may apply, so don’t sit on a denial."
            ),
        ]
    }

    var appealGuidance: String {
        """
        KORA has no appeal within the agency. Ask the custodian for a written \
        statement of the grounds for denial (K.S.A. 45-218(d)), then file a \
        sworn complaint with the Attorney General or the county or district \
        attorney, or sue in the district court of the county where the records \
        are located (K.S.A. 45-222).
        """
    }

    var practiceNotes: [String] {
        [
            "The third-business-day deadline is to act on the request: if records aren’t produced, the custodian must give a detailed explanation of the delay and the earliest date they’ll be available.",
            "KORA business days skip every holiday designated by Congress, the legislature or the governor, so Presidents Day and Columbus Day don’t count even though state offices are open.",
            "If staff time will exceed five hours or $200, the agency will contact you about reducing the cost. Answer within three business days or the request is treated as withdrawn (K.S.A. 45-219(e)).",
            "Fees are capped at actual cost and there’s no fee waiver. Ask for an itemized statement of costs (K.S.A. 45-219(c)(4)).",
            "Criminal investigation records are presumptively closed (K.S.A. 45-221(a)(10)); people recorded on body or dash cameras have a separate 20-day viewing right (K.S.A. 45-254).",
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ks-kora-a1", name: "Closed by other law", citation: "K.S.A. 45-221(a)(1)",
                                summary: "Records whose disclosure is prohibited or restricted by federal law, state statute or rule."),
            ExemptionDescriptor(id: "ks-kora-a2", name: "Privileged", citation: "K.S.A. 45-221(a)(2)",
                                summary: "Records privileged under the rules of evidence, such as attorney-client communications."),
            ExemptionDescriptor(id: "ks-kora-a3", name: "Medical records", citation: "K.S.A. 45-221(a)(3)",
                                summary: "Medical, psychiatric or treatment records of identifiable patients."),
            ExemptionDescriptor(id: "ks-kora-a4", name: "Personnel records", citation: "K.S.A. 45-221(a)(4)",
                                summary: "Personnel records and performance ratings; names, positions, salaries and length of service stay open."),
            ExemptionDescriptor(id: "ks-kora-a10", name: "Criminal investigation records", citation: "K.S.A. 45-221(a)(10)",
                                summary: "Closed unless a district court orders release under the statute’s criteria."),
            ExemptionDescriptor(id: "ks-kora-a12", name: "Emergency or security information", citation: "K.S.A. 45-221(a)(12)",
                                summary: "Emergency and security procedures and plans, including cybersecurity."),
            ExemptionDescriptor(id: "ks-kora-a14", name: "Correspondence with private individuals", citation: "K.S.A. 45-221(a)(14)",
                                summary: "Correspondence between an agency and a private individual, with exceptions."),
            ExemptionDescriptor(id: "ks-kora-a20", name: "Drafts and opinion memoranda", citation: "K.S.A. 45-221(a)(20)",
                                summary: "Notes, preliminary drafts and memoranda expressing opinions or proposing policy, unless publicly cited."),
            ExemptionDescriptor(id: "ks-kora-a25", name: "Attorney work product", citation: "K.S.A. 45-221(a)(25)",
                                summary: "Attorney work product."),
            ExemptionDescriptor(id: "ks-kora-a30", name: "Personal privacy", citation: "K.S.A. 45-221(a)(30)",
                                summary: "Disclosure would be a clearly unwarranted invasion of personal privacy."),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "records custodian")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "KORA") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()

        if MidwestLawChecks.isAnonymous(draft) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "This request would go out without your name.",
                suggestion: "Agencies may require proof of identity and your name and address (K.S.A. 45-220(b)). Add your name in Settings → Requester."
            ))
        }

        if MidwestLawChecks.containsAny(lowered, of: ["list of names", "names and addresses", "mailing list", "addresses of"]) {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Requests for names and addresses may need a certification.",
                suggestion: "K.S.A. 45-230 bars using lists of names and addresses from public records to sell or offer goods or services. Expect to certify you won’t (K.S.A. 45-220(c)(2))."
            ))
        }

        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "This request is marked for commercial use.",
                suggestion: "Using names and addresses from public records for solicitation is prohibited (K.S.A. 45-230), with a civil penalty of up to $500 per violation."
            ))
        }

        if MidwestLawChecks.containsAny(lowered, of: ["criminal history", "rap sheet"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Criminal history records go to the agency that created them.",
                suggestion: "For records in the KBI’s central repository, KORA directs requests to the originating agency (K.S.A. 45-220(g))."
            ))
        }

        return issues
    }
}
