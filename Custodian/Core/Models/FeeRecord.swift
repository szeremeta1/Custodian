//
//  FeeRecord.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A single monetary entry on a request: an estimate from the agency,
//  an amount charged, a payment, a waiver, or a refund.
//

import Foundation
import SwiftData

@Model
final class FeeRecord {
    var amount: Decimal = Decimal.zero
    var kindRaw: String = FeeKind.charged.rawValue
    var note: String = ""
    var incurredAt: Date = Date.now
    var createdAt: Date = Date.now
    /// The import that added this fee (V6); reverting it removes the fee.
    var importBatchID: UUID?

    var request: RecordsRequest?

    init(amount: Decimal = .zero, kind: FeeKind = .charged, note: String = "", incurredAt: Date = .now) {
        self.amount = amount
        self.kindRaw = kind.rawValue
        self.note = note
        self.incurredAt = incurredAt
    }
}

extension FeeRecord {
    var kind: FeeKind {
        get { FeeKind(rawValue: kindRaw) ?? .charged }
        set { kindRaw = newValue.rawValue }
    }
}
