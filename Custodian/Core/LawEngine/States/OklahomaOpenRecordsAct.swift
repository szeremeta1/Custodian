//
//  OklahomaOpenRecordsAct.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Oklahoma Open Records Act — 51 O.S. § 24A.1 et seq.
//  Research and sources: Docs/Jurisdictions/OK.md (verified 2026-11-30).
//

import Foundation

nonisolated struct OklahomaOpenRecordsAct: PublicRecordsLaw {
    static let lawID = "us-ok-ora"

    var id: String { Self.lawID }
    var displayName: String { "Oklahoma Open Records Act" }
    var citation: String { "51 O.S. § 24A.1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-OK", name: "Oklahoma", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "ORA",
            requestNoun: "Open Records Request",
            custodianTitle: "Records Custodian",
            denialTerm: "Denial",
            appealVenues: ["Public Access Counselor", "District Court"]
        )
    }

    /// A public body "must provide prompt, reasonable access to its
    /// records" (§ 24A.5(6)); the Act sets no day count.
    var responsePeriod: ResponsePeriod { .noFixedDeadline }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// 25 O.S. § 82.1, dated each year by executive order; Saturday →
    /// Friday, Sunday → Monday. Christmas gets a second day the Governor
    /// picks (the day before or after; Thursday and Friday when Christmas is
    /// a Saturday), listed from the executive orders.
    static let holidays = RuleBasedHolidayProvider(regionName: "Oklahoma", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1)),
        HolidayRule("Martin Luther King Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Presidents' Day", .nthWeekday(3, weekday: 2, month: 2)),
        HolidayRule("Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4)),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11)),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Day after Thanksgiving", .dayAfterThanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25)),
        HolidayRule("Second Christmas day", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 24),
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
            HolidayExplicitDate(year: 2027, month: 12, day: 23),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "ok-ora-written-request",
                name: "Written Request",
                summary: "A body may require a written request with contact details and enough to tell whether it's solely commercial (1999 OK AG 55).",
                isRequired: false
            ),
            FormDescriptor(
                id: "ok-ora-pac-complaint",
                name: "Public Access Counselor Complaint",
                summary: "The Attorney General's form for a denial, a disputed commercial classification, or a request not handled promptly (§ 24A.40).",
                isRequired: false
            ),
            FormDescriptor(
                id: "ok-ora-presuit-notice",
                name: "Notice of Intent to Sue",
                summary: "Written notice to the public body at least 10 business days before filing suit, copied to the Attorney General (§ 24A.17(C)).",
                isRequired: false
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "ok-pac",
                name: "Public Access Counselor (Attorney General)",
                summary: "Complaint about a denial, a commercial classification or unreasonable delay (§ 24A.40, 2025). The body gets 7 business days to respond; the AG advises within 60 days.",
                filingWindow: .calendarDays(30),
                practiceNote: "File within 30 days of the denial. Purely commercial requests are otherwise ineligible."
            ),
            AppealVenue(
                id: "ok-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Declaratory or injunctive relief for any person denied access (§ 24A.17(B)), with reasonable attorney's fees to a successful requestor.",
                filingWindow: nil,
                practiceNote: "Give the body written notice of intent to sue at least 10 business days before filing, with a copy to the Attorney General (§ 24A.17(C), 2024)."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "ok-ora-24a5-privilege", name: "Privileged records", citation: "51 O.S. § 24A.5(1)(a)", summary: "Attorney-client, work product and informer-identity privileges."),
            ExemptionDescriptor(id: "ok-ora-24a5-closed-meeting", name: "Executive session records", citation: "51 O.S. § 24A.5(1)(b)", summary: "Records of a lawfully closed executive session."),
            ExemptionDescriptor(id: "ok-ora-24a5-ssn", name: "Social security numbers", citation: "51 O.S. § 24A.5(2)", summary: "May be redacted."),
            ExemptionDescriptor(id: "ok-ora-24a7-personnel", name: "Personnel records", citation: "51 O.S. § 24A.7", summary: "Internal investigations and records whose release is a clearly unwarranted invasion of privacy."),
            ExemptionDescriptor(id: "ok-ora-24a8-law-enforcement", name: "Law-enforcement records", citation: "51 O.S. § 24A.8", summary: "Closed except listed items such as arrest facts, logs and jail registers."),
            ExemptionDescriptor(id: "ok-ora-24a9-personal-notes", name: "Personal notes", citation: "51 O.S. § 24A.9", summary: "Officials' personal notes and personally created material."),
            ExemptionDescriptor(id: "ok-ora-24a12-litigation-files", name: "Litigation files", citation: "51 O.S. § 24A.12", summary: "Litigation and investigatory files of the AG and district or municipal attorneys."),
            ExemptionDescriptor(id: "ok-ora-24a16-education", name: "Education records", citation: "51 O.S. § 24A.16", summary: "Student education records."),
            ExemptionDescriptor(id: "ok-ora-24a28-confidential", name: "Security and infrastructure", citation: "51 O.S. § 24A.28", summary: "Security, infrastructure and other listed confidential information."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "ok-statute", title: "51 O.S. (compiled title, PDF)",
                        link: "https://www.oklegislature.gov/OK_Statutes/CompleteTitles/os51.pdf", kind: .statute),
            LawResource(id: "ok-ag-one-pager", title: "Attorney General: Open Records one-pager (PDF)",
                        link: "https://www.oklahoma.gov/content/dam/ok/en/oag/open-records/oma-and-ora-resources/Open%20Records%20One%20Pager.pdf", kind: .guidance),
            LawResource(id: "ok-pac-online", title: "Public Access Counselor: online complaint",
                        link: "https://oklahoma.gov/oag/pac-complaint", kind: .appealBody),
            LawResource(id: "ok-pac-form", title: "Public Access Counselor complaint form (PDF)",
                        link: "https://oklahoma.gov/content/dam/ok/en/oag/complaints/Public%20Access%20Counselor%20Complaint.pdf", kind: .form),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Oklahoma requires prompt, reasonable access but sets no day count. \
        Since 2025 you can complain to the Attorney General's Public Access \
        Counselor within 30 days of a denial, or about unreasonable delay \
        (§ 24A.40). To sue for declaratory or injunctive relief, first give \
        the body written notice 10 business days before filing, copied to the \
        AG (§ 24A.17(C)); a successful requestor recovers attorney's fees.
        """
    }

    var practiceNotes: [String] {
        [
            "No day count: access must be prompt and reasonable, delayed only to prepare records and avoid disrupting essential functions (§ 24A.5(6)). Custodian tracks follow-ups instead of a statutory due date.",
            "Search fees are allowed only for requests solely for commercial purpose or that would clearly disrupt essential functions (§ 24A.5(3)). Prepayment may be required above $75 (S.B. 535, 2025).",
            "Anyone may ask; no residency is required. A body may ask enough to decide whether the request is commercial.",
            "Before suing, send written notice of intent 10 business days ahead with a copy to the AG (§ 24A.17(C)).",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "records custodian")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Open Records Act") {
            issues.append(questions)
        }
        if draft.isCommercialUse {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "Commercial requests can be charged search fees.",
                suggestion: "A request solely for commercial purpose may carry a reasonable search fee (§ 24A.5(3)) and can't go to the Public Access Counselor except to dispute the classification."
            ))
        }
        return issues
    }
}
