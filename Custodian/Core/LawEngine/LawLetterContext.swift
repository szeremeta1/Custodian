//
//  LawLetterContext.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What a letter says about the law it is written under: the statute's
//  name and citation, the title of the official it is addressed to, what
//  the law calls a request and a denial, how long the agency has, and
//  where a denial is reviewed. Everything is read from the provider, so a
//  letter written with these values is right for any registered law and a
//  new provider gets letters without a template being written for it.
//

import Foundation

nonisolated struct LawLetterContext: Sendable, Hashable {
    /// The statute's full name, e.g. "Pennsylvania Right-to-Know Law".
    var statuteName: String
    /// Its citation, e.g. "65 P.S. § 67.101 et seq."
    var citation: String
    /// Its short name, e.g. "RTKL".
    var statuteShortName: String
    /// What the law calls a request, e.g. "Right-to-Know Request".
    var requestNoun: String
    /// The official a request is addressed to, e.g. "Agency Open Records
    /// Officer".
    var custodianTitle: String
    /// What the law calls a refusal, e.g. "Denial".
    var denialTerm: String
    /// The closing line of a request letter. Names the response period
    /// when the law fixes one and claims no number of days when it
    /// doesn't.
    var responseDeadlineSentence: String
    /// The line of a follow-up letter that says how long the law allows.
    var responsePeriodSentence: String
    /// The review a denial letter asks for: the venue of the appeal being
    /// drafted, else the law's first venue that is not a court. Nil when
    /// the law's only remedy is a court.
    var appealVenueName: String?

    /// - Parameter appealVenueID: the venue of the appeal being drafted,
    ///   when there is one.
    init(law: any PublicRecordsLaw, appealVenueID: String? = nil) {
        let terminology = law.terminology
        statuteName = law.statuteName
        citation = law.citation
        statuteShortName = terminology.statuteShortName
        requestNoun = terminology.requestNoun
        custodianTitle = terminology.custodianTitle
        denialTerm = terminology.denialTerm

        switch law.responsePeriod {
        case .businessDays, .calendarDays:
            let period = Self.phrase(for: law.responsePeriod)
            responseDeadlineSentence = "I look forward to your response within the \(period) the law allows."
            responsePeriodSentence = "The \(law.statuteName) allows \(period) for a response."
        case .noFixedDeadline:
            responseDeadlineSentence = "I look forward to your prompt response."
            responsePeriodSentence = "The \(law.statuteName) sets no fixed number of days for a response."
        }

        let venues = law.appealOptions
        let drafted = appealVenueID.flatMap { id in venues.first { $0.id == id } }
        appealVenueName = (drafted ?? venues.first { !$0.isCourt })?.name
    }

    /// "5 business days", "1 calendar day".
    private static func phrase(for period: ResponsePeriod) -> String {
        switch period {
        case .businessDays(let count): "\(count) business \(count == 1 ? "day" : "days")"
        case .calendarDays(let count): "\(count) calendar \(count == 1 ? "day" : "days")"
        case .noFixedDeadline: ""
        }
    }
}
