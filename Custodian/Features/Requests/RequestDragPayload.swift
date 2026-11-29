//
//  RequestDragPayload.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What a dragged request carries: the requests' stable identities as
//  text with a Custodian prefix, so a drop target can tell its own drags
//  from any other dropped text.
//

import Foundation

nonisolated enum RequestDragPayload {
    private static let prefix = "custodian-requests:"

    /// The drag text for these requests' identities.
    static func encode(_ uids: [UUID]) -> String {
        prefix + uids.map(\.uuidString).joined(separator: ",")
    }

    /// The identities in a drag, or none when the text isn't a request drag.
    static func decode(_ text: String) -> [UUID] {
        guard text.hasPrefix(prefix) else { return [] }
        return text.dropFirst(prefix.count).split(separator: ",").compactMap { UUID(uuidString: String($0)) }
    }
}
