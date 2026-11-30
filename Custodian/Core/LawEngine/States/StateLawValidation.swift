//
//  StateLawValidation.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Request-linter checks that every state records law shares: a request
//  needs an agency and a description of records, and open-ended phrasing
//  invites a denial. Each provider adds its own statute-specific checks
//  on top and words the suggestions with its own terminology.
//

import Foundation

nonisolated enum StateLawValidation {
    /// The checks every records law shares. `officialTitle` names who the
    /// request goes to ("Records Access Officer"); `describeStandard` is
    /// the law's own phrase for how records must be identified, e.g.
    /// "reasonably describe" (N.Y. Pub. Off. Law § 89(3)(a)).
    static func commonIssues(
        _ draft: RequestDraft,
        officialTitle: String,
        describeStandard: String
    ) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let body = draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = body.lowercased()

        if draft.agencyName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No agency is selected.",
                suggestion: "Address the request to the agency's \(officialTitle)."
            ))
        }

        if body.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request does not describe any records.",
                suggestion: "The law requires that you \(describeStandard) the records you want."
            ))
        }

        if lowered.contains("any and all") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "“Any and all” phrasing is a common ground for denial as overbroad.",
                suggestion: "Name the record type, the office that holds it, and a date range instead."
            ))
        }

        if !body.isEmpty && !containsYear(body) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "No date range detected.",
                suggestion: "Requests bounded by date are easier to search and far less likely to be refused as overbroad."
            ))
        }

        if lowered.contains("why ") || lowered.contains("explain") {
            issues.append(ValidationIssue(
                severity: .info,
                message: "Records laws reach existing records, not answers to questions.",
                suggestion: "Agencies need not create records or explanations; ask for the documents themselves."
            ))
        }

        return issues
    }

    static func containsYear(_ text: String) -> Bool {
        text.ranges(of: /(19|20)\d{2}/).isEmpty == false
    }

    static func containsAny(_ haystack: String, of needles: [String]) -> Bool {
        let lowered = haystack.lowercased()
        return needles.contains { lowered.contains($0) }
    }
}
