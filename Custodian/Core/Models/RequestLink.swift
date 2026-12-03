//
//  RequestLink.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A typed link between two requests (V9): a follow-up, a resubmission,
//  a narrowed version or an appeal of an earlier request, the same ask
//  sent to another agency, or simply a related request. The link runs
//  from the later request (`source`) to the one it builds on (`target`);
//  both requests show it, each from its own side.
//

import Foundation
import SwiftData

/// How two requests are connected. Raw values are stored: append only.
nonisolated enum RequestLinkKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case followUp = "follow-up"
    case resubmission
    case narrowed
    case appeal
    case sameRequest = "same-request"
    case related

    var id: String { rawValue }

    /// Read from the later request: "Follow-up of <the earlier one>".
    var displayName: String {
        switch self {
        case .followUp: "Follow-up of"
        case .resubmission: "Resubmission of"
        case .narrowed: "Narrowed version of"
        case .appeal: "Appeal of"
        case .sameRequest: "Same request as"
        case .related: "Related to"
        }
    }

    /// Read from the earlier request: "Followed up by <the later one>".
    var inverseDisplayName: String {
        switch self {
        case .followUp: "Followed up by"
        case .resubmission: "Resubmitted as"
        case .narrowed: "Narrowed as"
        case .appeal: "Appealed in"
        case .sameRequest: "Same request as"
        case .related: "Related to"
        }
    }

    /// Whether the link reads the same from both ends.
    var isSymmetric: Bool {
        self == .sameRequest || self == .related
    }

    var systemImage: String {
        switch self {
        case .followUp: "arrowshape.turn.up.right"
        case .resubmission: "arrow.clockwise"
        case .narrowed: "arrow.down.right.and.arrow.up.left"
        case .appeal: "arrow.uturn.up"
        case .sameRequest: "equal.circle"
        case .related: "link"
        }
    }
}

@Model
final class RequestLink {
    var uid: UUID = UUID()
    var kindRaw: String = RequestLinkKind.related.rawValue
    /// Why the two are linked, in the user's words. Optional.
    var note: String = ""
    var createdAt: Date = Date.now

    /// The later request: the follow-up, resubmission or appeal.
    var source: RecordsRequest?
    /// The request it builds on.
    var target: RecordsRequest?

    init(kind: RequestLinkKind = .related, note: String = "") {
        self.kindRaw = kind.rawValue
        self.note = note
    }
}

extension RequestLink {
    var kind: RequestLinkKind {
        get { RequestLinkKind(rawValue: kindRaw) ?? .related }
        set { kindRaw = newValue.rawValue }
    }
}

/// One link as a request sees it: the other request, and the wording
/// from this side ("Follow-up of" on one end, "Followed up by" on the
/// other).
nonisolated struct LinkedRequest: Identifiable {
    let link: RequestLink
    let other: RecordsRequest
    /// True when the request looking is the link's source.
    let isOutgoing: Bool

    var id: PersistentIdentifier { link.persistentModelID }

    var label: String {
        isOutgoing ? link.kind.displayName : link.kind.inverseDisplayName
    }
}

extension RecordsRequest {
    /// Every link this request has, from either end, oldest request
    /// first so a chain reads in the order it happened. A link whose
    /// other request is gone is left out.
    var linkedRequests: [LinkedRequest] {
        let outgoing = (linksOut ?? []).compactMap { link in
            link.target.map { LinkedRequest(link: link, other: $0, isOutgoing: true) }
        }
        let incoming = (linksIn ?? []).compactMap { link in
            link.source.map { LinkedRequest(link: link, other: $0, isOutgoing: false) }
        }
        return (outgoing + incoming).sorted {
            let left = $0.other.submittedAt ?? $0.other.createdAt
            let right = $1.other.submittedAt ?? $1.other.createdAt
            return left == right ? $0.link.createdAt < $1.link.createdAt : left < right
        }
    }

    /// The link between this request and `other`, in either direction.
    func link(with other: RecordsRequest) -> RequestLink? {
        (linksOut ?? []).first { $0.target === other } ?? (linksIn ?? []).first { $0.source === other }
    }
}
