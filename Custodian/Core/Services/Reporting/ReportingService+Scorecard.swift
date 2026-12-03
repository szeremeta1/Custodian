//
//  ReportingService+Scorecard.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The scorecard for one agency, built from the same report facts and
//  the same default filter (archived requests left out) as Statistics
//  and the By Agency reports.
//

import Foundation

extension ReportingService {
    /// The agency's record across its requests. `requests` narrows what
    /// is counted (an assistant limited to some workspaces); by default
    /// it is every request filed with the agency.
    func scorecard(for agency: Agency, among requests: [RecordsRequest]? = nil, asOf now: Date = .now) -> AgencyScorecard {
        let key = agency.assistantID
        let counted = ReportEngine.filter(
            facts(for: requests ?? agency.requestList, asOf: now),
            with: ReportFilter(),
            asOf: now,
            calendar: calendar
        )
        .filter { $0.agencyKey == key }
        return AgencyScorecard(facts: counted)
    }
}
