//
//  ReplyReviewModel.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Review Reply sheet's state: each reply's proposals, which of them
//  the user has ticked, and any value the user corrected first (a date
//  OCR misread, an amount). Nothing starts ticked: every change is one
//  the user chose. Applying hands the ticked proposals to
//  `ResponseIntakeService`, which writes them through the workflow.
//

import Foundation
import SwiftData

@MainActor
@Observable
final class ReplyReviewModel {
    /// One proposal as the sheet shows it.
    struct Item: Identifiable {
        let id: String
        var change: ReplyChange
        let evidence: String
        var isAccepted = false

        /// The date an extension or the agency's own estimate lands on.
        var date: Date {
            get {
                switch change {
                case .extend(let until, _): until
                case .statedDue(let date): date
                default: .now
                }
            }
            set {
                switch change {
                case .extend(_, let tierID): change = .extend(until: newValue, tierID: tierID)
                case .statedDue: change = .statedDue(newValue)
                default: break
                }
            }
        }

        var amount: Decimal {
            get {
                if case .fee(let amount, _) = change { amount } else { 0 }
            }
            set {
                if case .fee(_, let kind) = change { change = .fee(amount: newValue, kind: kind) }
            }
        }

        var feeKind: FeeKind {
            get {
                if case .fee(_, let kind) = change { kind } else { .charged }
            }
            set {
                if case .fee(let amount, _) = change { change = .fee(amount: amount, kind: newValue) }
            }
        }

        var outcome: ResponseOutcome {
            get {
                if case .respond(let outcome) = change { outcome } else { .complete }
            }
            set {
                if case .respond = change { change = .respond(newValue) }
            }
        }

        /// Pages released in full, released in part and withheld.
        var pages: ReleaseTotals {
            get {
                var totals = ReleaseTotals()
                if case .release(let inFull, let inPart, let withheld) = change {
                    totals.releasedInFull = inFull
                    totals.releasedInPart = inPart
                    totals.withheld = withheld
                }
                return totals
            }
            set {
                if case .release = change {
                    change = .release(
                        inFull: max(newValue.releasedInFull, 0),
                        inPart: max(newValue.releasedInPart, 0),
                        withheld: max(newValue.withheld, 0)
                    )
                }
            }
        }

        /// Whether the proposal can be applied as it stands: a fee needs
        /// an amount, a release at least one page.
        var isValid: Bool {
            switch change {
            case .fee(let amount, _): amount > 0
            case .release(let inFull, let inPart, let withheld): inFull + inPart + withheld > 0
            default: true
            }
        }
    }

    /// One reply and its proposals.
    struct Reply: Identifiable {
        let reading: ReplyReading
        /// The day the changes are recorded as of; the user can correct it.
        var replyDate: Date
        var items: [Item]

        var id: UUID { reading.id }
    }

    /// The replies that propose something; one that proposes nothing has
    /// nothing to review.
    var replies: [Reply]

    init(readings: [ReplyReading]) {
        replies = readings.filter { !$0.proposals.isEmpty }.map { reading in
            Reply(
                reading: reading,
                replyDate: reading.replyDate,
                items: reading.proposals.map { Item(id: $0.id, change: $0.change, evidence: $0.evidence) }
            )
        }
    }

    /// How many proposals are ticked.
    var acceptedCount: Int {
        replies.reduce(0) { $0 + $1.items.filter(\.isAccepted).count }
    }

    /// Whether Apply can run: something is ticked and every ticked
    /// proposal is complete.
    var canApply: Bool {
        acceptedCount > 0 && replies.allSatisfy { $0.items.allSatisfy { !$0.isAccepted || $0.isValid } }
    }

    /// Applies the ticked proposals, as corrected, and returns how many
    /// changes were made. Everything in the sheet has now been reviewed,
    /// so the request's waiting suggestions are cleared.
    @discardableResult
    func apply(to request: RecordsRequest, intake: ResponseIntakeService, context: ModelContext) -> Int {
        var applied = 0
        for reply in replies {
            let accepted = reply.items.filter(\.isAccepted).map {
                ReplyProposal(id: $0.id, change: $0.change, evidence: $0.evidence)
            }
            guard !accepted.isEmpty else { continue }
            var reading = reply.reading
            reading.replyDate = reply.replyDate
            applied += intake.apply(accepted, from: reading, to: request, context: context)
        }
        intake.dismissSuggestions(for: request)
        return applied
    }
}

/// How a proposal reads in the Review Reply sheet.
enum ReplyWording {
    static func title(for change: ReplyChange, lawID: String, laws: LawRegistry) -> String {
        switch change {
        case .acknowledge:
            return "Mark acknowledged"
        case .extend(let until, let tierID):
            let tier = laws.law(id: lawID)?.extensionTiers.first { $0.id == tierID }
            let reason = tier.map { ": \($0.name)" } ?? ""
            return "Record an extension to \(Formatters.date.string(from: until))\(reason)"
        case .statedDue(let date):
            return "Note the agency's own date: \(Formatters.date.string(from: date))"
        case .fee(let amount, let kind):
            return "Add a fee: \(Formatters.currencyText(amount)), \(kind.displayName.lowercased())"
        case .exemption(_, let name):
            return "Record exemption: \(name)"
        case .release(let inFull, let inPart, let withheld):
            return "Record pages: \(inFull.formatted()) in full, \(inPart.formatted()) in part, \(withheld.formatted()) withheld"
        case .respond(let outcome):
            return "Record the response: \(outcome.displayName)"
        }
    }

    static func symbol(for change: ReplyChange) -> String {
        switch change {
        case .acknowledge: "checkmark.seal"
        case .extend: "calendar.badge.clock"
        case .statedDue: "calendar"
        case .fee: "dollarsign.circle"
        case .exemption: "eye.slash"
        case .release: "doc.on.doc"
        case .respond: "tray.and.arrow.down"
        }
    }
}
