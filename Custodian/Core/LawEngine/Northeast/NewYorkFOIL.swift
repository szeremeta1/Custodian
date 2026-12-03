//
//  NewYorkFOIL.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  New York Freedom of Information Law provider — Public Officers Law
//  Article 6, §§ 84–90, and 21 NYCRR Part 1401. Research brief with
//  sources: Docs/Jurisdictions/NY.md.
//

import Foundation

nonisolated struct NewYorkFOIL: PublicRecordsLaw {
    static let lawID = "us-ny-foil"

    var id: String { Self.lawID }
    var displayName: String { "New York FOIL" }
    var statuteName: String { "New York Freedom of Information Law" }
    var citation: String { "N.Y. Pub. Off. Law § 84 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-NY", name: "New York", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOIL",
            requestNoun: "FOIL Request",
            custodianTitle: "Records Access Officer",
            denialTerm: "Denial",
            appealVenues: [
                "FOIL Appeals Officer",
                "Supreme Court (Article 78)",
            ]
        )
    }

    /// "Within five business days of the receipt of a written request …
    /// shall make such record available …, deny such request in writing or
    /// furnish a written acknowledgement" — § 89(3)(a). Missing it is a
    /// denial (§ 89(4)(a)).
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.newYork }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ny-agency-appeal",
                name: "FOIL Appeals Officer",
                summary: "Written appeal to the head, chief executive or governing body of the agency, or its designee (§ 89(4)(a)). Decided within 10 business days; the Records Access Officer can't hear it.",
                filingWindow: .calendarDays(30),
                practiceNote: "Within 30 days of the denial, or of the missed deadline for a constructive denial. Required before going to court. The Committee on Open Government gets a copy but only gives advisory opinions."
            ),
            AppealVenue(
                id: "ny-article-78",
                name: "Supreme Court (Article 78)",
                isCourt: true,
                summary: "Review of the appeal determination (§ 89(4)(b)). The agency bears the burden of proof, and fees may be awarded when it missed a deadline or had no reasonable basis to deny (§ 89(4)(c)).",
                filingWindow: nil,
                practiceNote: "Within 4 months after the appeal determination becomes final (CPLR 217(1)) — counted from that determination, not from the original denial."
            ),
        ]
    }

    /// 21 NYCRR 1401.5: the acknowledgment's approximate date may be at most
    /// 20 business days after the acknowledgment. § 89(3)(a) then allows a
    /// written "date certain" with no cap, which is recorded as a custom date.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ny-acknowledgment",
                name: "Acknowledgment with an approximate date",
                window: .businessDays(20),
                anchor: .notice,
                citation: "Pub. Off. Law § 89(3)(a); 21 NYCRR 1401.5",
                note: "The day-5 acknowledgment may set a reasonable date up to 20 business days after the acknowledgment. Beyond that the agency must give a reason and a date certain in writing; missing either date is a constructive denial you can appeal.",
                lateNoticeConsequence: "Without a timely acknowledgment the request was constructively denied after five business days (Pub. Off. Law § 89(4)(a))."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ny-2a", name: "(a) Exempt by statute", citation: "Pub. Off. Law § 87(2)(a)"),
            ExemptionDescriptor(id: "ny-2b", name: "(b) Unwarranted invasion of privacy", citation: "Pub. Off. Law § 87(2)(b)",
                                summary: "Examples are listed in § 89(2)(b)."),
            ExemptionDescriptor(id: "ny-2c", name: "(c) Contract awards and collective bargaining", citation: "Pub. Off. Law § 87(2)(c)",
                                summary: "Would impair present or imminent contract awards or negotiations."),
            ExemptionDescriptor(id: "ny-2d", name: "(d) Trade secrets and competitive injury", citation: "Pub. Off. Law § 87(2)(d)"),
            ExemptionDescriptor(id: "ny-2e", name: "(e) Law enforcement", citation: "Pub. Off. Law § 87(2)(e)",
                                summary: "Only where disclosure would interfere with an investigation, deny a fair trial, identify a confidential source or reveal non-routine techniques."),
            ExemptionDescriptor(id: "ny-2f", name: "(f) Endanger life or safety", citation: "Pub. Off. Law § 87(2)(f)"),
            ExemptionDescriptor(id: "ny-2g", name: "(g) Inter- and intra-agency materials", citation: "Pub. Off. Law § 87(2)(g)",
                                summary: "Except statistical or factual tabulations, staff instructions affecting the public, final policy or determinations, and external audits."),
            ExemptionDescriptor(id: "ny-2h", name: "(h) Examination questions", citation: "Pub. Off. Law § 87(2)(h)"),
            ExemptionDescriptor(id: "ny-2i", name: "(i) IT security", citation: "Pub. Off. Law § 87(2)(i)"),
            ExemptionDescriptor(id: "ny-2j-traffic", name: "(j)–(x) Traffic-enforcement camera images", citation: "Pub. Off. Law § 87(2)(j)–(x)",
                                summary: "Red-light, bus-lane, speed and similar camera programs, plus E-ZPass data; many paragraphs have sunset dates."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ny-statute", title: "Public Officers Law § 89",
                        link: "https://www.nysenate.gov/legislation/laws/PBO/89", kind: .statute),
            LawResource(id: "ny-open-foil", title: "Open FOIL NY (state agencies)",
                        link: "https://www.ny.gov/foil-ny", kind: .portal,
                        summary: "Agencies are moving to GovQA; once moved they leave Open FOIL and take requests on their own page."),
            LawResource(id: "ny-open-foil-resources", title: "Open FOIL NY resource center (Records Access Officers)",
                        link: "https://www.ny.gov/open-foil-ny/open-foil-ny-resource-center", kind: .guidance),
            LawResource(id: "ny-nyc-openrecords", title: "NYC OpenRecords (city agencies)",
                        link: "https://a860-openrecords.nyc.gov/", kind: .portal),
            LawResource(id: "ny-coog", title: "Committee on Open Government",
                        link: "https://opengovernment.ny.gov/", kind: .guidance,
                        summary: "Advisory opinions, the model regulations and FAQs."),
            LawResource(id: "ny-sample-letters", title: "Sample request letters",
                        link: "https://opengovernment.ny.gov/sample-letters", kind: .form),
            LawResource(id: "ny-sample-appeal", title: "Sample appeal letter",
                        link: "https://opengovernment.ny.gov/appeal-written-denial-sample-letter", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Appeal a denial, or a missed deadline, in writing to the agency head \
        or its appeals officer within 30 days; the agency must answer within \
        10 business days. After that, an Article 78 proceeding must start \
        within 4 months of the appeal determination.
        """
    }

    var practiceNotes: [String] {
        [
            "Email the agency's Records Access Officer; agencies with the means must accept and answer by email (§ 89(3)(b)). Email sent after hours counts as received the next business day.",
            "Track three dates: the 5-business-day response, the acknowledged approximate date (at most 20 business days later), then any date certain. Missing any of them is a constructive denial.",
            "Inspection is free, and there's no fee for electronic copies unless they take at least two hours of staff time; search time is never chargeable (§ 87(1)(c)).",
            "No reason for the request is needed, except a non-solicitation certification for lists of names and addresses (§ 89(3)(a)).",
            "Saturday holidays aren't moved in New York. Lincoln's Birthday and Election Day count as holidays here even though many offices stay open.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = NortheastLawChecks.commonIssues(
            draft, officialTitle: "Records Access Officer", describeStandard: "reasonably describe"
        )
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "The five-day clock starts only with a written request.",
                suggestion: "Hand in a written request, or follow up by email (Pub. Off. Law § 89(3)(a))."
            ))
        }
        return issues
    }
}
