//
//  RequestIntelligence.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  On-device intelligence via Apple's FoundationModels framework. Free,
//  private, and offline — nothing ever leaves the Mac. Every entry point
//  is gated twice: OS availability (macOS 26+) and model availability
//  (Apple Intelligence enabled, model downloaded). On machines without
//  either, `RequestIntelligenceFactory.make()` returns nil and the AI
//  affordances simply never appear in the UI.
//
//  `RequestIntelligenceProviding` is deliberately provider-agnostic: a
//  cloud provider (Anthropic, OpenAI) could implement the same protocol
//  later and slot in through the identical seam.
//

import Foundation
import FoundationModels

// MARK: - Provider-agnostic contract

/// Structured fields inferred from a free-text description of a request.
nonisolated struct RequestFieldSuggestions: Sendable {
    var title: String = ""
    var agencyName: String = ""
    var municipality: String = ""
    var county: String = ""
    var suggestedTags: [String] = []
    var isCommercialUse: Bool = false
}

/// Everything the follow-up drafter needs, as plain formatted strings.
nonisolated struct FollowUpContext: Sendable {
    var requestTitle: String = ""
    var agencyName: String = ""
    var custodianName: String = ""
    var requestText: String = ""
    var submittedDate: String = ""
    var dueDate: String = ""
    var statusName: String = ""
    var requesterName: String = ""
    var lawName: String = ""
    var citation: String = ""
}

@MainActor
protocol RequestIntelligenceProviding: AnyObject {
    var displayName: String { get }

    /// Parses a pasted or dictated description into structured request fields.
    func extractRequestDetails(from text: String) async throws -> RequestFieldSuggestions

    /// Drafts a polite, firm follow-up message for an unanswered request.
    func draftFollowUp(for context: FollowUpContext) async throws -> String

    /// Tightens and clarifies a generated letter without changing its meaning.
    func refineLetter(_ body: String) async throws -> String

    /// Maps arbitrary spreadsheet headers onto Custodian's import fields.
    func suggestImportMapping(headers: [String], sampleRows: [[String]]) async throws -> ImportMapping
}

/// Builds the best available intelligence provider for this Mac, or nil.
@MainActor
enum RequestIntelligenceFactory {
    static func make() -> (any RequestIntelligenceProviding)? {
        if #available(macOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return AppleRequestIntelligence()
            }
        }
        return nil
    }
}

// MARK: - Apple on-device implementation

@available(macOS 26.0, *)
@MainActor
final class AppleRequestIntelligence: RequestIntelligenceProviding {
    var displayName: String { "Apple Intelligence" }

    /// Inputs are clipped so a pasted tome can't blow the context window.
    private func clip(_ text: String, to limit: Int = 6000) -> String {
        String(text.prefix(limit))
    }

    func extractRequestDetails(from text: String) async throws -> RequestFieldSuggestions {
        let session = LanguageModelSession(instructions: """
            You extract structured metadata from descriptions of public-records \
            requests filed under the New Jersey Open Public Records Act. \
            Be conservative: leave a field empty rather than guessing. \
            Municipalities and counties must be real New Jersey places \
            mentioned or clearly implied by the text.
            """)
        let response = try await session.respond(
            to: "Extract the metadata from this records request description:\n\n\(clip(text))",
            generating: GeneratedRequestDetails.self
        )
        let details = response.content
        return RequestFieldSuggestions(
            title: details.title,
            agencyName: details.agencyName,
            municipality: details.municipality,
            county: details.county,
            suggestedTags: details.tags.filter { !$0.isEmpty }.prefix(4).map { $0 },
            isCommercialUse: details.isCommercialUse
        )
    }

    func draftFollowUp(for context: FollowUpContext) async throws -> String {
        let session = LanguageModelSession(instructions: """
            You draft follow-up correspondence for public-records requests. \
            Tone: courteous, professional, and firm — never apologetic, never \
            hostile. Cite the statute and the elapsed deadline plainly. \
            Output only the message body, ready to paste into an email. \
            No subject line, no placeholders, no commentary.
            """)
        let prompt = """
            Draft a follow-up on this records request. Facts:
            • Request: \(context.requestTitle)
            • Agency: \(context.agencyName)
            • Custodian: \(context.custodianName.isEmpty ? "the records custodian" : context.custodianName)
            • Governing law: \(context.lawName) (\(context.citation))
            • Submitted: \(context.submittedDate)
            • Response was due: \(context.dueDate)
            • Current status: \(context.statusName)
            • Requester name for the signature: \(context.requesterName)

            Records sought:
            \(clip(context.requestText, to: 2000))
            """
        let response = try await session.respond(to: prompt)
        return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func refineLetter(_ body: String) async throws -> String {
        let session = LanguageModelSession(instructions: """
            You edit public-records request letters. Improve clarity, \
            tighten wording, and fix awkward phrasing while preserving every \
            substantive element: the records described, dates, statutory \
            citations, delivery preferences, fee conditions, names, and \
            addresses. Keep the same overall letter structure and formality. \
            Output only the revised letter.
            """)
        let response = try await session.respond(
            to: "Revise this letter:\n\n\(clip(body))"
        )
        return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func suggestImportMapping(headers: [String], sampleRows: [[String]]) async throws -> ImportMapping {
        let fieldCatalog = ImportField.allCases
            .map { "• \($0.rawValue) — \($0.displayName)" }
            .joined(separator: "\n")
        let sampleText = sampleRows.prefix(3)
            .map { row in row.prefix(headers.count).joined(separator: " | ") }
            .joined(separator: "\n")

        let session = LanguageModelSession(instructions: """
            You map spreadsheet columns onto the fields of a records-request \
            tracker. Only map a header when its meaning is clear from the \
            header name or the sample values; skip ambiguous columns. Each \
            field key may be used at most once.
            """)
        let prompt = """
            Field keys:
            \(fieldCatalog)

            Spreadsheet headers, in order:
            \(headers.enumerated().map { "\($0.offset): \($0.element)" }.joined(separator: "\n"))

            Sample rows (values separated by |):
            \(sampleText)

            Map each header that clearly corresponds to a field key.
            """
        let response = try await session.respond(to: prompt, generating: GeneratedMapping.self)

        var mapping = ImportMapping()
        var usedFields = Set<ImportField>()
        for entry in response.content.entries {
            guard let field = resolveField(entry.field), !usedFields.contains(field),
                  let index = resolveHeaderIndex(entry.header, in: headers) else { continue }
            mapping.columns[field] = index
            usedFields.insert(field)
        }
        return mapping
    }

    // MARK: Resolution helpers

    private func resolveField(_ raw: String) -> ImportField? {
        let needle = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ImportField.allCases.first {
            $0.rawValue.lowercased() == needle || $0.displayName.lowercased() == needle
        }
    }

    private func resolveHeaderIndex(_ header: String, in headers: [String]) -> Int? {
        let needle = header.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return headers.firstIndex { $0.trimmingCharacters(in: .whitespaces).lowercased() == needle }
    }
}

// MARK: - Guided-generation DTOs

@available(macOS 26.0, *)
@Generable
private struct GeneratedRequestDetails {
    @Guide(description: "A concise 4–10 word title for the request, e.g. “Use-of-force reports 2024–2025”")
    var title: String

    @Guide(description: "The government agency the request is directed to, or empty if unclear")
    var agencyName: String

    @Guide(description: "The New Jersey municipality involved, or empty")
    var municipality: String

    @Guide(description: "The New Jersey county involved, or empty")
    var county: String

    @Guide(description: "Up to four short topical tags, e.g. “Police”, “ALPR”, “Budget”")
    var tags: [String]

    @Guide(description: "True only if the text indicates the records serve a commercial purpose")
    var isCommercialUse: Bool
}

@available(macOS 26.0, *)
@Generable
private struct GeneratedMappingEntry {
    @Guide(description: "One of the spreadsheet headers, exactly as given")
    var header: String

    @Guide(description: "One of the listed field keys, exactly as given")
    var field: String
}

@available(macOS 26.0, *)
@Generable
private struct GeneratedMapping {
    @Guide(description: "One entry per confidently mapped column")
    var entries: [GeneratedMappingEntry]
}

// MARK: - Generic AIProvider bridge

/// Exposes the on-device model through the generic `AIProvider` transport
/// so `AIServiceRegistry.isAvailable(_:)` reflects reality.
@available(macOS 26.0, *)
nonisolated final class AppleFoundationModelProvider: AIProvider {
    let id = "apple-foundation-models"
    let displayName = "Apple Intelligence (On-Device)"

    /// Only the capabilities with a real implementation behind them —
    /// letter refinement (`rewriteRequest`) and follow-up drafting
    /// (`draftFollowUp`). Advertising more would surface AI affordances
    /// that go nowhere.
    var supportedCapabilities: Set<AICapability> {
        [.rewriteRequest, .draftFollowUp]
    }

    func perform(_ request: AITaskRequest) async throws -> AITaskResponse {
        let session = LanguageModelSession(instructions: request.instruction)
        var prompt = request.input
        if !request.context.isEmpty {
            prompt += "\n\nContext:\n" + request.context.joined(separator: "\n---\n")
        }
        let response = try await session.respond(to: String(prompt.prefix(8000)))
        return AITaskResponse(output: response.content, providerID: id)
    }
}
