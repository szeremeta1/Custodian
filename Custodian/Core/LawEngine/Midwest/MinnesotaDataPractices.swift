//
//  MinnesotaDataPractices.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Minnesota Government Data Practices Act — Minn. Stat. ch. 13 and Minn.
//  R. ch. 1205. Research, sources and verification dates:
//  Docs/Jurisdictions/MN.md.
//
//  The act has two clocks, so it's registered twice. Requests for public
//  data have no fixed deadline ("appropriate and prompt", 13.03 subd. 2;
//  "within a reasonable time", Minn. R. 1205.0300). A person asking for
//  data about themselves gets 10 business days (13.04 subd. 3). Choosing
//  the variant on the request picks the right clock.
//

import Foundation

nonisolated struct MinnesotaDataPractices: PublicRecordsLaw {
    nonisolated enum Requester: Sendable {
        /// Anyone asking for public government data.
        case publicData
        /// An individual asking for data about themselves.
        case dataSubject
    }

    static let publicDataLawID = "us-mn-mgdpa"
    static let dataSubjectLawID = "us-mn-mgdpa-subject"

    let requester: Requester

    init(_ requester: Requester = .publicData) {
        self.requester = requester
    }

    var id: String {
        switch requester {
        case .publicData: Self.publicDataLawID
        case .dataSubject: Self.dataSubjectLawID
        }
    }

    var displayName: String {
        switch requester {
        case .publicData: "Minnesota Data Practices Act"
        case .dataSubject: "Minnesota Data Practices Act (data about you)"
        }
    }

    var statuteName: String { "Minnesota Government Data Practices Act" }
    var citation: String { "Minn. Stat. ch. 13" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-MN", name: "Minnesota", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "MGDPA",
            requestNoun: "Data Request",
            custodianTitle: "Responsible Authority",
            denialTerm: "Denial",
            appealVenues: [
                "Commissioner of Administration",
                "Office of Administrative Hearings",
                "District Court",
            ]
        )
    }

    /// Public data: no number of days. Data subjects: "within ten days of
    /// the date of the request, excluding Saturdays, Sundays and legal
    /// holidays" (13.04 subd. 3), the first day excluded (645.15).
    var responsePeriod: ResponsePeriod {
        switch requester {
        case .publicData: .noFixedDeadline
        case .dataSubject: .businessDays(10)
        }
    }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.minnesota }

    var submissionMethods: [SubmissionMethod] {
        [.email, .mail, .inPerson, .portal, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "mn-data-request-form",
                name: "Agency Data Request Form",
                summary: "Entities set their own procedures; some ask for a form (Corrections: “Request for Government Data”). They may not require you to identify yourself or give a reason for public data (13.05 subd. 12).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "mn-commissioner-opinion",
                name: "Commissioner of Administration opinion",
                summary: "A free advisory opinion through the Data Practices Office (13.072). The Commissioner declines within five business days or issues an opinion within 50 days. Courts give it deference, and ignoring it exposes the entity to attorney fees.",
                filingWindow: nil,
                practiceNote: "No statutory deadline, but the office won’t take requests whose issues are no longer timely. Contact the Data Practices Office first."
            ),
            AppealVenue(
                id: "mn-oah-complaint",
                name: "Office of Administrative Hearings complaint",
                summary: "A complaint to compel compliance (13.085), with a $1,000 filing fee or bond. Penalty up to $300 and presumptive attorney fees up to $5,000 for a substantially prevailing complainant.",
                filingWindow: .calendarDays(730),
                practiceNote: "Due within two years of the act or failure to act; Custodian counts 730 days, a day early in a leap span. One year after discovery applies if a violation was concealed."
            ),
            AppealVenue(
                id: "mn-district-court",
                name: "District Court",
                isCourt: true,
                summary: "An action to compel compliance, for an injunction, or for damages (13.08). Costs and attorney fees, a civil penalty up to $1,000, and $1,000 to $15,000 per willful violation.",
                filingWindow: nil,
                practiceNote: "Chapter 13 sets no limitations period for these actions."
            ),
        ]
    }

    var appealGuidance: String {
        """
        There’s no appeal within the agency. Ask the responsible authority to \
        certify the denial in writing with its statutory basis (13.03 subd. 3(f)). \
        Then ask the Commissioner of Administration for an advisory opinion \
        (free, decided within 50 days), file a complaint with the Office of \
        Administrative Hearings within two years, or sue in district court.
        """
    }

    var practiceNotes: [String] {
        switch requester {
        case .publicData:
            [
                "There’s no fixed deadline for public data: the entity must respond in an “appropriate and prompt” manner and within a reasonable time. Set a follow-up date by hand.",
                "If the data is about you, use “Minnesota Data Practices Act (data about you)” instead: it has a 10-business-day deadline.",
                "Inspection is free. For 100 or fewer black-and-white letter or legal pages the charge is capped at 25 cents a page (13.03 subd. 3(c)).",
                "Inspect or collect within five business days of being told the data is ready, or the entity may suspend your request (13.03 subd. 3(g)).",
                "Executive-branch offices close the Friday after Thanksgiving but are open on Indigenous Peoples Day.",
            ]
        case .dataSubject:
            [
                "Say plainly that you are the subject of the data: that’s what starts the 10-business-day clock (13.04 subd. 3). There’s no extension.",
                "Inspection is free; copies cost only the actual cost of making and certifying them, with no search charge.",
                "Expect to prove your identity before the entity releases private data about you.",
                "After showing you the data, the entity needn’t show it again for six months unless new data was collected or a dispute is pending.",
            ]
        }
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "mn-13.43", name: "Personnel data", citation: "Minn. Stat. 13.43",
                                summary: "Listed items such as name, salary and job title are public; other personnel data is private."),
            ExemptionDescriptor(id: "mn-13.82", name: "Active criminal investigation", citation: "Minn. Stat. 13.82 subd. 7",
                                summary: "Confidential or protected nonpublic while the investigation is active; arrest, request-for-service and incident data stay public."),
            ExemptionDescriptor(id: "mn-13.825", name: "Body-worn camera data", citation: "Minn. Stat. 13.825",
                                summary: "Private or nonpublic, with public exceptions for firearm discharges and substantial bodily harm."),
            ExemptionDescriptor(id: "mn-13.39", name: "Civil investigative data", citation: "Minn. Stat. 13.39",
                                summary: "Data collected for a pending civil action."),
            ExemptionDescriptor(id: "mn-13.37", name: "Security and trade secret information", citation: "Minn. Stat. 13.37",
                                summary: "Security information and trade secrets, nonpublic or private."),
            ExemptionDescriptor(id: "mn-13.393", name: "Attorney data", citation: "Minn. Stat. 13.393",
                                summary: "Government attorneys’ data governed by privilege and work-product rules."),
            ExemptionDescriptor(id: "mn-13.355", name: "Social Security numbers", citation: "Minn. Stat. 13.355",
                                summary: "Social Security numbers are private data on individuals."),
            ExemptionDescriptor(id: "mn-13.06", name: "Temporary classification", citation: "Minn. Stat. 13.06",
                                summary: "Data classified not public by a temporary classification approved by the Commissioner."),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = MidwestLawChecks.basics(draft, custodianTitle: "responsible authority")
        if let questions = MidwestLawChecks.questionsInsteadOfRecords(draft, statute: "The Data Practices Act") { issues.append(questions) }
        let lowered = draft.bodyText.lowercased()
        let mentionsSelf = MidwestLawChecks.containsAny(lowered, of: ["about me", "my own", "i am the subject", "data subject", "concerning me"])

        switch requester {
        case .publicData:
            if mentionsSelf {
                issues.append(ValidationIssue(
                    severity: .warning,
                    message: "This looks like a request for data about you.",
                    suggestion: "Choose “Minnesota Data Practices Act (data about you)”: data subjects get a 10-business-day deadline (13.04 subd. 3)."
                ))
            }
        case .dataSubject:
            if !mentionsSelf {
                issues.append(ValidationIssue(
                    severity: .warning,
                    message: "The request doesn’t say you are the subject of the data.",
                    suggestion: "State that you’re requesting data about yourself; that’s what triggers the 10-business-day deadline."
                ))
            }
        }

        if MidwestLawChecks.containsAny(lowered, of: ["the reason for this request", "i need this because", "purpose of this request"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "You don’t have to explain why you want public data.",
                suggestion: "Entities can’t require a reason or justification for public data (13.05 subd. 12)."
            ))
        }

        if !MidwestLawChecks.containsAny(lowered, of: ["chapter 13", "ch. 13", "data practices"]) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "The request doesn’t cite the Data Practices Act.",
                suggestion: "Cite Minnesota Statutes chapter 13; some offices, including the Governor’s, ask for it."
            ))
        }

        return issues
    }
}
