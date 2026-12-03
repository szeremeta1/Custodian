//
//  AlaskaPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Alaska Public Records Act — AS 40.25.100–.295, with the executive
//  branch's procedures in 2 AAC 96. The statute itself sets no deadline;
//  the 10-working-day clock comes from 2 AAC 96 and binds only
//  executive-branch agencies, so Alaska is registered twice: executive
//  agencies, and every other public agency (municipalities, the
//  Legislature, courts, the University). Research: Docs/Jurisdictions/AK.md.
//

import Foundation

nonisolated struct AlaskaPRA: PublicRecordsLaw {
    enum Agency: Sendable {
        case executive
        case other
    }

    static let executiveLawID = "us-ak-apra"
    static let otherLawID = "us-ak-apra-other"

    let agency: Agency

    static let executiveAgencies = AlaskaPRA(agency: .executive)
    static let otherAgencies = AlaskaPRA(agency: .other)

    var id: String {
        switch agency {
        case .executive: Self.executiveLawID
        case .other: Self.otherLawID
        }
    }

    var displayName: String {
        switch agency {
        case .executive: "Alaska Public Records Act (state agencies)"
        case .other: "Alaska Public Records Act (local and other agencies)"
        }
    }

    var statuteName: String { "Alaska Public Records Act" }

    var citation: String {
        switch agency {
        case .executive: "AS 40.25.100–.295; 2 AAC 96"
        case .other: "AS 40.25.100–.295"
        }
    }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-AK", name: "Alaska", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "APRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Public Records Custodian",
            denialTerm: "Denial",
            appealVenues: agency == .executive ? ["Agency head", "Superior Court"] : ["Superior Court"]
        )
    }

    /// Executive agencies: 10 working days, the day of receipt excluded
    /// (2 AAC 96.325(a)); silence is a deemed denial (96.325(f)). Other
    /// agencies follow their own procedures.
    var responsePeriod: ResponsePeriod {
        switch agency {
        case .executive: .businessDays(10)
        case .other: .noFixedDeadline
        }
    }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.alaska }

    var submissionMethods: [SubmissionMethod] { [.email, .mail, .inPerson, .portal] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        let court = AppealVenue(
            id: "ak-injunction",
            name: "Superior Court (injunction)",
            isCourt: true,
            summary: "Suit to compel disclosure at any time, without exhausting an agency appeal (AS 40.25.125).",
            filingWindow: nil
        )
        switch agency {
        case .executive:
            return [
                AppealVenue(
                    id: "ak-agency-head",
                    name: "Agency head",
                    summary: "Administrative appeal of a denial or deemed denial (2 AAC 96.340). Mail or hand-deliver it.",
                    filingWindow: .businessDays(60),
                    practiceNote: "60 working days from the denial or the end of the response period. The decision is due 10 working days after the record closes, extendable to 30."
                ),
                AppealVenue(
                    id: "ak-superior-court-appeal",
                    name: "Superior Court (appeal)",
                    isCourt: true,
                    summary: "Appeal of the agency head's final decision (AS 40.25.124; App. R. 602(a)(2)).",
                    filingWindow: .calendarDays(30),
                    practiceNote: "30 days from the day the final decision was mailed or distributed."
                ),
                court,
            ]
        case .other:
            return [court]
        }
    }

    var appealGuidance: String {
        switch agency {
        case .executive:
            "Appeal a denial, or no answer within 10 working days, to the head of the agency within 60 working days, by mail or hand delivery. Appeal the final decision to superior court within 30 days. You can also sue for an injunction at any time without appealing first."
        case .other:
            "Municipalities, the Legislature, the courts and the University set their own procedures; check the body's rules for an internal appeal. You can sue in superior court for an injunction at any time."
        }
    }

    var practiceNotes: [String] {
        [
            "Executive agencies answer in 10 working days, extendable once by 10 more with notice inside the first 10 (2 AAC 96.325).",
            "Email requests and database queries usually go on the electronic-services track (AS 40.25.115), which only requires a notice at 10 working days, not production.",
            "Put the request in writing; oral requests are deemed denied after 5 working days (2 AAC 96.310).",
            "Don't state a purpose; agencies may not require one (2 AAC 96.220).",
            "If you're in litigation with the agency and the records are relevant, APRA doesn't apply; use discovery (AS 40.25.122).",
            "Fee waivers need a certification of public benefit, and at most $500 is waived per 12 months across agencies (2 AAC 96.370).",
        ]
    }

    var extensionTiers: [ExtensionTier] {
        switch agency {
        case .executive:
            [
                ExtensionTier(
                    id: "ak-agency-ten",
                    name: "Agency extension",
                    window: .businessDays(10),
                    anchor: .originalDeadline,
                    citation: "2 AAC 96.325(d)",
                    note: "Ten more working days on one of five listed grounds. The notice must arrive within the original 10, with reasons and a date.",
                    lateNoticeConsequence: "A late notice doesn't extend the deadline; the request is deemed denied (2 AAC 96.325(f))."
                ),
            ]
        case .other:
            []
        }
    }

    /// The executive clock stops while the agency waits for a clearer
    /// description or for fee arrangements (2 AAC 96.315(b), 96.325(c)).
    var tollingRules: [TollingRule] {
        guard agency == .executive else { return [] }
        return [
            TollingRule(id: "ak-clarification", name: "Waiting for a clearer description", citation: "2 AAC 96.315(b)", note: "The clock restarts once the request describes the records sufficiently."),
            TollingRule(id: "ak-fee-payment", name: "Waiting for fee payment arrangements", citation: "2 AAC 96.325(c)"),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ak-apra-other-law", name: "Confidential under other law", citation: "AS 40.25.120(a)(4)"),
            ExemptionDescriptor(id: "ak-apra-deliberative", name: "Deliberative process privilege", citation: "AS 40.25.120(a)(4)"),
            ExemptionDescriptor(id: "ak-apra-attorney-client", name: "Attorney-client privilege and work product", citation: "AS 40.25.120(a)(4)"),
            ExemptionDescriptor(id: "ak-apra-law-enforcement", name: "Law enforcement records", citation: "AS 40.25.120(a)(6)", summary: "Only for the seven listed harms."),
            ExemptionDescriptor(id: "ak-apra-medical", name: "Medical and public health records", citation: "AS 40.25.120(a)(3)"),
            ExemptionDescriptor(id: "ak-apra-juvenile", name: "Juvenile records", citation: "AS 40.25.120(a)(2)"),
            ExemptionDescriptor(id: "ak-apra-vital-adoption", name: "Vital statistics and adoption", citation: "AS 40.25.120(a)(1)"),
            ExemptionDescriptor(id: "ak-apra-ferpa", name: "Education records", citation: "AS 40.25.120(a)(5)"),
            ExemptionDescriptor(id: "ak-apra-security", name: "Security plans and infrastructure", citation: "AS 40.25.120(a)(10)"),
            ExemptionDescriptor(id: "ak-apra-personnel", name: "State personnel records", citation: "AS 39.25.080", summary: "Name, title, positions, dates and pay stay public."),
            ExemptionDescriptor(id: "ak-apra-tax", name: "Taxpayer information", citation: "AS 40.25.100(a)"),
            ExemptionDescriptor(id: "ak-apra-library", name: "Library patron records", citation: "AS 40.25.140"),
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = WesternLawChecks.basics(
            draft,
            custodianTitle: terminology.custodianTitle,
            describeRule: "Describe the records in enough detail to locate them (2 AAC 96.315(a))."
        )
        issues += WesternLawChecks.dateRangeAdvisory(draft)
        return issues
    }
}
