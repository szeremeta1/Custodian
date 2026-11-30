//
//  MidwestLawChecks.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Draft checks that hold under every public-records law: a request needs
//  an agency and a description of records, "any and all" invites an
//  overbreadth denial, a date range helps, and the laws reach existing
//  records rather than answers to questions. The Midwest providers start from
//  these and add their own statute-specific rules.
//

import Foundation

nonisolated enum MidwestLawChecks {
    /// The checks every law shares. `custodianTitle` is the person who
    /// receives requests, as used in a sentence ("records custodian").
    static func basics(_ draft: RequestDraft, custodianTitle: String) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let body = draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        let lowered = body.lowercased()

        if draft.agencyName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No agency is selected.",
                suggestion: "Requests go to a specific public body’s \(custodianTitle)."
            ))
        }

        if body.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request does not describe any records.",
                suggestion: "Describe the records you want specifically enough for the agency to find them."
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
                suggestion: "Requests bounded by dates are far less likely to be refused as overbroad or burdensome."
            ))
        }

        return issues
    }

    /// An advisory when the draft asks questions rather than for records.
    /// `statute` is the law's name as used in a sentence ("KORA").
    static func questionsInsteadOfRecords(_ draft: RequestDraft, statute: String) -> ValidationIssue? {
        let lowered = draft.bodyText.lowercased()
        guard containsAny(lowered, of: ["why ", "explain", "answer the following"]) else { return nil }
        return ValidationIssue(
            severity: .info,
            message: "\(statute) reaches existing records, not answers to questions.",
            suggestion: "Agencies don’t have to create records or explanations; ask for the documents themselves."
        )
    }

    static func trimmedBody(_ draft: RequestDraft) -> String {
        draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func containsYear(_ text: String) -> Bool {
        text.ranges(of: /(19|20)\d{2}/).isEmpty == false
    }

    static func containsAny(_ haystack: String, of needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
    }

    static func isAnonymous(_ draft: RequestDraft) -> Bool {
        draft.requesterName.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
