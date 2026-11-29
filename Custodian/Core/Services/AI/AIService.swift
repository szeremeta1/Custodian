//
//  AIService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Architecture only — no AI ships in Version 1. These protocols define
//  the seams where future capabilities plug in (Anthropic, OpenAI, or a
//  local model) without touching feature code:
//
//    • `DocumentComposing` (RequestGeneratorService) — AI-assisted drafting
//    • `OCRProviding` (OCRService) — AI-enhanced text recognition
//    • `AIProvider` (here) — the raw completion transport
//
//  Feature code asks `AIServiceRegistry` for a capability; if no provider
//  is registered the feature simply isn't offered in the UI.
//

import Foundation

/// A discrete AI capability the product may offer someday. Stable raw
/// values — they will end up in preferences.
nonisolated enum AICapability: String, CaseIterable, Sendable {
    case summarizeResponse = "summarize-response"
    case rewriteRequest = "rewrite-request"
    case draftFollowUp = "draft-follow-up"
    case draftAppeal = "draft-appeal"
    case detectMissingRecords = "detect-missing-records"
    case summarizePDF = "summarize-pdf"
    case enhanceOCR = "enhance-ocr"
    case detectDuplicates = "detect-duplicates"
}

/// A provider-agnostic completion request. Kept deliberately minimal;
/// provider-specific tuning belongs inside the provider.
nonisolated struct AITaskRequest: Sendable {
    var capability: AICapability
    var instruction: String
    var input: String
    /// Optional grounding documents (e.g. OCR text of a response letter).
    var context: [String] = []
}

nonisolated struct AITaskResponse: Sendable {
    var output: String
    var providerID: String
}

/// The transport contract a future Anthropic / OpenAI / local-LLM adapter
/// implements. Everything is async and Sendable so providers can run
/// off the main actor.
nonisolated protocol AIProvider: Sendable {
    var id: String { get }
    var displayName: String { get }
    var supportedCapabilities: Set<AICapability> { get }

    func perform(_ request: AITaskRequest) async throws -> AITaskResponse
}

nonisolated enum AIServiceError: Error {
    case noProviderAvailable(AICapability)
}

/// Registry consulted by feature code. Empty in Version 1 — every AI entry
/// point checks `isAvailable` and stays hidden until a provider exists.
@MainActor
@Observable
final class AIServiceRegistry {
    private(set) var providers: [any AIProvider] = []

    /// The provider preference order; first match wins.
    func register(_ provider: any AIProvider) {
        providers.append(provider)
    }

    func provider(for capability: AICapability) -> (any AIProvider)? {
        providers.first { $0.supportedCapabilities.contains(capability) }
    }

    func isAvailable(_ capability: AICapability) -> Bool {
        provider(for: capability) != nil
    }

    func perform(_ request: AITaskRequest) async throws -> AITaskResponse {
        guard let provider = provider(for: request.capability) else {
            throw AIServiceError.noProviderAvailable(request.capability)
        }
        return try await provider.perform(request)
    }
}
