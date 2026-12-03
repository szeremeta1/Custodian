//
//  TexasPublicInformationAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Texas Public Information Act — Tex. Gov't Code ch. 552.
//  Research and sources: Docs/Jurisdictions/TX.md (verified 2026-11-30).
//

import Foundation

nonisolated struct TexasPublicInformationAct: PublicRecordsLaw {
    static let lawID = "us-tx-pia"

    var id: String { Self.lawID }
    var displayName: String { "Texas Public Information Act" }
    var citation: String { "Tex. Gov't Code ch. 552" }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-TX", name: "Texas", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PIA",
            requestNoun: "Public Information Request",
            custodianTitle: "Officer for Public Information",
            denialTerm: "Withholding",
            appealVenues: ["Attorney General", "District Court"]
        )
    }

    /// Information is due "promptly" (§ 552.221(a)); the first fixed
    /// deadline is the 10th business day, by which the body must produce,
    /// certify a later date in writing (§ 552.221(d)) or ask the Attorney
    /// General for a ruling and tell the requestor (§ 552.301(b), (d)).
    var responsePeriod: ResponsePeriod { .businessDays(10) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// § 552.0031 (2023): a business day excludes weekends and every
    /// national and state holiday in Gov't Code § 662.003(a) and (b),
    /// including the "skeleton crew" days when offices stay open. State
    /// agencies don't move weekend holidays. Optional holidays (Rosh
    /// Hashanah, Yom Kippur, Good Friday) count only if the officer observes
    /// them, so they are business days here.
    static let holidays = RuleBasedHolidayProvider(regionName: "Texas", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .none),
        HolidayRule("Confederate Heroes Day", .fixed(month: 1, day: 19), observance: .none),
        HolidayRule("Martin Luther King, Jr., Day", .nthWeekday(3, weekday: 2, month: 1), observance: .none),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2), observance: .none),
        HolidayRule("Texas Independence Day", .fixed(month: 3, day: 2), observance: .none),
        HolidayRule("San Jacinto Day", .fixed(month: 4, day: 21), observance: .none),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5), observance: .none),
        HolidayRule("Emancipation Day in Texas", .fixed(month: 6, day: 19), observance: .none),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .none),
        HolidayRule("Lyndon Baines Johnson Day", .fixed(month: 8, day: 27), observance: .none),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9), observance: .none),
        HolidayRule("Veterans Day", .fixed(month: 11, day: 11), observance: .none),
        HolidayRule("Thanksgiving Day", .thanksgiving, observance: .none),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving, observance: .none),
        HolidayRule("Christmas Eve", .fixed(month: 12, day: 24), observance: .none),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .none),
        HolidayRule("Day after Christmas", .fixed(month: 12, day: 26), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "tx-pia-written-request",
                name: "Written Request",
                summary: "Only a written request starts the clock. Send it by mail, the email address or portal the body designates, or hand delivery (§ 552.234); a body may refuse other channels.",
                isRequired: true
            ),
            FormDescriptor(
                id: "tx-pia-ag-complaint",
                name: "Attorney General Complaint (§ 552.328)",
                summary: "For a body that fails to respond. Attach the original request and any correspondence.",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "tx-ag-ruling",
                name: "Attorney General ruling",
                summary: "A body that wants to withhold must ask the AG by the 10th business day and copy you (§ 552.301). You may send the AG your own comments. The AG rules within 45 business days, extendable by 10 (§ 552.306).",
                filingWindow: nil,
                practiceNote: "If the body misses the 10-day or 15-day ruling deadlines, the information is presumed public and must be released absent a compelling reason (§ 552.302)."
            ),
            AppealVenue(
                id: "tx-ag-complaint",
                name: "Attorney General complaint",
                summary: "Complaint that the body failed to respond (§ 552.328, for requests from September 1, 2025). If sustained, the body can't charge for the information. Overcharge complaints are separate.",
                filingWindow: nil,
                practiceNote: "An overcharge complaint must reach the AG within 10 business days of learning of the overcharge (AG guidance)."
            ),
            AppealVenue(
                id: "tx-prosecutor-complaint",
                name: "District or County Attorney complaint",
                summary: "Written, signed complaint asking the prosecutor (the Travis County DA or AG for state agencies) to sue for declaratory or injunctive relief (§ 552.3215). The prosecutor must decide before the 31st day.",
                filingWindow: nil
            ),
            AppealVenue(
                id: "tx-mandamus",
                name: "Writ of mandamus",
                isCourt: true,
                summary: "District court suit by the requestor (§ 552.321) when the body won't ask for a ruling, won't supply information, or won't release what the AG ruled public. A plaintiff who substantially prevails recovers attorney's fees (§ 552.323).",
                filingWindow: nil,
                practiceNote: "No statutory filing deadline. File in the county of the body's main offices."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "tx-pia-552.101", name: "Confidential by law", citation: "Tex. Gov't Code § 552.101", summary: "Information confidential by constitution, statute or judicial decision, including privacy."),
            ExemptionDescriptor(id: "tx-pia-552.102", name: "Personnel information", citation: "Tex. Gov't Code § 552.102", summary: "Personnel files whose disclosure would be a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "tx-pia-552.103", name: "Litigation", citation: "Tex. Gov't Code § 552.103", summary: "Pending or reasonably anticipated litigation."),
            ExemptionDescriptor(id: "tx-pia-552.104", name: "Competition or bidding", citation: "Tex. Gov't Code § 552.104", summary: "Information that would harm competition or bidding."),
            ExemptionDescriptor(id: "tx-pia-552.107", name: "Attorney-client privilege", citation: "Tex. Gov't Code § 552.107", summary: "Privileged communications and information a court order makes confidential."),
            ExemptionDescriptor(id: "tx-pia-552.108", name: "Law enforcement", citation: "Tex. Gov't Code § 552.108", summary: "Law-enforcement and prosecution records; basic arrest and offense information stays public."),
            ExemptionDescriptor(id: "tx-pia-552.110", name: "Trade secrets", citation: "Tex. Gov't Code § 552.110", summary: "Third parties' trade secrets and confidential commercial information."),
            ExemptionDescriptor(id: "tx-pia-552.111", name: "Agency memoranda", citation: "Tex. Gov't Code § 552.111", summary: "Deliberative and policymaking memoranda."),
            ExemptionDescriptor(id: "tx-pia-552.116", name: "Audit working papers", citation: "Tex. Gov't Code § 552.116", summary: "Audit working papers."),
            ExemptionDescriptor(id: "tx-pia-552.117", name: "Employee contact information", citation: "Tex. Gov't Code § 552.117", summary: "Officials' and employees' home addresses, phone numbers and family information."),
            ExemptionDescriptor(id: "tx-pia-552.130", name: "Motor vehicle records", citation: "Tex. Gov't Code § 552.130", summary: "Driver's license, title and registration information."),
            ExemptionDescriptor(id: "tx-pia-552.136", name: "Account numbers", citation: "Tex. Gov't Code § 552.136", summary: "Credit, debit and charge card and access device numbers."),
            ExemptionDescriptor(id: "tx-pia-552.137", name: "Public email addresses", citation: "Tex. Gov't Code § 552.137", summary: "Email addresses of members of the public."),
            ExemptionDescriptor(id: "tx-pia-552.139", name: "Network security", citation: "Tex. Gov't Code § 552.139", summary: "Computer network security and critical-infrastructure information."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "tx-statute", title: "Tex. Gov't Code ch. 552",
                        link: "https://statutes.capitol.texas.gov/Docs/GV/htm/GV.552.htm", kind: .statute),
            LawResource(id: "tx-ag-members-public", title: "Attorney General: Open Government for the public",
                        link: "https://texasattorneygeneral.gov/open-government/members-public", kind: .guidance),
            LawResource(id: "tx-ag-how-to-request", title: "Attorney General: How to request public information",
                        link: "https://www2.texasattorneygeneral.gov/og/how-to-request-public-information", kind: .guidance),
            LawResource(id: "tx-ag-report-violation", title: "Attorney General: Report a PIA violation",
                        link: "https://www.texasattorneygeneral.gov/open-government/members-public/how-report-violation-public-information-act", kind: .appealBody),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        In Texas the agency, not the requestor, starts the appeal: to withhold \
        anything it must ask the Attorney General for a ruling within 10 \
        business days and send you a copy (§ 552.301). Miss that and the \
        information is presumed public. If the body simply doesn't respond, \
        complain to the AG under § 552.328, ask the district or county \
        attorney to act (§ 552.3215), or sue for mandamus (§ 552.321), which \
        carries mandatory fees for a requestor who substantially prevails.
        """
    }

    var practiceNotes: [String] {
        [
            "\u{201C}Promptly\u{201D} is the duty; ten business days is the outer limit to produce, certify a later date in writing, or ask the AG for a ruling. Waiting ten days just because it can is a common agency misconception the AG warns against.",
            "Every § 662.003 state holiday stops the clock, even skeleton-crew days when offices are open (Confederate Heroes, Texas Independence, San Jacinto, Emancipation and LBJ Days). Weekend holidays aren't moved.",
            "Answer a clarification or narrowing request in writing within 61 days or the request is withdrawn; the clock restarts when you answer (§ 552.222).",
            "Charges over $40 require an itemized estimate; you have 10 business days to accept, modify or complain, or the request is withdrawn (§ 552.2615).",
            "A body may not ask why you want the information (§ 552.222(b)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "officer for public information")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Public Information Act") {
            issues.append(questions)
        }
        if draft.submissionMethod == .fax {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Fax may not start the clock.",
                suggestion: "Since 2019, a body may require requests by mail, its designated email address or portal, or hand delivery (§ 552.234)."
            ))
        }
        if draft.submissionMethod == .inPerson {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Hand over a written request.",
                suggestion: "Only a written request triggers the Act's deadlines (§ 552.301(a))."
            ))
        }
        return issues
    }
}
