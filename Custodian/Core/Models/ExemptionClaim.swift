//
//  ExemptionClaim.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One exemption an agency cited to withhold or redact records — the unit
//  of the exemption ledger. Claims accumulate on a request as denials and
//  redactions arrive, link to the appeal that challenged them, and carry
//  an outcome so the dashboard can compute personal win rates per
//  exemption. Codes come from the law engine's exemption catalog
//  (`PublicRecordsLaw.exemptionCatalog`) but are stored as plain strings —
//  catalogs are advisory, custodians cite what they cite.
//

import Foundation
import SwiftData

/// What ultimately happened to a claimed exemption.
nonisolated enum ExemptionOutcome: String, CaseIterable, Codable, Sendable, Identifiable {
    /// Claimed by the agency; not yet challenged or resolved.
    case pending
    /// Challenged and upheld (appeal lost on this exemption).
    case sustained
    /// Challenged and the records were released (appeal won).
    case released
    /// The agency backed off without a formal ruling (released on
    /// reconsideration, mediation, or in response to the appeal filing).
    case withdrawn

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pending: "Pending"
        case .sustained: "Sustained"
        case .released: "Released on Appeal"
        case .withdrawn: "Withdrawn by Agency"
        }
    }

    var systemImage: String {
        switch self {
        case .pending: "hourglass"
        case .sustained: "hand.raised"
        case .released: "checkmark.seal"
        case .withdrawn: "arrow.uturn.backward"
        }
    }

    /// A win from the requester's perspective.
    var isWin: Bool {
        self == .released || self == .withdrawn
    }

    /// Challenged and resolved either way.
    var isResolved: Bool {
        self != .pending
    }
}

@Model
final class ExemptionClaim {
    /// Catalog identifier, e.g. "foia-b5" or "opra-acd". Free-form codes
    /// are allowed for exemptions outside the catalog.
    var code: String = ""
    /// Display name captured at creation so the ledger reads correctly
    /// even if the catalog wording changes.
    var name: String = ""
    /// The law the exemption belongs to.
    var lawID: String = NewJerseyOPRA.lawID
    /// The custodian's stated basis, quoted from the denial letter.
    var detail: String = ""
    var claimedOn: Date = Date.now
    var outcomeRaw: String = ExemptionOutcome.pending.rawValue
    var createdAt: Date = Date.now

    var request: RecordsRequest?
    /// The appeal that challenged this claim, once one is under way.
    var appeal: Appeal?

    init(code: String = "", name: String = "", lawID: String = NewJerseyOPRA.lawID, claimedOn: Date = .now) {
        self.code = code
        self.name = name
        self.lawID = lawID
        self.claimedOn = claimedOn
    }
}

extension ExemptionClaim {
    var outcome: ExemptionOutcome {
        get { ExemptionOutcome(rawValue: outcomeRaw) ?? .pending }
        set { outcomeRaw = newValue.rawValue }
    }

    var displayName: String {
        name.isEmpty ? code : name
    }
}
