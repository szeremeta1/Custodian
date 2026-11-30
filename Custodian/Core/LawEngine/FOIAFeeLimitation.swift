//
//  FOIAFeeLimitation.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What an agency loses by answering late. Since the OPEN Government Act
//  of 2007 (as amended in 2016), an agency that misses FOIA's time limits
//  may not charge search fees, or duplication fees to news-media and
//  educational requesters, who pay nothing else (5 U.S.C.
//  § 552(a)(4)(A)(viii)). A timely unusual-circumstances notice excuses
//  the delay only through the extended deadline. Pure value logic: the
//  caller passes the deadline the deadline engine computed.
//

import Foundation

nonisolated enum FOIAFeeLimitation: Sendable, Hashable {
    /// The agency answered in time, or the deadline hasn't passed.
    case notApplicable
    /// The deadline passed without a determination (or the determination
    /// came late): these fees may not be assessed.
    case barred(fees: String, missedDeadline: Date)

    static let citation = "5 U.S.C. § 552(a)(4)(A)(viii)"

    /// - Parameters:
    ///   - deadline: the response deadline that governs — the statutory
    ///     date, or the extended date when the agency gave timely written
    ///     notice of unusual circumstances (tolling already applied).
    ///   - determinationOn: the day the agency first answered the request
    ///     on the merits (records, partial release, no records, denial);
    ///     nil while it hasn't.
    ///   - asOf: today, for requests still waiting.
    static func assess(
        feeCategory: FOIAFeeCategory?,
        deadline: Date?,
        determinationOn: Date?,
        asOf now: Date,
        calendar: Calendar
    ) -> FOIAFeeLimitation {
        guard let deadline else { return .notApplicable }
        let due = calendar.startOfDay(for: deadline)
        let answered = determinationOn.map { calendar.startOfDay(for: $0) }
        let late = answered.map { $0 > due } ?? (calendar.startOfDay(for: now) > due)
        guard late else { return .notApplicable }
        return .barred(fees: barredFees(for: feeCategory), missedDeadline: due)
    }

    /// Which fees the late agency forfeits, in the requester's terms.
    static func barredFees(for category: FOIAFeeCategory?) -> String {
        switch category {
        case .newsMedia, .educational:
            // These requesters pay duplication only; (viii)(I) bars it.
            "all fees (duplication is the only fee your category pays)"
        case .commercial:
            "search fees (review and duplication fees may still apply)"
        case .other, nil:
            "search fees (duplication fees may still apply)"
        }
    }

    /// One sentence for the fee views.
    var message: String? {
        switch self {
        case .notApplicable:
            return nil
        case .barred(let fees, _):
            return "The agency missed its response deadline, so it may not charge \(fees) under \(Self.citation). Exceptions: more than 5,000 pages with timely notice and a good-faith discussion of narrowing, or a court finding of exceptional circumstances."
        }
    }
}
