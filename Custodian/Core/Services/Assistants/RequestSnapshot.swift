//
//  RequestSnapshot.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Everything about one request an assistant's change can touch, frozen
//  at a moment. Three things come from it, so they can never disagree:
//
//  - the request's **version**, a digest an assistant passes back as
//    `expected_version`, so a change made against stale data is refused;
//  - the **diff** of a change (before → after), shown in the Activity log;
//  - **undo**: restoring the before-snapshot puts back every field and
//    removes the rows (timeline entries, fees, notes, files) the change
//    added — but only while the request still matches the after-snapshot,
//    so undo never overwrites an edit made since.
//

import Foundation
import SwiftData

struct RequestSnapshot: Codable, Equatable {
    var uid: UUID
    var strings: [String: String]
    /// Absent key: the date is nil.
    var dates: [String: Date]
    var bools: [String: Bool]
    var workspace: PersistentIdentifier?
    var agency: PersistentIdentifier?
    var tags: [PersistentIdentifier]
    /// Child rows by kind ("events", "fees", …), sorted.
    var children: [String: [PersistentIdentifier]]
    var updatedAt: Date

    // Names, for the diff only; never part of the version.
    var workspaceName: String?
    var agencyName: String?
    var tagNames: [String]

    // MARK: Fields

    /// Every scalar field, with the name assistants and the Activity log
    /// use for it. Register bookkeeping is included so a restore is
    /// complete, even though no tool writes it.
    static let stringFields: [(name: String, keyPath: ReferenceWritableKeyPath<RecordsRequest, String>)] = [
        ("title", \.title), ("request_text", \.requestText), ("law", \.lawID), ("status", \.statusKey),
        ("custodian_name", \.custodianName), ("municipality", \.municipality), ("county", \.county),
        ("submission_method", \.submissionMethodRaw), ("confirmation_number", \.confirmationNumber),
        ("extension_tier", \.extensionTierID), ("assigned_to", \.assignedTo),
        ("records_received_summary", \.recordsReceivedSummary), ("reference_url", \.referenceURLString),
        ("fee_category", \.feeCategoryRaw), ("register_id", \.registerID), ("channel_detail", \.channelDetail),
        ("recipient", \.recipient), ("request_type", \.requestTypeRaw), ("request_kind", \.requestKindRaw),
        ("topic", \.topic), ("identifiers", \.identifiers), ("register_status_note", \.registerStatusNote),
        ("file_references", \.fileReferences), ("related_register_ids", \.relatedRegisterIDs),
        ("register_synced_status", \.registerSyncedStatusKey),
    ]

    static let dateFields: [(name: String, keyPath: ReferenceWritableKeyPath<RecordsRequest, Date?>)] = [
        ("filed_date", \.submittedAt), ("statutory_due_date", \.statutoryDueAt),
        ("extended_due_date", \.extendedDueAt), ("deadline_override", \.overrideDueAt),
        ("extension_notice_date", \.extensionNoticeOn), ("acknowledged_date", \.acknowledgedAt),
        ("completed_date", \.completedAt), ("last_reply_date", \.lastReplyAt),
        ("agency_stated_due_date", \.agencyStatedDueAt), ("follow_up_date", \.followUpOverrideAt),
        ("register_synced_at", \.registerSyncedAt), ("archived_date", \.archivedAt),
    ]

    static let boolFields: [(name: String, keyPath: ReferenceWritableKeyPath<RecordsRequest, Bool>)] = [
        ("commercial_use", \.isCommercialUse), ("expedited_requested", \.expeditedRequested),
    ]

    // MARK: Capture

    init(_ request: RecordsRequest) {
        uid = request.uid
        strings = Dictionary(uniqueKeysWithValues: Self.stringFields.map { ($0.name, request[keyPath: $0.keyPath]) })
        dates = Dictionary(uniqueKeysWithValues: Self.dateFields.compactMap { field in
            request[keyPath: field.keyPath].map { (field.name, $0) }
        })
        bools = Dictionary(uniqueKeysWithValues: Self.boolFields.map { ($0.name, request[keyPath: $0.keyPath]) })
        workspace = request.workspace?.persistentModelID
        agency = request.agency?.persistentModelID
        let tagList = request.tagList.sorted { $0.name < $1.name }
        tags = Self.sortedIDs(tagList.map(\.persistentModelID))
        children = [
            "events": Self.sortedIDs(request.eventList.map(\.persistentModelID)),
            "notes": Self.sortedIDs(request.noteList.map(\.persistentModelID)),
            "fees": Self.sortedIDs(request.feeList.map(\.persistentModelID)),
            "attachments": Self.sortedIDs(request.attachmentList.map(\.persistentModelID)),
            "emails": Self.sortedIDs(request.emailList.map(\.persistentModelID)),
            "appeals": Self.sortedIDs(request.appealList.map(\.persistentModelID)),
            "exemptions": Self.sortedIDs(request.exemptionList.map(\.persistentModelID)),
        ]
        updatedAt = request.updatedAt
        workspaceName = request.workspace?.displayName
        agencyName = request.agency?.displayName
        tagNames = tagList.map(\.displayName)
    }

    private static func sortedIDs(_ ids: [PersistentIdentifier]) -> [PersistentIdentifier] {
        ids.map { (key: AssistantModelID.id(prefix: "", for: $0), id: $0) }
            .sorted { $0.key < $1.key }
            .map(\.id)
    }

    // MARK: Version

    /// A digest of the request's state. Any change to a field, a
    /// relationship or a child list changes it; the modification stamp
    /// and display names don't.
    var version: String {
        var stripped = self
        stripped.updatedAt = .distantPast
        stripped.workspaceName = nil
        stripped.agencyName = nil
        stripped.tagNames = []
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = (try? encoder.encode(stripped)) ?? Data()
        return "v-" + AssistantModelID.digest(data)
    }

    // MARK: Diff

    /// What changed between two snapshots of the same request, in field
    /// order, readable by a person.
    static func changes(from before: RequestSnapshot?, to after: RequestSnapshot?) -> [AssistantChange] {
        guard let after else { return [] }
        guard let before else { return [AssistantChange(field: "request", before: "", after: "created")] }
        var changes: [AssistantChange] = []
        for field in stringFields where before.strings[field.name] != after.strings[field.name] {
            changes.append(AssistantChange(field: field.name, before: before.strings[field.name] ?? "", after: after.strings[field.name] ?? ""))
        }
        for field in dateFields where before.dates[field.name] != after.dates[field.name] {
            changes.append(AssistantChange(
                field: field.name,
                before: before.dates[field.name].map(AssistantDates.dayString) ?? "",
                after: after.dates[field.name].map(AssistantDates.dayString) ?? ""
            ))
        }
        for field in boolFields where before.bools[field.name] != after.bools[field.name] {
            changes.append(AssistantChange(
                field: field.name,
                before: before.bools[field.name].map { $0 ? "yes" : "no" } ?? "",
                after: after.bools[field.name].map { $0 ? "yes" : "no" } ?? ""
            ))
        }
        if before.workspace != after.workspace {
            changes.append(AssistantChange(field: "workspace", before: before.workspaceName ?? "No Workspace", after: after.workspaceName ?? "No Workspace"))
        }
        if before.agency != after.agency {
            changes.append(AssistantChange(field: "agency", before: before.agencyName ?? "", after: after.agencyName ?? ""))
        }
        if before.tags != after.tags {
            changes.append(AssistantChange(field: "tags", before: before.tagNames.joined(separator: ", "), after: after.tagNames.joined(separator: ", ")))
        }
        for kind in after.children.keys.sorted() {
            let old = Set(before.children[kind] ?? [])
            let new = Set(after.children[kind] ?? [])
            let added = new.subtracting(old).count
            let removed = old.subtracting(new).count
            if added > 0 || removed > 0 {
                changes.append(AssistantChange(
                    field: kind,
                    before: "\(old.count)",
                    after: "\(new.count)" + (added > 0 ? " (+\(added))" : "") + (removed > 0 ? " (−\(removed))" : "")
                ))
            }
        }
        return changes
    }

    /// Child rows present in `after` but not in `self`, by kind.
    func childrenAdded(in after: RequestSnapshot) -> [String: Set<PersistentIdentifier>] {
        var added: [String: Set<PersistentIdentifier>] = [:]
        for (kind, ids) in after.children {
            let new = Set(ids).subtracting(children[kind] ?? [])
            if !new.isEmpty { added[kind] = new }
        }
        return added
    }
}

/// One line of a change: a field and its value before and after.
nonisolated struct AssistantChange: Codable, Equatable, Sendable, Identifiable {
    var field: String
    var before: String
    var after: String

    var id: String { field }

    /// "Status", "Filed Date": the field name for people.
    var displayField: String {
        field.split(separator: "_").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }
}

/// Dates as assistants see them: calendar days ("2026-11-30") in the
/// user's time zone, and ISO 8601 timestamps for moments.
nonisolated enum AssistantDates {
    static func dayString(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }

    static func timestamp(_ date: Date) -> String {
        date.formatted(.iso8601)
    }

    /// Parses "2026-11-30" (noon that day, local time, so no time-zone or
    /// daylight-saving edge can move it to another day) or a full ISO 8601
    /// timestamp. Nil for anything else.
    static func parse(_ text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let parts = trimmed.split(separator: "-")
        if parts.count == 3, trimmed.count == 10,
           let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]) {
            var components = DateComponents(year: year, month: month, day: day, hour: 12)
            components.calendar = Calendar.current
            guard components.isValidDate, let date = components.date else { return nil }
            return date
        }
        if let date = try? Date(trimmed, strategy: .iso8601) { return date }
        return nil
    }
}
