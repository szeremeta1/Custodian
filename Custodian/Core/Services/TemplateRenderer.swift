//
//  TemplateRenderer.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Token substitution for the template library. Templates use {{TOKEN}}
//  placeholders; unresolved tokens are reported so the UI can prompt for
//  missing information instead of silently emitting broken letters.
//

import Foundation

/// Tokens the built-in templates understand. User templates may introduce
/// any {{UPPER_SNAKE}} token; unknown tokens simply surface as unresolved.
nonisolated enum TemplateToken: String, CaseIterable {
    case date = "DATE"
    case requestTitle = "REQUEST_TITLE"
    case recordsDescription = "RECORDS_DESCRIPTION"
    case agencyName = "AGENCY_NAME"
    case agencyAddress = "AGENCY_ADDRESS"
    case custodianName = "CUSTODIAN_NAME"
    case municipality = "MUNICIPALITY"
    case county = "COUNTY"
    case requesterName = "REQUESTER_NAME"
    case requesterAddress = "REQUESTER_ADDRESS"
    case requesterEmail = "REQUESTER_EMAIL"
    case requesterPhone = "REQUESTER_PHONE"
    case deliveryPreference = "DELIVERY_PREFERENCE"
    case feeLimit = "FEE_LIMIT"
    case submittedDate = "SUBMITTED_DATE"
    case commercialPurpose = "COMMERCIAL_PURPOSE"
    case denialDate = "DENIAL_DATE"
    case denialReason = "DENIAL_REASON"
    case feeCategoryStatement = "FEE_CATEGORY_STATEMENT"
    case expeditedSection = "EXPEDITED_SECTION"
    case expeditedJustification = "EXPEDITED_JUSTIFICATION"
    case feeWaiverJustification = "FEE_WAIVER_JUSTIFICATION"
    // Filled from the request's law (see `LawLetterContext`), so one
    // template reads correctly under any registered law.
    case lawName = "LAW_NAME"
    case lawCitation = "LAW_CITATION"
    case lawShortName = "LAW_SHORT_NAME"
    case requestNoun = "REQUEST_NOUN"
    case custodianTitle = "CUSTODIAN_TITLE"
    case denialTerm = "DENIAL_TERM"
    case responseDeadlineSentence = "RESPONSE_DEADLINE_SENTENCE"
    case responsePeriodSentence = "RESPONSE_PERIOD_SENTENCE"
    case appealVenue = "APPEAL_VENUE"

    var displayName: String {
        rawValue.replacingOccurrences(of: "_", with: " ").capitalized
    }
}

nonisolated struct RenderedTemplate: Sendable {
    var text: String
    /// Tokens that had no value — surfaced as warnings in the generator UI.
    var unresolvedTokens: [String]
}

nonisolated enum TemplateRenderer {
    // Computed because Regex is not Sendable and may not live in a global.
    private static var tokenPattern: Regex<(Substring, Substring)> {
        /\{\{([A-Z0-9_]+)\}\}/
    }

    /// Substitution semantics: a token whose key is *present* renders its
    /// value even when empty — that's how optional sections (fee category,
    /// expedited processing) vanish cleanly from letters that don't need
    /// them. A token whose key is *absent* is reported unresolved and left
    /// visible so the user sees what's missing.
    static func render(_ template: String, values: [String: String]) -> RenderedTemplate {
        var unresolved: [String] = []
        var output = ""
        var lastIndex = template.startIndex

        for match in template.matches(of: tokenPattern) {
            output += template[lastIndex..<match.range.lowerBound]
            let token = String(match.1)
            if let value = values[token] {
                output += value
            } else {
                unresolved.append(token)
                output += template[match.range]  // leave placeholder visible
            }
            lastIndex = match.range.upperBound
        }
        output += template[lastIndex...]

        // Collapse runs of 3+ newlines left behind by empty optional lines.
        let cleaned = output.replacingOccurrences(
            of: "\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )
        return RenderedTemplate(text: cleaned, unresolvedTokens: unresolved)
    }

    /// All tokens appearing in a template, in order of first appearance.
    static func placeholders(in template: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for match in template.matches(of: tokenPattern) {
            let token = String(match.1)
            if seen.insert(token).inserted {
                result.append(token)
            }
        }
        return result
    }
}
