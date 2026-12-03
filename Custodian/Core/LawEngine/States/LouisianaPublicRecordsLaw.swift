//
//  LouisianaPublicRecordsLaw.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Louisiana Public Records Law — La. R.S. 44:1 et seq.
//  Research and sources: Docs/Jurisdictions/LA.md (verified 2026-11-30).
//

import Foundation

nonisolated struct LouisianaPublicRecordsLaw: PublicRecordsLaw {
    static let lawID = "us-la-prl"

    var id: String { Self.lawID }
    var displayName: String { "Louisiana Public Records Law" }
    var citation: String { "La. R.S. 44:1 et seq." }

    var jurisdiction: Jurisdiction {
        Jurisdiction(code: "US-LA", name: "Louisiana", level: .state)
    }

    var terminology: LawTerminology {
        LawTerminology(
            statuteShortName: "PRL",
            requestNoun: "Public Records Request",
            custodianTitle: "Custodian",
            denialTerm: "Denial",
            appealVenues: ["District Court"]
        )
    }

    /// Records not in active use must be presented immediately; a record
    /// in active use must be certified as such in writing, with a day and
    /// hour "within three days, exclusive of Saturdays, Sundays, and legal
    /// public holidays" — R.S. 44:33(B)(1). A written denial is due in
    /// five such days (44:32(D)), after which silence lets you sue
    /// (44:35(A)).
    var responsePeriod: ResponsePeriod { .businessDays(3) }

    var holidayProvider: any HolidayProvider { Self.holidays }

    /// R.S. 1:55(B): statutory state-employee holidays plus days the
    /// Governor proclaims, which the proclamations call legal holidays.
    /// Agency heads pick the substitute for a weekend holiday, so only the
    /// Sunday → Monday rule of R.S. 1:55(A) is applied (to New Year's,
    /// Independence Day and Christmas). Inauguration Day is a holiday only
    /// in Baton Rouge and is left out.
    static let holidays = RuleBasedHolidayProvider(regionName: "Louisiana", rules: [
        HolidayRule("New Year's Day", .fixed(month: 1, day: 1), observance: .sundayToMonday),
        HolidayRule("Dr. Martin Luther King Jr.'s Birthday", .nthWeekday(3, weekday: 2, month: 1)),
        HolidayRule("Mardi Gras Day", .easterOffset(days: -47)),
        HolidayRule("Good Friday", .goodFriday),
        HolidayRule("National Memorial Day", .lastWeekday(weekday: 2, month: 5)),
        HolidayRule("Independence Day", .fixed(month: 7, day: 4), observance: .sundayToMonday),
        HolidayRule("Labor Day", .nthWeekday(1, weekday: 2, month: 9)),
        HolidayRule("General Election Day", .generalElectionDay, observance: .none, years: .evenYears),
        HolidayRule("Veterans' Day", .fixed(month: 11, day: 11), observance: .none),
        HolidayRule("Thanksgiving Day", .thanksgiving),
        HolidayRule("Christmas Day", .fixed(month: 12, day: 25), observance: .sundayToMonday),
        HolidayRule("Juneteenth (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2025, month: 6, day: 19),
            HolidayExplicitDate(year: 2026, month: 6, day: 19),
        ]), observance: .none),
        HolidayRule("Lundi Gras (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2026, month: 2, day: 16),
        ]), observance: .none),
        HolidayRule("Acadian Day (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2025, month: 11, day: 28),
            HolidayExplicitDate(year: 2026, month: 11, day: 27),
        ]), observance: .none),
        HolidayRule("Christmas Eve (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 24),
            HolidayExplicitDate(year: 2026, month: 12, day: 24),
        ]), observance: .none),
        HolidayRule("Day after Christmas (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 26),
        ]), observance: .none),
        HolidayRule("New Year's Eve (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2025, month: 12, day: 31),
            HolidayExplicitDate(year: 2026, month: 12, day: 31),
        ]), observance: .none),
        HolidayRule("Day after New Year's (proclaimed)", .explicit([
            HolidayExplicitDate(year: 2026, month: 1, day: 2),
        ]), observance: .none),
    ])

    var submissionMethods: [SubmissionMethod] {
        [.email, .portal, .mail, .inPerson, .fax]
    }

    var forms: [FormDescriptor] {
        [
            FormDescriptor(
                id: "la-prl-request",
                name: "Request to the Custodian",
                summary: "Requests may be in person, written or electronic; no form is required. Write it down anyway: the five-day suit trigger runs from the request's date (R.S. 44:35(A)).",
                isRequired: false
            ),
        ]
    }

    /// R.S. 44:32(D): if the custodian doubts a record is public, written
    /// notice with reasons and legal basis is due within five days of the
    /// request. Silence past five days is a denial you can sue on.
    var extensionTiers: [ExtensionTier] {
        [
            ExtensionTier(
                id: "la-written-determination",
                name: "Written determination or estimate",
                totalBusinessDays: 5,
                citation: "La. R.S. 44:32(D), 44:35(A)",
                note: "The outer limit for a written denial, determination or time estimate. Without one by day 5 you may sue in district court.",
                requiresNoticeWithinOriginalWindow: false,
                lateNoticeConsequence: "With no written determination within five days, the requestor may sue under R.S. 44:35(A)."
            ),
        ]
    }

    var appealOptions: [AppealVenue] {
        [
            AppealVenue(
                id: "la-district-court",
                name: "District Court",
                isCourt: true,
                summary: "Mandamus, injunction or declaratory relief (R.S. 44:35). Fees are mandatory if you prevail fully; penalties up to $100 a day for an unreasonable failure to respond, paid by the public body since 2024.",
                filingWindow: nil,
                practiceNote: "You may sue at once on a written denial, or after five business days with no written determination or estimate. The Attorney General gives advisory opinions only."
            ),
        ]
    }

    var exemptionCatalog: [ExemptionDescriptor] {
        [
            ExemptionDescriptor(id: "la-prl-44-3-law-enforcement", name: "Law enforcement and prosecution", citation: "La. R.S. 44:3", summary: "Records on pending or reasonably anticipated criminal litigation, investigations and informants."),
            ExemptionDescriptor(id: "la-prl-44-4", name: "Records outside the chapter", citation: "La. R.S. 44:4", summary: "Statutory carve-outs listed in R.S. 44:4."),
            ExemptionDescriptor(id: "la-prl-44-4.1", name: "Exceptions elsewhere in the statutes", citation: "La. R.S. 44:4.1", summary: "The index of exceptions found in other titles."),
            ExemptionDescriptor(id: "la-prl-44-5-governor", name: "Governor's office", citation: "La. R.S. 44:5", summary: "Intraoffice communications and security schedules; expires eight years after creation."),
            ExemptionDescriptor(id: "la-prl-44-11-employee", name: "Employee personal information", citation: "La. R.S. 44:11", summary: "Public employees' home addresses, phone numbers and similar data."),
            ExemptionDescriptor(id: "la-prl-44-11.2-protected", name: "Protected individuals", citation: "La. R.S. 44:11.2", summary: "Personal information of protected officials, expanded in 2026."),
        ]
    }

    var officialResources: [LawResource] {
        [
            LawResource(id: "la-statute-44-31", title: "La. R.S. 44:31",
                        link: "https://www.legis.la.gov/legis/Law.aspx?d=99688&p=y", kind: .statute),
            LawResource(id: "la-statute-44-32", title: "La. R.S. 44:32",
                        link: "https://www.legis.la.gov/Legis/Law.aspx?d=99691", kind: .statute),
            LawResource(id: "la-statute-44-33", title: "La. R.S. 44:33",
                        link: "https://www.legis.la.gov/Legis/Law.aspx?d=99701", kind: .statute),
            LawResource(id: "la-statute-44-35", title: "La. R.S. 44:35 (enforcement)",
                        link: "https://www.legis.la.gov/Legis/Law.aspx?d=99703", kind: .statute),
        ].compactMap { $0 }
    }

    var appealGuidance: String {
        """
        Louisiana has no administrative appeal. If the custodian gives no \
        written determination or estimate within five days (excluding weekends \
        and legal holidays), or denies in writing, you may sue in district \
        court for mandamus, injunction or declaratory relief (R.S. 44:35). \
        Attorney's fees are mandatory if you prevail fully, and the court may \
        impose up to $100 a day for an unreasonable failure to respond.
        """
    }

    var practiceNotes: [String] {
        [
            "Records not in active use must be produced immediately; a custodian who says a record is in use must certify that in writing and set a time within three business days (R.S. 44:33(B)).",
            "Day 5 is the trigger to sue if there's no written determination or estimate (R.S. 44:35(A)).",
            "Any adult may ask, but since 2024 only Louisiana residents may request the Governor's office records, and the custodian may ask for ID (R.S. 44:31.1).",
            "The Governor's proclamations add closure days (Acadian Day, Christmas Eve, New Year's Eve and others) that don't count toward the clock.",
        ]
    }

    func validate(_ draft: RequestDraft) -> [ValidationIssue] {
        var issues = CommonRequestChecks.basics(draft, custodianTitle: "custodian")
        if let questions = CommonRequestChecks.questionsInsteadOfRecords(draft, statute: "The Public Records Law") {
            issues.append(questions)
        }
        if draft.agencyName.lowercased().contains("governor"),
           let residency = CommonRequestChecks.residencyReminder(
               draft,
               stateName: "Louisiana",
               rule: "opens the Governor's office records only to its residents.",
               citation: "La. R.S. 44:31.1(B)"
           ) {
            issues.append(residency)
        }
        return issues
    }
}
