//
//  VermontPRA.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Vermont Public Records Act provider — 1 V.S.A. §§ 315–320. Research
//  brief with sources: Docs/Jurisdictions/VT.md.
//

import Foundation

nonisolated struct VermontPRA: PublicRecordsLaw {
    static let lawID = "us-vt-pra"

    var id: String { Self.lawID }
    var displayName: String { "Vermont Public Records Act" }
    var citation: String { "1 V.S.A. § 315 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-VT", name: "Vermont", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PRA",
            requestNoun: "Public Records Request",
            custodianTitle: "Custodian",
            denialTerm: "Denial",
            appealVenues: [
                "Head of the agency",
                "Superior Court",
            ]
        )
    }

    /// "Promptly" means "not more than three business days" from receipt
    /// (§ 318(a)(1)); a business day is a day the agency is open
    /// (§ 317(a)(1)). Silence is a deemed denial (§ 318(a)(2)).
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { RuleBasedHolidayProvider.vermont }

    var submissionMethods: [SubmissionMethod] { [.email, .portal, .mail, .inPerson] }

    var forms: [FormDescriptor] { [] }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "vt-agency-head",
                name: "Head of the agency",
                summary: "Administrative appeal of a denial (§ 318(c)). Decided in writing within 5 business days; silence is a deemed denial.",
                filingWindow: nil,
                practiceNote: "No filing deadline. Can be filed the day after a missed three-day deadline."
            ),
            AppealVenue(
                id: "vt-superior-court",
                name: "Superior Court",
                isCourt: true,
                summary: "De novo review in the Civil Division (§ 319); the agency bears the burden and must pay fees if you substantially prevail.",
                filingWindow: nil,
                practiceNote: "No filing deadline in § 319. Whether the agency-head appeal must come first is unsettled."
            ),
        ]
    }

    /// § 318(b)(5): in unusual circumstances, written notice may set a date
    /// "not more than ten business days from receipt of the request".
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "vt-unusual",
                name: "Unusual circumstances",
                totalBusinessDays: 10,
                citation: "1 V.S.A. § 318(b)(5)",
                note: "Records at other field facilities, voluminous requests, or consultation with another agency or the Attorney General. Written notice with the reason and a date no more than 10 business days after receipt.",
                lateNoticeConsequence: "Without a timely notice the request was deemed denied after three business days (1 V.S.A. § 318(a)(2))."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "vt-c1", name: "(1) Confidential by law", citation: "1 V.S.A. § 317(c)(1)"),
            ExemptionDescriptor(id: "vt-c4", name: "(4) Privileged", citation: "1 V.S.A. § 317(c)(4)"),
            ExemptionDescriptor(id: "vt-c5", name: "(5) Criminal investigation records", citation: "1 V.S.A. § 317(c)(5)",
                                summary: "Only where a listed harm would follow; arrest and charge records stay public."),
            ExemptionDescriptor(id: "vt-c6", name: "(6) Tax returns", citation: "1 V.S.A. § 317(c)(6)"),
            ExemptionDescriptor(id: "vt-c7", name: "(7) Personnel, finance and medical", citation: "1 V.S.A. § 317(c)(7)",
                                summary: "Salaries and benefits of public employees are not exempt (§ 317(b))."),
            ExemptionDescriptor(id: "vt-c9", name: "(9) Trade secrets", citation: "1 V.S.A. § 317(c)(9)"),
            ExemptionDescriptor(id: "vt-c11", name: "(11) Student records", citation: "1 V.S.A. § 317(c)(11)"),
            ExemptionDescriptor(id: "vt-c14", name: "(14) Litigation", citation: "1 V.S.A. § 317(c)(14)"),
            ExemptionDescriptor(id: "vt-c15", name: "(15) Contract negotiations", citation: "1 V.S.A. § 317(c)(15)"),
            ExemptionDescriptor(id: "vt-c17", name: "(17) Preliminary interdepartmental communications", citation: "1 V.S.A. § 317(c)(17)"),
            ExemptionDescriptor(id: "vt-c25", name: "(25) Passwords and security procedures", citation: "1 V.S.A. § 317(c)(25)"),
            ExemptionDescriptor(id: "vt-c32", name: "(32) Building security plans", citation: "1 V.S.A. § 317(c)(32)"),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "vt-statute", title: "1 V.S.A. chapter 5, subchapter 3",
                        link: "https://legislature.vermont.gov/statutes/fullchapter/01/005", kind: .statute),
            LawResource(id: "vt-sos-procedure", title: "Secretary of State: request procedure",
                        link: "https://sos.vermont.gov/vsara/learn/public-records-act/procedure", kind: .guidance),
            LawResource(id: "vt-records-officers", title: "State records officers",
                        link: "https://outside.vermont.gov/dept/sos/VSARA/Manage/Governance/VSARA_StateRecordsOfficerList_Current.pdf", kind: .guidance),
            LawResource(id: "vt-statewide-database", title: "Statewide public records request database",
                        link: "https://spotlight.vermont.gov/contact-us/public-records-requests-statewide-database", kind: .portal),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        A denial, or no answer within three business days (a deemed denial), \
        can be appealed to the head of the agency, who must decide in writing \
        within five business days. After that, apply to Superior Court; fees \
        are mandatory if you substantially prevail.
        """
    }

    var practiceNotes: [String] {
        [
            "Vermont's clock is short: three business days to produce or certify in writing why not, and silence is a deemed denial (§ 318(a)).",
            "A record in active use or in storage must be available within one calendar week (§ 318(b)(1)).",
            "A denial must name the records withheld, the statutory basis, the reasons and facts, the people responsible and your right to appeal to the agency head.",
            "Juneteenth and Indigenous Peoples' Day are legal holidays, but most state offices stay open, so they still count as business days.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        NortheastLawChecks.commonIssues(
            draft, officialTitle: "custodian or records officer", describeStandard: "reasonably describe"
        )
    }
}
