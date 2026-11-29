//
//  FeeSettlement.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Where one request's money stands: what was paid (net of refunds), what
//  is still owed, and what was waived. Settled per request, so a payment
//  on one request never offsets a charge on another. The dashboard, the
//  request detail and exports all read this one rule, so paid figures can
//  never disagree.
//

import Foundation

nonisolated struct FeeSettlement: Sendable, Equatable {
    /// Payments, less anything refunded.
    var paid: Decimal
    /// Charges not yet covered by a payment or a waiver.
    var outstanding: Decimal
    var waived: Decimal

    static let zero = FeeSettlement(paid: .zero, outstanding: .zero, waived: .zero)

    /// Always paid + outstanding + waived, so the three add up by construction.
    var billed: Decimal { paid + outstanding + waived }

    init(paid: Decimal, outstanding: Decimal, waived: Decimal) {
        self.paid = paid
        self.outstanding = outstanding
        self.waived = waived
    }

    /// A refund hands back money for a charge that was reduced, so it
    /// lowers both what was paid and what was charged. Waivers settle a
    /// charge just as a payment does. Estimates never count.
    init(charged: Decimal, paid: Decimal, waived: Decimal, refunded: Decimal) {
        let netPaid = max(paid - refunded, 0)
        let netCharged = max(charged - refunded, 0)
        self.init(
            paid: netPaid,
            outstanding: max(netCharged - netPaid - waived, 0),
            waived: waived
        )
    }

    static func + (lhs: FeeSettlement, rhs: FeeSettlement) -> FeeSettlement {
        FeeSettlement(
            paid: lhs.paid + rhs.paid,
            outstanding: lhs.outstanding + rhs.outstanding,
            waived: lhs.waived + rhs.waived
        )
    }
}

extension RecordsRequest {
    var feeSettlement: FeeSettlement {
        FeeSettlement(
            charged: feeTotal(.charged),
            paid: feeTotal(.paid),
            waived: feeTotal(.waived),
            refunded: feeTotal(.refunded)
        )
    }
}
