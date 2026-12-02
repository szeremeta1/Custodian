//
//  ChoiceSuggestions.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The shortcuts a searchable picker shows before anything is typed: the
//  agencies, requests and laws the library has been using. Derived from
//  the requests themselves, so there is nothing extra to store, back up
//  or migrate.
//

import Foundation

enum ChoiceSuggestions {
    /// How many shortcuts a picker shows above its full list.
    static let limit = 5

    /// The requests worked on most recently, newest first. Archived
    /// requests are left out.
    static func recentRequests(in requests: [RecordsRequest], limit: Int = limit) -> [RecordsRequest] {
        Array(requests.unarchived.sorted { $0.updatedAt > $1.updatedAt }.prefix(limit))
    }

    /// The agencies of the requests worked on most recently, each once,
    /// newest first.
    static func recentAgencies(in requests: [RecordsRequest], limit: Int = limit) -> [Agency] {
        var seen: Set<ObjectIdentifier> = []
        var result: [Agency] = []
        for request in requests.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            guard let agency = request.agency, seen.insert(ObjectIdentifier(agency)).inserted else { continue }
            result.append(agency)
            if result.count == limit { break }
        }
        return result
    }

    /// The laws the library's requests are filed under, most used first;
    /// ties go to the lower law id so the order never shuffles.
    static func lawsInUse(by requests: [RecordsRequest], limit: Int = limit) -> [String] {
        let counts = Dictionary(grouping: requests.unarchived, by: \.lawID).mapValues(\.count)
        return counts
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .prefix(limit)
            .map(\.key)
    }
}
