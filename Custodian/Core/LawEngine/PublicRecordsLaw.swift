//
//  PublicRecordsLaw.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The provider contract at the heart of the law engine. Adding FOIA,
//  Pennsylvania RTKL, or New York FOIL means writing one new conforming
//  type and registering it — no application logic changes.
//

import Foundation

nonisolated protocol PublicRecordsLaw: Sendable {
    /// Stable identifier persisted on workspaces, requests, and templates,
    /// e.g. "us-nj-opra". Never change an existing identifier.
    var id: String { get }

    var displayName: String { get }

    /// The statute's full name as a letter cites it after "the", e.g.
    /// "New Jersey Open Public Records Act". Providers whose display name
    /// is an abbreviation ("New Jersey OPRA") or carries a variant label
    /// ("… (state agencies)") spell it out here.
    var statuteName: String { get }

    var citation: String { get }
    var jurisdiction: Jurisdiction { get }
    var terminology: LawTerminology { get }

    /// The statutory response window.
    var responsePeriod: ResponsePeriod { get }

    /// Holiday calendar used for business-day arithmetic.
    var holidayProvider: any HolidayProvider { get }

    /// Delivery channels this jurisdiction accepts.
    var submissionMethods: [SubmissionMethod] { get }

    /// Forms and certifications associated with this law.
    var forms: [FormDescriptor] { get }

    /// Venues where a denial can be challenged, in order of typical
    /// preference. Drives the appeals workflow and its deadlines.
    var appealOptions: [AppealVenue] { get }

    /// Plain-language guidance shown when a request is denied.
    var appealGuidance: String { get }

    /// Short practice pointers surfaced in the request editor.
    var practiceNotes: [String] { get }

    /// Statutory extension tracks the custodian can invoke (empty when the
    /// law has none). Drives the extension sheet's reason picker.
    var extensionTiers: [ExtensionTier] { get }

    /// Grounds on which the agency may stop the response clock while it
    /// waits for the requester (empty when the law allows none).
    var tollingRules: [TollingRule] { get }

    /// Exemptions this law lets agencies claim — the vocabulary of the
    /// exemption ledger.
    var exemptionCatalog: [ExemptionDescriptor] { get }

    /// Official links for requesters: statute text, request portals,
    /// standard forms, guidance and the appeal body.
    var officialResources: [LawResource] { get }

    /// Jurisdiction-specific review of a draft request.
    func validate(_ draft: RequestDraft) -> [ValidationIssue]

    /// How the record that goes with an appeal to `venue` is worded: the
    /// filing's name, the two sides and the provision. `venue` is nil
    /// when no venue has been chosen yet.
    func appealPacketProfile(for venue: AppealVenue?) -> AppealPacketProfile
}

nonisolated extension PublicRecordsLaw {
    /// Most display names already are the statute's name.
    var statuteName: String { displayName }

    /// Most laws predate tiered extensions; providers opt in.
    var extensionTiers: [ExtensionTier] { [] }

    /// Most laws have no tolling; providers opt in.
    var tollingRules: [TollingRule] { [] }

    /// Providers without a curated catalog still support free-form codes.
    var exemptionCatalog: [ExemptionDescriptor] { [] }

    /// Providers without curated links show none.
    var officialResources: [LawResource] { [] }

    /// Providers that don't word their own venues get wording from their
    /// terminology.
    func appealPacketProfile(for venue: AppealVenue?) -> AppealPacketProfile {
        .standard(for: self, venue: venue)
    }

    /// The response due date for a request the agency received on
    /// `date`: the last day it has, to the end of that day. The day of
    /// receipt is day zero; for a period counted in business days, a
    /// request that arrives on a weekend, a holiday or a day the office
    /// is closed is received on the next business day. `closures` are the
    /// agency's own closed days, on top of the law's holiday calendar.
    /// Nil when the law sets no fixed deadline.
    func responseDueDate(
        forSubmissionOn date: Date,
        calendar: Calendar = .current,
        closures: AgencyClosures = .none
    ) -> Date? {
        let calculator = BusinessDayCalculator(calendar: calendar, holidayProvider: holidayProvider.adding(closures))
        switch responsePeriod {
        case .businessDays(let count):
            return calculator.responseDeadline(businessDays: count, receivedOn: date)
        case .calendarDays(let count):
            // Same last-day rule as appeal windows: a final day on a
            // weekend or legal holiday extends to the next business day.
            let start = calendar.startOfDay(for: date)
            let raw = calendar.date(byAdding: .day, value: count, to: start) ?? start
            return calculator.nextBusinessDay(onOrAfter: raw)
        case .noFixedDeadline:
            return nil
        }
    }
}
