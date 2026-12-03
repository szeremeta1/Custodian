//
//  MaineFOAA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Maine Freedom of Access Act provider — 1 M.R.S. §§ 400–414. Research
//  brief with sources: Docs/Jurisdictions/ME.md.
//

import Foundation

nonisolated struct MaineFOAA: PublicRecordsLaw {
    static let lawID = "us-me-foaa"

    var id: String { Self.lawID }
    var displayName: String { "Maine FOAA" }
    var statuteName: String { "Maine Freedom of Access Act" }
    var citation: String { "1 M.R.S. § 400 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-ME", name: "Maine", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "FOAA",
            requestNoun: "FOAA Request",
            custodianTitle: "Public Access Officer",
            denialTerm: "Denial",
            appealVenues: [
                "Superior Court",
                "Public Access Ombudsman",
            ]
        )
    }

    /// The only fixed statutory clock: within 5 working days the agency
    /// must acknowledge the request with a good-faith estimate of time and
    /// cost (§ 408-A(3)), or send a written denial (§ 408-A(4)). Records
    /// themselves are due "within a reasonable time" — no fixed date.
    var responsePeriod: ResponsePeriod { .businessDays(5) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.maine }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .inPerson, .portal, .fax] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "me-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "Appeal of a refusal, denial or failure to allow inspection (§ 409(1)). The agency must file a statement of position within 14 days; fees are awarded only for bad faith.",
                filingWindow: .calendarDays(30),
                practiceNote: "Within 30 calendar days of receiving the written denial. Where there was never a written denial the statute gives no start date, so file promptly. Contacting the Ombudsman does not stop this clock."
            ),
            AppealVenue(
                id: "me-ombudsman",
                name: "Public Access Ombudsman",
                summary: "Free help resolving complaints, in the Attorney General's office (5 M.R.S. § 200-I). Recommendations are not binding.",
                filingWindow: nil,
                practiceNote: "No filing deadline, but the 30-day court deadline keeps running."
            ),
        ]
    }

    /// FOAA has no statutory extension track: after the acknowledgment the
    /// agency works to its own good-faith estimate. Record that estimate
    /// as a custom extension date.
    var extensionTiers: [ExtensionTier] { [] }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "me-3a", name: "(A) Confidential by statute", citation: "1 M.R.S. § 402(3)(A)",
                                summary: "The gateway for other statutes, such as state and municipal personnel records (5 M.R.S. § 7070; 30-A M.R.S. § 2702) and criminal intelligence and investigative records (16 M.R.S. § 804 et seq.)."),
            ExemptionDescriptor(id: "me-3b", name: "(B) Privileged", citation: "1 M.R.S. § 402(3)(B)",
                                summary: "Attorney-client, work product and other privileges recognized by the courts."),
            ExemptionDescriptor(id: "me-3c", name: "(C) Legislative working papers", citation: "1 M.R.S. § 402(3)(C)"),
            ExemptionDescriptor(id: "me-3d", name: "(D) Collective bargaining material", citation: "1 M.R.S. § 402(3)(D)"),
            ExemptionDescriptor(id: "me-3l", name: "(L) Security plans", citation: "1 M.R.S. § 402(3)(L)"),
            ExemptionDescriptor(id: "me-3m", name: "(M) IT security records", citation: "1 M.R.S. § 402(3)(M)"),
            ExemptionDescriptor(id: "me-3n", name: "(N) Social Security numbers", citation: "1 M.R.S. § 402(3)(N)"),
            ExemptionDescriptor(id: "me-3o", name: "(O) Employees' personal contact information", citation: "1 M.R.S. § 402(3)(O)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "me-statute", title: "1 M.R.S. § 408-A",
                        link: "https://legislature.maine.gov/statutes/1/title1sec408-A.html", kind: .statute),
            LawResource(id: "me-foaa-contacts", title: "State agency FOAA contacts",
                        link: "https://www.maine.gov/foaa/contactlist/index.htm", kind: .guidance),
            LawResource(id: "me-ombudsman", title: "Public Access Ombudsman",
                        link: "https://www.maine.gov/foaa/contact.htm", kind: .appealBody),
            LawResource(id: "me-appeal-statute", title: "1 M.R.S. § 409 (appeals)",
                        link: "https://legislature.maine.gov/statutes/1/title1sec409.html", kind: .statute),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A denial, or a failure to allow inspection, can be appealed to \
        Superior Court within 30 calendar days of receiving the written \
        denial. The Public Access Ombudsman can help informally, but that \
        doesn't extend the court deadline.
        """
    }

    var practiceNotes: [String] {
        [
            "The deadline Custodian shows is the 5-working-day acknowledgment: the agency must confirm receipt with a good-faith estimate of time and cost, or deny in writing (§ 408-A(3), (4)). Records are then due within a reasonable time; record the estimate as an extension.",
            "Put the request in writing even though FOAA doesn't require it, so the clock has a provable start.",
            "The first two hours of staff time are free; the agency must tell you before costs pass $50 and may demand prepayment above $100.",
            "Since 2025 an agency that finds a request unduly burdensome must ask Superior Court for protection within 60 days, after at least 10 days' notice (§ 408-A(4-A)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        NortheastLawChecks.commonIssues(
            draft, officialTitle: "public access officer", describeStandard: "reasonably describe"
        )
    }
}
