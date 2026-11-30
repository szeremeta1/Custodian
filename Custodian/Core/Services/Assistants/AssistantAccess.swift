//
//  AssistantAccess.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What AI assistants may do with the library: the user's choice in
//  Settings → Assistants, as one value the tool layer checks before every
//  call. Off unless the user turns it on; read only until they choose
//  otherwise.
//

import Foundation

/// How far assistants may go once access is on. Raw values are stored in
/// preferences: never change one.
nonisolated enum AssistantAccessMode: String, CaseIterable, Identifiable, Sendable, Codable {
    case readOnly = "read-only"
    case readWrite = "read-write"
    /// Every change waits for the user to approve it.
    case confirmWrites = "confirm-writes"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .readOnly: "Read Only"
        case .readWrite: "Read and Make Changes"
        case .confirmWrites: "Read, and Make Changes I Approve"
        }
    }

    var summary: String {
        switch self {
        case .readOnly: "Assistants can look up requests, deadlines, agencies and documents, but can't change anything."
        case .readWrite: "Assistants can also record responses, fees, notes and status changes. Every change is logged and can be undone."
        case .confirmWrites: "Assistants can propose changes; each one waits for you to allow it, and is refused if you don't answer within two minutes."
        }
    }

    var allowsWrites: Bool { self != .readOnly }
}

/// The access rule in force at one moment.
nonisolated struct AssistantAccessPolicy: Sendable, Equatable {
    var isEnabled: Bool
    var mode: AssistantAccessMode
    /// Nil: every workspace. Otherwise the workspace ids (see
    /// `AssistantModelID`) assistants may see and change.
    var allowedWorkspaceIDs: Set<String>?
    /// With a workspace list in force, whether requests that belong to no
    /// workspace are allowed too.
    var allowsRequestsWithoutWorkspace: Bool

    static let disabled = AssistantAccessPolicy(
        isEnabled: false, mode: .readOnly, allowedWorkspaceIDs: nil, allowsRequestsWithoutWorkspace: true
    )

    /// Whether a request in the workspace with this id (nil: none) is in
    /// scope.
    func allowsWorkspace(id: String?) -> Bool {
        guard let allowed = allowedWorkspaceIDs else { return true }
        guard let id else { return allowsRequestsWithoutWorkspace }
        return allowed.contains(id)
    }
}
