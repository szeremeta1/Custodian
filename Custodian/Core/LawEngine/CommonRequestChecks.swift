//
//  CommonRequestChecks.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Linter checks that most public-records laws share: an agency must be
//  named, records must be described, "any and all" invites an overbreadth
//  objection, and a date range helps. State providers compose these with
//  their own statute-specific rules so the wording stays consistent.
//

import Foundation

nonisolated enum CommonRequestChecks {

    /// The checks almost every law shares. `custodianTitle` fills the
    /// agency suggestion, e.g. "records custodian".
    static func basics(_ draft: RequestDraft, custodianTitle: String) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        let body = trimmedBody(draft)
        let lowered = body.lowercased()

        if draft.agencyName.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "No agency is selected.",
                suggestion: "Address the request to a specific public body's \(custodianTitle)."
            ))
        }

        if body.isEmpty {
            issues.append(ValidationIssue(
                severity: .error,
                message: "The request does not describe any records.",
                suggestion: "Identify the records you want as specifically as you can: the record type, the office that holds it and a date range."
            ))
        }

        if lowered.contains("any and all") {
            issues.append(ValidationIssue(
                severity: .warning,
                message: "\u{201C}Any and all\u{201D} phrasing is a common ground for an overbreadth objection.",
                suggestion: "Name the record type, the office that holds it and a date range instead."
            ))
        }

        if !body.isEmpty && !containsYear(body) {
            issues.append(ValidationIssue(
                severity: .info,
                message: "No date range detected.",
                suggestion: "Requests bounded by date are far less likely to be refused as overbroad or unduly burdensome."
            ))
        }

        return issues
    }

    /// For laws that open records only to the state's own citizens or
    /// residents: a reminder to state residency unless the letter already
    /// does. `stateName` is e.g. "Virginia".
    static func residencyReminder(_ draft: RequestDraft, stateName: String, rule: String, citation: String) -> ValidationIssue? {
        let lowered = trimmedBody(draft).lowercased()
        let mentionsResidency = containsAny(lowered, of: ["citizen", "resident", "reside", "domiciled"])
            && lowered.contains(stateName.lowercased())
        guard !mentionsResidency else { return nil }
        return ValidationIssue(
            severity: .warning,
            message: "\(stateName) \(rule)",
            suggestion: "State that you are a \(stateName) citizen or resident (\(citation)). Agencies may refuse, or simply not answer, requests that don't."
        )
    }

    /// Records laws reach existing records, not answers to questions.
    static func questionsInsteadOfRecords(_ draft: RequestDraft, statute: String) -> ValidationIssue? {
        let lowered = trimmedBody(draft).lowercased()
        guard containsAny(lowered, of: ["why ", "explain", "how many", "please answer"]) else { return nil }
        return ValidationIssue(
            severity: .info,
            message: "\(statute) reaches existing records, not answers to questions.",
            suggestion: "Agencies need not create records or explanations; ask for the documents that would contain the answer."
        )
    }

    // MARK: Text helpers

    static func trimmedBody(_ draft: RequestDraft) -> String {
        draft.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func containsYear(_ text: String) -> Bool {
        text.ranges(of: /(19|20)\d{2}/).isEmpty == false
    }

    static func containsAny(_ haystack: String, of needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}
