//
//  FollowUpChannel.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  How a follow-up went to the agency, for the timeline entry that
//  records it (`RequestWorkflowService.logFollowUp`). Raw values are
//  assistant arguments: append-only.
//

import Foundation

nonisolated enum FollowUpChannel: String, CaseIterable, Identifiable, Sendable {
    case email
    case portal
    case phone
    case letter
    /// A request for mediation (OGIS, the GRC's mediation program).
    case mediation
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .email: "Email"
        case .portal: "Portal"
        case .phone: "Phone"
        case .letter: "Letter"
        case .mediation: "Mediation Request"
        case .other: "Other"
        }
    }
}
