//
//  AssistantRows.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What an assistant's change did to records other than the request's own
//  fields, kept in the Activity log so Undo can take it back precisely:
//
//  - **edits**: a field of one record (an attachment's name, an appeal's
//    docket, an agency's phone) from one value to another;
//  - **created** records that aren't a request's children (an agency, a
//    contact, a workspace);
//  - **removed** records, with every field, so Undo can recreate them
//    (and the file Custodian set aside for them);
//  - **touched** records: anything the change read or changed, so an
//    earlier change that made them can tell it now has something
//    depending on it.
//
//  Fields travel as text, one rule per type, so a record can be written
//  into the log and read back exactly.
//

import Foundation
import SwiftData

// MARK: - Field values

/// A record's fields as text, keyed by name. A key that's present with
/// no value is a nil field; a key that's absent isn't being set.
nonisolated struct AssistantRowFields: Codable, Equatable, Sendable {
    var values: [String: String?] = [:]

    subscript(key: String) -> String? {
        get { values[key] ?? nil }
        set { values[key] = .some(newValue) }
    }

    /// Whether the field is part of this set (as a value or as nil).
    func has(_ key: String) -> Bool { values.keys.contains(key) }

    /// Only the named field, for applying one edit.
    static func single(_ key: String, _ value: String?) -> AssistantRowFields {
        var fields = AssistantRowFields()
        fields[key] = value
        return fields
    }

    mutating func set(_ key: String, _ value: String) { self[key] = value }
    mutating func set(_ key: String, _ value: Date?) { self[key] = value.map { String($0.timeIntervalSinceReferenceDate) } }
    mutating func set(_ key: String, _ value: Date) { self[key] = String(value.timeIntervalSinceReferenceDate) }
    mutating func set(_ key: String, _ value: Bool) { self[key] = value ? "true" : "false" }
    mutating func set(_ key: String, _ value: Int) { self[key] = String(value) }
    mutating func set(_ key: String, _ value: Int64) { self[key] = String(value) }
    mutating func set(_ key: String, _ value: Decimal) { self[key] = "\(value)" }
    mutating func set(_ key: String, _ value: UUID?) { self[key] = value?.uuidString }
    mutating func set(_ key: String, _ value: Data?) { self[key] = value?.base64EncodedString() }

    func string(_ key: String) -> String { self[key] ?? "" }
    func date(_ key: String) -> Date? { self[key].flatMap(Double.init).map(Date.init(timeIntervalSinceReferenceDate:)) }
    func bool(_ key: String) -> Bool { self[key] == "true" }
    func int(_ key: String) -> Int { self[key].flatMap { Int($0) } ?? 0 }
    func int64(_ key: String) -> Int64 { self[key].flatMap { Int64($0) } ?? 0 }
    func decimal(_ key: String) -> Decimal { self[key].flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } ?? 0 }
    func uuid(_ key: String) -> UUID? { self[key].flatMap(UUID.init(uuidString:)) }
    func data(_ key: String) -> Data? { self[key].flatMap { Data(base64Encoded: $0) } }
}

/// One field of one record, before and after a change.
nonisolated struct AssistantRowEdit: Codable, Equatable, Sendable {
    var kind: String
    var id: String
    var field: String
    var before: String?
    var after: String?
}

/// A record a change removed, kept whole so Undo can bring it back.
nonisolated struct AssistantRemovedRow: Codable, Equatable, Sendable {
    var kind: String
    var id: String
    var fields: AssistantRowFields
    /// The request it belonged to, if any.
    var requestUID: UUID?
    /// Where its file waits, for an attachment or email (see
    /// `AttachmentStore.setAside`).
    var heldPath: String?
}

/// Everything a change did beyond the request's own fields.
nonisolated struct AssistantChangeEffects: Codable, Equatable, Sendable {
    var touched: [String] = []
    var created: [String] = []
    var removed: [AssistantRemovedRow] = []
    var edits: [AssistantRowEdit] = []
    /// Settings changed (kind "setting", id the setting's name).
    var settings: [AssistantRowEdit] = []

    var isEmpty: Bool {
        touched.isEmpty && created.isEmpty && removed.isEmpty && edits.isEmpty && settings.isEmpty
    }

    /// Every record id this change involved.
    var involvedIDs: Set<String> {
        Set(touched).union(created).union(removed.map(\.id)).union(edits.map(\.id))
    }
}

/// Collects a change's effects while it runs. A tool gets one when it's
/// prepared and fills it in as it works; the hub keeps the result.
@MainActor
final class AssistantChangeRecorder {
    private(set) var effects = AssistantChangeEffects()
    private var watched: [(kind: String, id: String, before: AssistantRowFields, row: any AssistantRow)] = []
    /// Records made by the change; their ids are read once they're saved.
    private var made: [any AssistantRow] = []

    func touch(_ id: String) {
        if !effects.touched.contains(id) { effects.touched.append(id) }
    }

    func created(_ row: some AssistantRow) {
        made.append(row)
    }

    func removed(_ row: some AssistantRow, heldPath: String? = nil) {
        effects.removed.append(AssistantRemovedRow(
            kind: type(of: row).rowKind, id: row.assistantID, fields: row.rowFields,
            requestUID: row.owningRequestUID, heldPath: heldPath
        ))
    }

    /// Records a removal described ahead of time.
    func appendRemoved(_ row: AssistantRemovedRow) {
        effects.removed.append(row)
    }

    /// Remembers a record's fields before the change edits it.
    func watch(_ row: some AssistantRow) {
        touch(row.assistantID)
        watched.append((type(of: row).rowKind, row.assistantID, row.rowFields, row))
    }

    func setting(_ name: String, before: String, after: String) {
        guard before != after else { return }
        effects.settings.append(AssistantRowEdit(kind: "setting", id: name, field: name, before: before, after: after))
    }

    /// Diffs the watched records against how they are now.
    func finish() -> AssistantChangeEffects {
        for row in made where !row.isDeleted && !effects.created.contains(row.assistantID) {
            effects.created.append(row.assistantID)
        }
        made = []
        for item in watched {
            guard !item.row.isDeleted else { continue }
            let after = item.row.rowFields
            let keys = Set(item.before.values.keys).union(after.values.keys).sorted()
            for key in keys where item.before[key] != after[key] {
                effects.edits.append(AssistantRowEdit(kind: item.kind, id: item.id, field: key, before: item.before[key], after: after[key]))
            }
        }
        watched = []
        return effects
    }
}

// MARK: - Records as rows

/// A record an assistant can edit, remove and have put back.
@MainActor
protocol AssistantRow: PersistentModel {
    static var rowKind: String { get }
    var assistantID: String { get }
    /// Every stored field, relationships to non-request records as ids.
    var rowFields: AssistantRowFields { get }
    /// Sets the fields present in `fields`; relationships are resolved
    /// by `AssistantRowRestorer`.
    func apply(_ fields: AssistantRowFields)
    /// The request this record belongs to, if it's a request's child.
    var owningRequestUID: UUID? { get }
}

extension AssistantRow {
    var owningRequestUID: UUID? { nil }
}

extension Attachment: AssistantRow {
    static var rowKind: String { "attachment" }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("file_name", fileName); f.set("relative_path", relativePath); f.set("bookmark", bookmarkData)
        f.set("storage_mode", storageModeRaw); f.set("content_type", contentTypeIdentifier); f.set("bytes", byteCount)
        f.set("added", addedAt); f.set("ocr_text", ocrText); f.set("ocr_state", ocrStateRaw); f.set("sha256", sha256)
        f.set("original_file_name", originalFileName); f.set("document_kind", documentKindRaw)
        f.set("import_batch", importBatchID); f.set("original_modified", originalModifiedAt)
        f.set("needs_review", needsReview); f.set("match_note", matchNote)
        f.set("request_id", request?.uid.uuidString ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("file_name") { fileName = f.string("file_name") }
        if f.has("relative_path") { relativePath = f.string("relative_path") }
        if f.has("bookmark") { bookmarkData = f.data("bookmark") }
        if f.has("storage_mode") { storageModeRaw = f.string("storage_mode") }
        if f.has("content_type") { contentTypeIdentifier = f.string("content_type") }
        if f.has("bytes") { byteCount = f.int64("bytes") }
        if f.has("added"), let added = f.date("added") { addedAt = added }
        if f.has("ocr_text") { ocrText = f.string("ocr_text") }
        if f.has("ocr_state") { ocrStateRaw = f.string("ocr_state") }
        if f.has("sha256") { sha256 = f.string("sha256") }
        if f.has("original_file_name") { originalFileName = f.string("original_file_name") }
        if f.has("document_kind") { documentKindRaw = f.string("document_kind") }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
        if f.has("original_modified") { originalModifiedAt = f.date("original_modified") }
        if f.has("needs_review") { needsReview = f.bool("needs_review") }
        if f.has("match_note") { matchNote = f.string("match_note") }
        if f.has("request_id") { request = AssistantRowRestorer.request(uidText: f.string("request_id"), in: modelContext) }
    }
}

extension EmailMessage: AssistantRow {
    static var rowKind: String { "email" }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("subject", subject); f.set("sender", sender); f.set("recipients", recipients); f.set("sent", sentAt)
        f.set("body_preview", bodyPreview); f.set("direction", directionRaw); f.set("relative_path", storedFileRelativePath)
        f.set("added", addedAt); f.set("message_id", messageID); f.set("in_reply_to", inReplyTo)
        f.set("references", references); f.set("sha256", sha256); f.set("import_batch", importBatchID)
        f.set("request_id", request?.uid.uuidString ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("subject") { subject = f.string("subject") }
        if f.has("sender") { sender = f.string("sender") }
        if f.has("recipients") { recipients = f.string("recipients") }
        if f.has("sent") { sentAt = f.date("sent") }
        if f.has("body_preview") { bodyPreview = f.string("body_preview") }
        if f.has("direction") { directionRaw = f.string("direction") }
        if f.has("relative_path") { storedFileRelativePath = f.string("relative_path") }
        if f.has("added"), let added = f.date("added") { addedAt = added }
        if f.has("message_id") { messageID = f.string("message_id") }
        if f.has("in_reply_to") { inReplyTo = f.string("in_reply_to") }
        if f.has("references") { references = f.string("references") }
        if f.has("sha256") { sha256 = f.string("sha256") }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
        if f.has("request_id") { request = AssistantRowRestorer.request(uidText: f.string("request_id"), in: modelContext) }
    }
}

extension Note: AssistantRow {
    static var rowKind: String { "note" }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("text", text); f.set("created", createdAt); f.set("updated", updatedAt)
        f.set("workspace_id", workspace?.assistantID ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("text") { text = f.string("text") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("updated"), let updated = f.date("updated") { updatedAt = updated }
    }
}

extension FeeRecord: AssistantRow {
    static var rowKind: String { "fee" }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("amount", amount); f.set("kind", kindRaw); f.set("note", note); f.set("incurred", incurredAt)
        f.set("created", createdAt); f.set("import_batch", importBatchID)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("amount") { amount = f.decimal("amount") }
        if f.has("kind") { kindRaw = f.string("kind") }
        if f.has("note") { note = f.string("note") }
        if f.has("incurred"), let incurred = f.date("incurred") { incurredAt = incurred }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
    }
}

extension TimelineEvent: AssistantRow {
    static var rowKind: String { "event" }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("kind", kindRaw); f.set("title", title); f.set("detail", detail); f.set("occurred", occurredAt)
        f.set("created", createdAt); f.set("import_batch", importBatchID)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("kind") { kindRaw = f.string("kind") }
        if f.has("title") { title = f.string("title") }
        if f.has("detail") { detail = f.string("detail") }
        if f.has("occurred"), let occurred = f.date("occurred") { occurredAt = occurred }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
    }
}

extension ExemptionClaim: AssistantRow {
    static var rowKind: String { "exemption" }
    var assistantID: String { AssistantModelID.id(prefix: "exemption", for: persistentModelID) }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("code", code); f.set("name", name); f.set("law", lawID); f.set("detail", detail)
        f.set("claimed", claimedOn); f.set("outcome", outcomeRaw); f.set("created", createdAt)
        f.set("appeal_id", appeal?.assistantID ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("code") { code = f.string("code") }
        if f.has("name") { name = f.string("name") }
        if f.has("law") { lawID = f.string("law") }
        if f.has("detail") { detail = f.string("detail") }
        if f.has("claimed"), let claimed = f.date("claimed") { claimedOn = claimed }
        if f.has("outcome") { outcomeRaw = f.string("outcome") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
    }
}

extension Appeal: AssistantRow {
    static var rowKind: String { "appeal" }
    var assistantID: String { AssistantModelID.id(prefix: "appeal", for: persistentModelID) }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("venue_id", venueID); f.set("venue_name", venueName); f.set("status", statusRaw); f.set("outcome", outcomeRaw)
        f.set("denied", deniedOn); f.set("filing_deadline", filingDeadline); f.set("filed", filedOn)
        f.set("docket", docketNumber); f.set("decided", decidedOn); f.set("decision_summary", decisionSummary)
        f.set("notes", notes); f.set("previous_status", previousStatusKey); f.set("previous_completed", previousCompletedAt)
        f.set("created", createdAt); f.set("updated", updatedAt)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("venue_id") { venueID = f.string("venue_id") }
        if f.has("venue_name") { venueName = f.string("venue_name") }
        if f.has("status") { statusRaw = f.string("status") }
        if f.has("outcome") { outcomeRaw = f.string("outcome") }
        if f.has("denied"), let denied = f.date("denied") { deniedOn = denied }
        if f.has("filing_deadline") { filingDeadline = f.date("filing_deadline") }
        if f.has("filed") { filedOn = f.date("filed") }
        if f.has("docket") { docketNumber = f.string("docket") }
        if f.has("decided") { decidedOn = f.date("decided") }
        if f.has("decision_summary") { decisionSummary = f.string("decision_summary") }
        if f.has("notes") { notes = f.string("notes") }
        if f.has("previous_status") { previousStatusKey = f.string("previous_status") }
        if f.has("previous_completed") { previousCompletedAt = f.date("previous_completed") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("updated"), let updated = f.date("updated") { updatedAt = updated }
    }
}

extension ClockPause: AssistantRow {
    static var rowKind: String { "pause" }
    var assistantID: String { AssistantModelID.id(prefix: "pause", for: persistentModelID) }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("uid", uid); f.set("started", startedOn); f.set("ended", endedOn); f.set("reason", reason)
        f.set("business_days_added", businessDaysAdded); f.set("created", createdAt)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("uid"), let value = f.uuid("uid") { uid = value }
        if f.has("started"), let started = f.date("started") { startedOn = started }
        if f.has("ended") { endedOn = f.date("ended") }
        if f.has("reason") { reason = f.string("reason") }
        if f.has("business_days_added") { businessDaysAdded = f.int("business_days_added") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
    }
}

extension Agency: AssistantRow {
    static var rowKind: String { "agency" }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("name", name); f.set("municipality", municipality); f.set("county", county)
        f.set("parent_organization", parentOrganization); f.set("portal_url", portalURL)
        f.set("appeal_office_contact", appealOfficeContact); f.set("default_law", defaultLawID)
        f.set("custodian_name", custodianName); f.set("email", email); f.set("phone", phone); f.set("fax", fax)
        f.set("website", website); f.set("mailing_address", mailingAddress)
        f.set("preferred_submission_method", preferredSubmissionMethodRaw); f.set("notes", notes)
        f.set("closed_days", closedDays)
        f.set("created", createdAt); f.set("import_batch", importBatchID)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        let text: [(String, ReferenceWritableKeyPath<Agency, String>)] = [
            ("name", \.name), ("municipality", \.municipality), ("county", \.county),
            ("parent_organization", \.parentOrganization), ("portal_url", \.portalURL),
            ("appeal_office_contact", \.appealOfficeContact), ("default_law", \.defaultLawID),
            ("custodian_name", \.custodianName), ("email", \.email), ("phone", \.phone), ("fax", \.fax),
            ("website", \.website), ("mailing_address", \.mailingAddress),
            ("preferred_submission_method", \.preferredSubmissionMethodRaw), ("notes", \.notes),
            ("closed_days", \.closedDays),
        ]
        for (key, path) in text where f.has(key) { self[keyPath: path] = f.string(key) }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
        updatedAt = .now
    }
}

extension Contact: AssistantRow {
    static var rowKind: String { "contact" }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("name", name); f.set("role", role); f.set("organization", organization); f.set("email", email)
        f.set("phone", phone); f.set("notes", notes); f.set("created", createdAt)
        f.set("agency_id", agency?.assistantID ?? ""); f.set("workspace_id", workspace?.assistantID ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        let text: [(String, ReferenceWritableKeyPath<Contact, String>)] = [
            ("name", \.name), ("role", \.role), ("organization", \.organization), ("email", \.email),
            ("phone", \.phone), ("notes", \.notes),
        ]
        for (key, path) in text where f.has(key) { self[keyPath: path] = f.string(key) }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        updatedAt = .now
    }
}

extension Workspace: AssistantRow {
    static var rowKind: String { "workspace" }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("name", name); f.set("summary", summary); f.set("icon", iconSystemName); f.set("color", colorHex)
        f.set("sort_order", sortOrder); f.set("archived", isArchived); f.set("default_law", defaultLawID)
        f.set("created", createdAt); f.set("import_batch", importBatchID)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("name") { name = f.string("name") }
        if f.has("summary") { summary = f.string("summary") }
        if f.has("icon") { iconSystemName = f.string("icon") }
        if f.has("color") { colorHex = f.string("color") }
        if f.has("sort_order") { sortOrder = f.int("sort_order") }
        if f.has("archived") { isArchived = f.bool("archived") }
        if f.has("default_law") { defaultLawID = f.string("default_law") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
        updatedAt = .now
    }
}

extension RequestTemplate: AssistantRow {
    static var rowKind: String { "template" }
    var assistantID: String { AssistantModelID.id(prefix: "template", for: persistentModelID) }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("name", name); f.set("summary", summary); f.set("kind", kindRaw); f.set("body", bodyText)
        f.set("law", lawID); f.set("built_in", isBuiltIn); f.set("built_in_identifier", builtInIdentifier)
        f.set("created", createdAt); f.set("agency_id", agency?.assistantID ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("name") { name = f.string("name") }
        if f.has("summary") { summary = f.string("summary") }
        if f.has("kind") { kindRaw = f.string("kind") }
        if f.has("body") { bodyText = f.string("body") }
        if f.has("law") { lawID = f.string("law") }
        if f.has("built_in") { isBuiltIn = f.bool("built_in") }
        if f.has("built_in_identifier") { builtInIdentifier = f.string("built_in_identifier") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        updatedAt = .now
    }
}

extension FormTemplate: AssistantRow {
    static var rowKind: String { "form" }
    var assistantID: String { AssistantModelID.id(prefix: "form", for: persistentModelID) }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("name", name); f.set("summary", summary); f.set("law", lawID); f.set("municipality", municipality)
        f.set("county", county); f.set("file_name", fileName); f.set("relative_path", relativePath)
        f.set("content_type", contentTypeIdentifier); f.set("bytes", byteCount); f.set("added", addedAt)
        f.set("agency_id", agency?.assistantID ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("name") { name = f.string("name") }
        if f.has("summary") { summary = f.string("summary") }
        if f.has("law") { lawID = f.string("law") }
        if f.has("municipality") { municipality = f.string("municipality") }
        if f.has("county") { county = f.string("county") }
        if f.has("file_name") { fileName = f.string("file_name") }
        if f.has("relative_path") { relativePath = f.string("relative_path") }
        if f.has("content_type") { contentTypeIdentifier = f.string("content_type") }
        if f.has("bytes") { byteCount = f.int64("bytes") }
        if f.has("added"), let added = f.date("added") { addedAt = added }
        if f.has("agency_id"), let modelContext {
            agency = AssistantRowRestorer(context: modelContext).find(kind: "agency", id: f.string("agency_id")) as? Agency
        }
        updatedAt = .now
    }
}

extension RequestLink: AssistantRow {
    static var rowKind: String { "link" }
    var owningRequestUID: UUID? { source?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("uid", uid); f.set("kind", kindRaw); f.set("note", note); f.set("created", createdAt)
        f.set("target_id", target?.uid.uuidString ?? "")
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("uid"), let value = f.uuid("uid") { uid = value }
        if f.has("kind") { kindRaw = f.string("kind") }
        if f.has("note") { note = f.string("note") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("target_id") { target = AssistantRowRestorer.request(uidText: f.string("target_id"), in: modelContext) }
    }
}

extension ReleaseEntry: AssistantRow {
    static var rowKind: String { "release" }
    var owningRequestUID: UUID? { request?.uid }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("uid", uid); f.set("received", receivedOn); f.set("pages_in_full", pagesReleasedInFull)
        f.set("pages_in_part", pagesReleasedInPart); f.set("pages_withheld", pagesWithheld); f.set("note", note)
        f.set("created", createdAt); f.set("import_batch", importBatchID)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("uid"), let value = f.uuid("uid") { uid = value }
        if f.has("received"), let received = f.date("received") { receivedOn = received }
        if f.has("pages_in_full") { pagesReleasedInFull = f.int("pages_in_full") }
        if f.has("pages_in_part") { pagesReleasedInPart = f.int("pages_in_part") }
        if f.has("pages_withheld") { pagesWithheld = f.int("pages_withheld") }
        if f.has("note") { note = f.string("note") }
        if f.has("created"), let created = f.date("created") { createdAt = created }
        if f.has("import_batch") { importBatchID = f.uuid("import_batch") }
    }
}

extension StatusDefinition: AssistantRow {
    static var rowKind: String { "status" }
    var assistantID: String { "status-" + key }

    var rowFields: AssistantRowFields {
        var f = AssistantRowFields()
        f.set("key", key); f.set("name", name); f.set("color", colorHex); f.set("icon", systemImage)
        f.set("sort_order", sortOrder); f.set("built_in", isBuiltIn); f.set("open", isOpen)
        f.set("deadline_applies", deadlineApplies)
        return f
    }

    func apply(_ f: AssistantRowFields) {
        if f.has("key") { key = f.string("key") }
        if f.has("name") { name = f.string("name") }
        if f.has("color") { colorHex = f.string("color") }
        if f.has("icon") { systemImage = f.string("icon") }
        if f.has("sort_order") { sortOrder = f.int("sort_order") }
        if f.has("built_in") { isBuiltIn = f.bool("built_in") }
        if f.has("open") { isOpen = f.bool("open") }
        if f.has("deadline_applies") { deadlineApplies = f.bool("deadline_applies") }
    }
}

// MARK: - Finding and recreating rows

/// Finds records by assistant id and brings removed ones back.
@MainActor
struct AssistantRowRestorer {
    let context: ModelContext

    /// The kind of record an id names, from its prefix.
    static func kind(ofID id: String) -> String {
        if id.hasPrefix("status-") { return "status" }
        return String(id.prefix { $0 != "-" })
    }

    func find(kind: String, id: String) -> (any AssistantRow)? {
        func first<Row: AssistantRow>(_ type: Row.Type) -> Row? {
            ((try? context.fetch(FetchDescriptor<Row>())) ?? []).first { $0.assistantID == id }
        }
        switch kind {
        case "attachment": return first(Attachment.self)
        case "email": return first(EmailMessage.self)
        case "note": return first(Note.self)
        case "fee": return first(FeeRecord.self)
        case "event": return first(TimelineEvent.self)
        case "exemption": return first(ExemptionClaim.self)
        case "appeal": return first(Appeal.self)
        case "pause": return first(ClockPause.self)
        case "link": return first(RequestLink.self)
        case "release": return first(ReleaseEntry.self)
        case "agency": return first(Agency.self)
        case "contact": return first(Contact.self)
        case "workspace": return first(Workspace.self)
        case "template": return first(RequestTemplate.self)
        case "form": return first(FormTemplate.self)
        case "status": return first(StatusDefinition.self)
        default: return nil
        }
    }

    func find(id: String) -> (any AssistantRow)? {
        find(kind: Self.kind(ofID: id), id: id)
    }

    /// The request with this uid (as text) in `context`, if any.
    static func request(uidText: String, in context: ModelContext?) -> RecordsRequest? {
        guard let context, let uid = UUID(uuidString: uidText) else { return nil }
        return AssistantRowRestorer(context: context).request(uid: uid)
    }

    func request(uid: UUID) -> RecordsRequest? {
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Makes a removed record again, with its fields and links. Returns
    /// the new record, or nil for a kind that can't be recreated.
    func recreate(_ removed: AssistantRemovedRow) -> (any AssistantRow)? {
        let owner = removed.requestUID.flatMap(request(uid:))
        let fields = removed.fields
        let row: any AssistantRow
        switch removed.kind {
        case "attachment":
            let attachment = Attachment()
            attachment.request = owner
            row = attachment
        case "email":
            let email = EmailMessage()
            email.request = owner
            row = email
        case "note":
            let note = Note()
            note.request = owner
            note.workspace = find(kind: "workspace", id: fields.string("workspace_id")) as? Workspace
            row = note
        case "fee":
            let fee = FeeRecord()
            fee.request = owner
            row = fee
        case "event":
            let event = TimelineEvent(kind: .custom)
            event.request = owner
            row = event
        case "exemption":
            let claim = ExemptionClaim()
            claim.request = owner
            claim.appeal = (find(kind: "appeal", id: fields.string("appeal_id")) as? Appeal)
            row = claim
        case "appeal":
            let appeal = Appeal()
            appeal.request = owner
            row = appeal
        case "pause":
            let pause = ClockPause()
            pause.request = owner
            row = pause
        case "link":
            let link = RequestLink()
            link.source = owner
            row = link
        case "release":
            let entry = ReleaseEntry()
            entry.request = owner
            row = entry
        case "agency":
            row = Agency(name: fields.string("name"))
        case "contact":
            let contact = Contact()
            contact.agency = find(kind: "agency", id: fields.string("agency_id")) as? Agency
            contact.workspace = find(kind: "workspace", id: fields.string("workspace_id")) as? Workspace
            row = contact
        case "workspace":
            row = Workspace(name: fields.string("name"))
        case "template":
            let template = RequestTemplate()
            template.agency = find(kind: "agency", id: fields.string("agency_id")) as? Agency
            row = template
        case "form":
            let form = FormTemplate()
            form.agency = find(kind: "agency", id: fields.string("agency_id")) as? Agency
            row = form
        case "status":
            row = StatusDefinition(key: fields.string("key"), name: fields.string("name"), colorHex: "#8E8E93",
                                   systemImage: "circle", sortOrder: 0, isBuiltIn: false, isOpen: true, deadlineApplies: false)
        default:
            return nil
        }
        context.insert(row)
        row.apply(fields)
        return row
    }
}
