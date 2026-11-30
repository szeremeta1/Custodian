//
//  WesternLawChecks.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Draft checks every Western state provider runs before its own
//  statute-specific ones. Pure functions over `RequestDraft`.
//

import Foundation

nonisolated enum WesternLawChecks {
    /// No agency, or no description of the records: true under every
    /// Western state's law, worded with the law's own terms.
    static func basics(_ draft: RequestDraft, custodianTitle: String, describeRule: String) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        if draft.agencyName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No agency is selected.",
                suggestion: "Address the request to the agency's \(custodianTitle)."
            ))
        }
        if draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request does not describe any records.",
                suggestion: describeRule
            ))
        }
        return issues
    }

    /// Whether the body mentions a year, as a proxy for a date range.
    static func mentionsYear(_ text: String) -> Bool {
        text.ranges(of: /(19|20)\d{2}/).isEmpty == false
    }

    /// A shared "no date range" advisory.
    static func dateRangeAdvisory(_ draft: RequestDraft) -> [ValidationIssue] {
        let body = draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !mentionsYear(body) else { return [] }
        return [ValidationIssue(
            severity: .info,
            message: "No date range detected.",
            suggestion: "A bounded timeframe narrows the search and makes an extension or a large fee estimate less likely."
        )]
    }
}
