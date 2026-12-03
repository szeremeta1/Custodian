//
//  AssistantModelID.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Stable ids for what assistants see. Requests carry their own `uid`;
//  the other records have only SwiftData's store identity, which is
//  stable for a saved record but long and opaque, so assistants get a
//  short digest of it ("agency-3f9a1c0b2e7d") and Custodian finds the
//  record again by computing the same digest. The libraries this serves
//  hold hundreds of records, not millions, so the scan is instant.
//

import CryptoKit
import Foundation
import SwiftData

nonisolated enum AssistantModelID {
    /// The id of a saved record, prefixed with its kind. Unsaved records
    /// have temporary identities, so only call this after a save.
    static func id(prefix: String, for identifier: PersistentIdentifier) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(identifier)) ?? Data("\(identifier)".utf8)
        let digest = SHA256.hash(data: data).prefix(6).map { String(format: "%02x", $0) }.joined()
        return "\(prefix)-\(digest)"
    }

    /// A short, stable digest of any value, for versions.
    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}

extension Workspace {
    var assistantID: String { AssistantModelID.id(prefix: "workspace", for: persistentModelID) }
}

extension Agency {
    var assistantID: String { AssistantModelID.id(prefix: "agency", for: persistentModelID) }
}

extension Contact {
    var assistantID: String { AssistantModelID.id(prefix: "contact", for: persistentModelID) }
}

extension FeeRecord {
    var assistantID: String { AssistantModelID.id(prefix: "fee", for: persistentModelID) }
}

extension Note {
    var assistantID: String { AssistantModelID.id(prefix: "note", for: persistentModelID) }
}

extension Attachment {
    var assistantID: String { AssistantModelID.id(prefix: "attachment", for: persistentModelID) }
}

extension EmailMessage {
    var assistantID: String { AssistantModelID.id(prefix: "email", for: persistentModelID) }
}

extension RequestLink {
    var assistantID: String { AssistantModelID.id(prefix: "link", for: persistentModelID) }
}

extension ReleaseEntry {
    var assistantID: String { AssistantModelID.id(prefix: "release", for: persistentModelID) }
}

extension TimelineEvent {
    var assistantID: String { AssistantModelID.id(prefix: "event", for: persistentModelID) }
}
