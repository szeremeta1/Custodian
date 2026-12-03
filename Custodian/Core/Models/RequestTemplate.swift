//
//  RequestTemplate.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reusable request and certification language. Body text may contain
//  {{TOKEN}} placeholders resolved by `TemplateRenderer` at generation time.
//

import Foundation
import SwiftData

/// What a template produces. Raw values are persisted.
nonisolated enum TemplateKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case requestLetter = "request-letter"
    case certification
    case followUp = "follow-up"
    case appeal
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .requestLetter: "Request Letter"
        case .certification: "Certification"
        case .followUp: "Follow-Up"
        case .appeal: "Appeal"
        case .other: "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .requestLetter: "doc.text"
        case .certification: "checkmark.seal"
        case .followUp: "arrowshape.turn.up.left"
        case .appeal: "arrow.uturn.up"
        case .other: "doc"
        }
    }
}

@Model
final class RequestTemplate {
    var name: String = ""
    var summary: String = ""
    var kindRaw: String = TemplateKind.requestLetter.rawValue
    var bodyText: String = ""
    /// Identifier of the law this template is written for (see `LawRegistry`).
    var lawID: String = NewJerseyOPRA.lawID
    /// Built-in templates are seeded at first launch and may be edited but not deleted.
    var isBuiltIn: Bool = false
    /// Stable identity for built-ins so app updates can gap-fill new
    /// templates without duplicating (or overwriting) user-edited ones.
    /// Empty for user-created templates.
    var builtInIdentifier: String = ""

    var createdAt: Date = Date.now
    var updatedAt: Date = Date.now

    /// Optional agency this template is tailored to.
    var agency: Agency?

    init(
        name: String = "",
        summary: String = "",
        kind: TemplateKind = .requestLetter,
        bodyText: String = "",
        lawID: String = NewJerseyOPRA.lawID,
        isBuiltIn: Bool = false
    ) {
        self.name = name
        self.summary = summary
        self.kindRaw = kind.rawValue
        self.bodyText = bodyText
        self.lawID = lawID
        self.isBuiltIn = isBuiltIn
    }
}

extension RequestTemplate {
    /// The `lawID` of a template written for every law: its law-specific
    /// wording comes from {{LAW_NAME}}-style tokens that the generator
    /// fills from the request's law. Persisted; never change it.
    static let anyLawID = "any-law"

    /// Whether this template is written for every law rather than one.
    var appliesToAnyLaw: Bool { lawID == Self.anyLawID }

    var kind: TemplateKind {
        get { TemplateKind(rawValue: kindRaw) ?? .other }
        set { kindRaw = newValue.rawValue }
    }

    var displayName: String {
        name.isEmpty ? "Untitled Template" : name
    }
}
