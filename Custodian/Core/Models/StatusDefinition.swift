//
//  StatusDefinition.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Request statuses are data, not code: `StatusDefinition` rows are seeded
//  from `BuiltInStatus` at first launch and can be renamed, recolored,
//  reordered, and extended with custom statuses in Settings. Requests store
//  only the stable `key`.
//

import Foundation
import SwiftData

/// The twelve statuses Custodian ships with. Raw values are the stable keys
/// persisted on requests — never change them.
nonisolated enum BuiltInStatus: String, CaseIterable, Codable, Sendable {
    case draft
    case readyToSubmit = "ready-to-submit"
    case submitted
    case acknowledged
    case extensionGranted = "extension-granted"
    case awaitingResponse = "awaiting-response"
    /// FOIA: the request was referred to another agency or component that
    /// originated the records; that agency responds directly. The original
    /// clock stops being the operative one, so the deadline pauses.
    case referred
    case partialResponse = "partial-response"
    case completed
    case noResponsiveRecords = "no-responsive-records"
    case denied
    case withdrawn
    case closed
    case appealed
    case litigation

    var displayName: String {
        switch self {
        case .draft: "Draft"
        case .readyToSubmit: "Ready to Submit"
        case .submitted: "Submitted"
        case .acknowledged: "Acknowledged"
        case .extensionGranted: "Extension Granted"
        case .awaitingResponse: "Awaiting Response"
        case .referred: "Referred to Another Agency"
        case .partialResponse: "Partial Response"
        case .completed: "Completed"
        case .noResponsiveRecords: "No Responsive Records"
        case .denied: "Denied"
        case .withdrawn: "Withdrawn"
        case .closed: "Closed"
        case .appealed: "Appealed"
        case .litigation: "Litigation"
        }
    }

    var colorHex: String {
        switch self {
        case .draft: "#8E8E93"
        case .readyToSubmit: "#40C8E0"
        case .submitted: "#0A84FF"
        case .acknowledged: "#64D2FF"
        case .extensionGranted: "#FF9F0A"
        case .awaitingResponse: "#5E5CE6"
        case .referred: "#FFD60A"
        case .partialResponse: "#BF5AF2"
        case .completed: "#30D158"
        case .noResponsiveRecords: "#66D4CF"
        case .denied: "#FF453A"
        case .withdrawn: "#98989D"
        case .closed: "#98989D"
        case .appealed: "#FF375F"
        case .litigation: "#AC8E68"
        }
    }

    var systemImage: String {
        switch self {
        case .draft: "pencil"
        case .readyToSubmit: "tray.and.arrow.up"
        case .submitted: "paperplane.fill"
        case .acknowledged: "checkmark.bubble"
        case .extensionGranted: "calendar.badge.clock"
        case .awaitingResponse: "hourglass"
        case .referred: "arrow.triangle.branch"
        case .partialResponse: "tray.and.arrow.down"
        case .completed: "checkmark.seal.fill"
        case .noResponsiveRecords: "questionmark.folder"
        case .denied: "xmark.octagon.fill"
        case .withdrawn: "arrow.uturn.backward.circle"
        case .closed: "archivebox"
        case .appealed: "arrow.uturn.up"
        case .litigation: "building.columns"
        }
    }

    /// Whether a request in this status still represents active work.
    var isOpen: Bool {
        switch self {
        case .completed, .noResponsiveRecords, .denied, .withdrawn, .closed: false
        default: true
        }
    }

    /// Terminal outcomes — the "how did it end" statuses that resolution
    /// statistics are computed over.
    var isResolution: Bool {
        switch self {
        case .completed, .noResponsiveRecords, .denied, .withdrawn, .closed: true
        default: false
        }
    }

    /// Whether the deadline clock should still be evaluated for this status.
    var deadlineApplies: Bool {
        switch self {
        case .submitted, .acknowledged, .extensionGranted, .awaitingResponse, .partialResponse: true
        default: false
        }
    }

    /// The timeline event kind logged when a request enters this status, if any.
    var timelineEventKind: TimelineEventKind? {
        switch self {
        case .draft, .readyToSubmit, .awaitingResponse: nil
        case .submitted: .submitted
        case .acknowledged: .acknowledged
        case .extensionGranted: .extensionGranted
        case .referred: .referred
        case .partialResponse: .partialResponse
        case .completed: .completed
        case .noResponsiveRecords: .noResponsiveRecords
        case .denied: .denied
        case .withdrawn: .withdrawn
        case .closed: .closed
        case .appealed: .appealed
        case .litigation: .litigation
        }
    }
}

@Model
final class StatusDefinition {
    /// Stable key stored on requests. Built-in keys match `BuiltInStatus` raw values.
    var key: String = ""
    var name: String = ""
    var colorHex: String = "#8E8E93"
    var systemImage: String = "circle"
    var sortOrder: Int = 0
    var isBuiltIn: Bool = false
    var isOpen: Bool = true
    var deadlineApplies: Bool = false

    init(key: String, name: String, colorHex: String, systemImage: String, sortOrder: Int, isBuiltIn: Bool, isOpen: Bool, deadlineApplies: Bool) {
        self.key = key
        self.name = name
        self.colorHex = colorHex
        self.systemImage = systemImage
        self.sortOrder = sortOrder
        self.isBuiltIn = isBuiltIn
        self.isOpen = isOpen
        self.deadlineApplies = deadlineApplies
    }

    convenience init(builtIn status: BuiltInStatus, sortOrder: Int) {
        self.init(
            key: status.rawValue,
            name: status.displayName,
            colorHex: status.colorHex,
            systemImage: status.systemImage,
            sortOrder: sortOrder,
            isBuiltIn: true,
            isOpen: status.isOpen,
            deadlineApplies: status.deadlineApplies
        )
    }
}

// MARK: - StatusCatalog

/// In-memory index over `StatusDefinition` rows. Owned by `AppEnvironment`;
/// reload after adding or removing definitions.
@MainActor
@Observable
final class StatusCatalog {
    private(set) var definitions: [StatusDefinition] = []
    private var byKey: [String: StatusDefinition] = [:]

    func load(from context: ModelContext) {
        let descriptor = FetchDescriptor<StatusDefinition>(
            sortBy: [SortDescriptor(\.sortOrder)]
        )
        definitions = (try? context.fetch(descriptor)) ?? []
        byKey = Dictionary(definitions.map { ($0.key, $0) }) { first, _ in first }
    }

    func definition(for key: String) -> StatusDefinition? {
        byKey[key]
    }

    func name(for key: String) -> String {
        byKey[key]?.name ?? BuiltInStatus(rawValue: key)?.displayName ?? key
    }

    func colorHex(for key: String) -> String {
        byKey[key]?.colorHex ?? BuiltInStatus(rawValue: key)?.colorHex ?? "#8E8E93"
    }

    func systemImage(for key: String) -> String {
        byKey[key]?.systemImage ?? BuiltInStatus(rawValue: key)?.systemImage ?? "circle"
    }

    func isOpen(_ key: String) -> Bool {
        byKey[key]?.isOpen ?? BuiltInStatus(rawValue: key)?.isOpen ?? true
    }

    func deadlineApplies(to key: String) -> Bool {
        byKey[key]?.deadlineApplies ?? BuiltInStatus(rawValue: key)?.deadlineApplies ?? false
    }

    var openKeys: Set<String> {
        Set(definitions.filter(\.isOpen).map(\.key))
    }
}
