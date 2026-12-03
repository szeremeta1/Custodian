//
//  RhodeIslandAPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Rhode Island Access to Public Records Act provider — R.I. Gen. Laws
//  §§ 38-2-1 to 38-2-17. Research brief with sources:
//  Docs/Jurisdictions/RI.md.
//

import Foundation

nonisolated struct RhodeIslandAPRA: PublicRecordsLaw {
    static let lawID = "us-ri-apra"

    var id: String { Self.lawID }
    var displayName: String { "Rhode Island APRA" }
    var statuteName: String { "Rhode Island Access to Public Records Act" }
    var citation: String { "R.I. Gen. Laws § 38-2-1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-RI", name: "Rhode Island", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "APRA",
            requestNoun: "APRA Request",
            custodianTitle: "Public Records Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Chief Administrative Officer",
                "Attorney General",
                "Superior Court",
            ]
        )
    }

    /// "Within ten (10) business days after receiving a request" —
    /// § 38-2-3(e). Silence is a deemed denial (§ 38-2-7(b)).
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.rhodeIsland }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson, .fax] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ri-cao",
                name: "Chief Administrative Officer",
                summary: "Petition the head of the public body to review the denial (§ 38-2-8(a)); decided within 10 business days.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. Whether this step is required before the Attorney General or court is unsettled; the statute reads as optional."
            ),
            AppealVenue(
                id: "ri-attorney-general",
                name: "Attorney General (Open Government Unit)",
                summary: "Complaint to the Attorney General, who investigates and may sue for injunctive or declaratory relief (§ 38-2-8(b)).",
                filingWindow: nil,
                practiceNote: "No statutory filing or decision deadline. Email opengovernment@riag.ri.gov."
            ),
            AppealVenue(
                id: "ri-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Suit in the county where the record is kept (§§ 38-2-8(b), 38-2-9); prevailing requesters recover fees and fines up to $2,000 are possible.",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline; act promptly."
            ),
        ]
    }

    /// § 38-2-3(e): for good cause, "up to an additional twenty (20)
    /// business days", explained in writing within the first ten.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "ri-good-cause",
                name: "Good cause (voluminous, backlog, difficult search)",
                totalBusinessDays: 30,
                citation: "R.I. Gen. Laws § 38-2-3(e)",
                note: "Up to 20 more business days. The body must explain the need in writing, particular to your request, within the first 10 business days. Your consent isn't needed.",
                lateNoticeConsequence: "Without a timely extension, silence after 10 business days is a deemed denial and copying and search fees are waived (R.I. Gen. Laws § 38-2-7(b))."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ri-a-privilege", name: "(A)(I)(a) Attorney-client and medical", citation: "R.I. Gen. Laws § 38-2-2(4)(A)(I)(a)"),
            ExemptionDescriptor(id: "ri-a-personnel", name: "(A)(I)(b) Personnel and personal records", citation: "R.I. Gen. Laws § 38-2-2(4)(A)(I)(b)",
                                summary: "Confidential by law or a clearly unwarranted invasion of privacy; salary, title and dates of employment stay public."),
            ExemptionDescriptor(id: "ri-b", name: "(B) Trade secrets and commercial information", citation: "R.I. Gen. Laws § 38-2-2(4)(B)"),
            ExemptionDescriptor(id: "ri-d", name: "(D) Law enforcement records", citation: "R.I. Gen. Laws § 38-2-2(4)(D)",
                                summary: "Only where a listed harm would follow; initial arrest records and adult charges stay public."),
            ExemptionDescriptor(id: "ri-e", name: "(E) Litigation", citation: "R.I. Gen. Laws § 38-2-2(4)(E)",
                                summary: "Records not available to an opposing party in litigation."),
            ExemptionDescriptor(id: "ri-f", name: "(F) Security plans", citation: "R.I. Gen. Laws § 38-2-2(4)(F)"),
            ExemptionDescriptor(id: "ri-h", name: "(H) Collective bargaining strategy", citation: "R.I. Gen. Laws § 38-2-2(4)(H)"),
            ExemptionDescriptor(id: "ri-k", name: "(K) Preliminary drafts and working papers", citation: "R.I. Gen. Laws § 38-2-2(4)(K)"),
            ExemptionDescriptor(id: "ri-m", name: "(M) Elected officials' correspondence", citation: "R.I. Gen. Laws § 38-2-2(4)(M)"),
            ExemptionDescriptor(id: "ri-n", name: "(N) Appraisals and feasibility estimates", citation: "R.I. Gen. Laws § 38-2-2(4)(N)"),
            ExemptionDescriptor(id: "ri-o", name: "(O) Tax returns", citation: "R.I. Gen. Laws § 38-2-2(4)(O)"),
            ExemptionDescriptor(id: "ri-p", name: "(P) Non-criminal investigatory records", citation: "R.I. Gen. Laws § 38-2-2(4)(P)"),
            ExemptionDescriptor(id: "ri-s", name: "(S) Confidential under other law", citation: "R.I. Gen. Laws § 38-2-2(4)(S)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ri-statute", title: "R.I. Gen. Laws ch. 38-2",
                        link: "https://webserver.rilegislature.gov/Statutes/TITLE38/38-2/INDEX.htm", kind: .statute),
            LawResource(id: "ri-sos-guide", title: "Accessing public records (Secretary of State)",
                        link: "https://sos.ri.gov/divisions/open-government-center/accessing-public-records", kind: .guidance,
                        summary: "Links to each state agency's APRA form or portal."),
            LawResource(id: "ri-ag-open-government", title: "Attorney General: Open Government Unit",
                        link: "https://riag.ri.gov/what-we-do/civil-division/government-litigation/open-government", kind: .appealBody),
            LawResource(id: "ri-transparency-portal", title: "Transparency portal APRA requests (DOA)",
                        link: "https://www.transparency.ri.gov/apra/", kind: .portal),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A denial, or no response within 10 business days (a deemed denial), \
        can be taken to the head of the public body for review within 10 \
        business days, to the Attorney General's Open Government Unit, or to \
        Superior Court. None has a statutory filing deadline.
        """
    }

    var practiceNotes: [String] {
        [
            "Mark the request “APRA request” and send it to the body's designated public records officer under its posted procedures (§ 38-2-3(d)).",
            "If records come late, copying and search fees are waived unless the body is waiting on a payment it properly charged (§ 38-2-7(b)).",
            "A denial must be written with specific reasons; reasons it leaves out are waived (§ 38-2-7(a)).",
            "No reason or personal information may be required, and no particular form (§ 38-2-3(d), (j)). The first hour of search is free; copies are at most 15¢ a page.",
            "Saturday and Sunday holidays both move to the following Monday for Rhode Island state offices.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        NortheastLawChecks.commonIssues(
            draft, officialTitle: "public records officer", describeStandard: "clearly identify"
        )
    }
}
