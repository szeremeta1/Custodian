//
//  TimelineEvent.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  An entry in a request's chronological history. Events are appended by
//  `RequestWorkflowService` as the request moves through its lifecycle,
//  and users may add custom milestones.
//

import Foundation
import SwiftData

/// The kind of milestone an event records. Raw values are persisted.
nonisolated enum TimelineEventKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case created
    case generated
    case submitted
    case acknowledged
    case extensionGranted = "extension-granted"
    case referred
    case responseReceived = "response-received"
    case partialResponse = "partial-response"
    case completed
    case noResponsiveRecords = "no-responsive-records"
    case denied
    case withdrawn
    case appealed
    case closed
    case litigation
    case statusChanged = "status-changed"
    case noteAdded = "note-added"
    case attachmentAdded = "attachment-added"
    case emailLinked = "email-linked"
    case feeRecorded = "fee-recorded"
    case custom
    /// A phone call, portal message or conversation with the agency.
    case contactLogged = "contact"
    /// A line added to the release ledger.
    case releaseRecorded = "release-recorded"
    /// A follow-up we sent the agency: a chase, a status inquiry, a
    /// request for mediation. After the due date it starts the wait for
    /// an answer (see `FollowUpPolicy`).
    case followUpSent = "follow-up-sent"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .created: "Created"
        case .generated: "Generated"
        case .submitted: "Submitted"
        case .acknowledged: "Acknowledged"
        case .extensionGranted: "Extension Granted"
        case .referred: "Referred to Another Agency"
        case .responseReceived: "Response Received"
        case .partialResponse: "Partial Response"
        case .completed: "Completed"
        case .noResponsiveRecords: "No Responsive Records"
        case .denied: "Denied"
        case .withdrawn: "Withdrawn"
        case .appealed: "Appealed"
        case .closed: "Closed"
        case .litigation: "Litigation"
        case .statusChanged: "Status Changed"
        case .noteAdded: "Note Added"
        case .attachmentAdded: "Attachment Added"
        case .emailLinked: "Email Linked"
        case .feeRecorded: "Fee Recorded"
        case .custom: "Milestone"
        case .contactLogged: "Contact"
        case .releaseRecorded: "Release Recorded"
        case .followUpSent: "Follow-Up Sent"
        }
    }

    var systemImage: String {
        switch self {
        case .created: "sparkles"
        case .generated: "doc.text"
        case .submitted: "paperplane.fill"
        case .acknowledged: "checkmark.bubble"
        case .extensionGranted: "calendar.badge.clock"
        case .referred: "arrow.triangle.branch"
        case .responseReceived: "tray.and.arrow.down.fill"
        case .partialResponse: "tray.and.arrow.down"
        case .completed: "checkmark.seal.fill"
        case .noResponsiveRecords: "questionmark.folder"
        case .denied: "xmark.octagon.fill"
        case .withdrawn: "arrow.uturn.backward.circle"
        case .appealed: "arrow.uturn.up"
        case .closed: "archivebox"
        case .litigation: "building.columns"
        case .statusChanged: "arrow.triangle.2.circlepath"
        case .noteAdded: "note.text"
        case .attachmentAdded: "paperclip"
        case .emailLinked: "envelope"
        case .feeRecorded: "dollarsign.circle"
        case .custom: "flag"
        case .contactLogged: "phone"
        case .releaseRecorded: "doc.on.doc"
        case .followUpSent: "arrowshape.turn.up.right.fill"
        }
    }

    /// Hex tint used by the timeline UI.
    var colorHex: String {
        switch self {
        case .created, .generated: "#8E8E93"
        case .submitted: "#0A84FF"
        case .acknowledged: "#64D2FF"
        case .extensionGranted: "#FF9F0A"
        case .referred: "#FFD60A"
        case .responseReceived, .partialResponse: "#5E5CE6"
        case .completed: "#30D158"
        case .noResponsiveRecords: "#66D4CF"
        case .denied: "#FF453A"
        case .withdrawn: "#98989D"
        case .appealed: "#FF375F"
        case .closed: "#98989D"
        case .litigation: "#BF5AF2"
        case .contactLogged: "#64D2FF"
        case .followUpSent: "#BF5AF2"
        case .statusChanged, .noteAdded, .attachmentAdded, .emailLinked, .feeRecorded, .custom, .releaseRecorded: "#8E8E93"
        }
    }
}

@Model
final class TimelineEvent {
    var kindRaw: String = TimelineEventKind.custom.rawValue
    var title: String = ""
    var detail: String = ""
    /// When the milestone happened (user-editable; may differ from `createdAt`).
    var occurredAt: Date = Date.now
    var createdAt: Date = Date.now
    /// The import that added this entry (V6); reverting it removes the entry.
    var importBatchID: UUID?

    // MARK: Seal (V8; written only by `TimelineSealer`)

    /// This entry's number in its request's sealed history, counted from
    /// 1. Zero until the entry is sealed.
    var sealOrder: Int = 0
    /// SHA-256 over this entry and the seal before it, in hex. Empty
    /// until the entry is sealed.
    var seal: String = ""
    /// The request's newest seal at the moment this entry was sealed.
    var previousSeal: String = ""
    var sealedAt: Date?
    /// Numbers this entry held before Custodian itself changed it and
    /// sealed it again, comma-separated.
    var supersededSealOrders: String = ""

    var request: RecordsRequest?

    init(
        kind: TimelineEventKind,
        title: String = "",
        detail: String = "",
        occurredAt: Date = .now
    ) {
        self.kindRaw = kind.rawValue
        self.title = title.isEmpty ? kind.displayName : title
        self.detail = detail
        self.occurredAt = occurredAt
    }
}

extension TimelineEvent {
    var kind: TimelineEventKind {
        get { TimelineEventKind(rawValue: kindRaw) ?? .custom }
        set { kindRaw = newValue.rawValue }
    }
}
