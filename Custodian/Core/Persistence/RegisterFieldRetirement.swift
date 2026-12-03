//
//  RegisterFieldRetirement.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Keeps what the seven register fields held when schema V9 drops them
//  (see CustodianSchema.swift). Before the columns go, every request that
//  has anything in them gets a note spelling it all out, written in the
//  same save that empties the fields, so running the step twice can't
//  write a second note. After the schema change, related reference
//  numbers become linked requests. If a number matches no request, the
//  note still names it.
//

import Foundation
import SwiftData

nonisolated enum RegisterFieldRetirement {
    /// What one request's retired fields held.
    nonisolated struct Leftovers: Equatable, Sendable {
        var requestType = ""
        var requestKind = ""
        var statusNote = ""
        var fileReferences = ""
        var relatedReferenceNumbers = ""
        var syncedStatusKey = ""
        var syncedAt: Date?

        var isEmpty: Bool {
            [requestType, requestKind, statusNote, fileReferences, relatedReferenceNumbers, syncedStatusKey]
                .allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } && syncedAt == nil
        }
    }

    /// Related reference numbers of one request, to be linked once the
    /// new schema is in place.
    nonisolated struct PendingLink: Equatable, Sendable {
        var requestUID: UUID
        var kind: RequestLinkKind
        var referenceNumbers: [String]
    }

    /// First line of every note this step writes.
    static let noteHeading = "Kept from the records register"

    /// The note for one request, or nil when its fields held nothing.
    /// Every value is written out in full; nothing is summarized.
    static func noteText(for leftovers: Leftovers, calendar: Calendar = .current) -> String? {
        guard !leftovers.isEmpty else { return nil }
        func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
        var lines = ["\(noteHeading) (these fields are no longer part of a request):"]
        if !trimmed(leftovers.requestType).isEmpty { lines.append("Type: \(trimmed(leftovers.requestType))") }
        if !trimmed(leftovers.requestKind).isEmpty { lines.append("Kind: \(trimmed(leftovers.requestKind))") }
        if !trimmed(leftovers.statusNote).isEmpty { lines.append("Status note: \(trimmed(leftovers.statusNote))") }
        let related = referenceNumbers(in: leftovers.relatedReferenceNumbers)
        if !related.isEmpty { lines.append("Related reference numbers: \(related.joined(separator: ", "))") }
        if !trimmed(leftovers.fileReferences).isEmpty {
            lines.append("File references:")
            lines += trimmed(leftovers.fileReferences).split(whereSeparator: \.isNewline).map { "  \(trimmed(String($0)))" }
        }
        var sync: [String] = []
        if let syncedAt = leftovers.syncedAt {
            let day = calendar.dateComponents([.year, .month, .day], from: syncedAt)
            sync.append(String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0))
        }
        if !trimmed(leftovers.syncedStatusKey).isEmpty { sync.append("status then: \(trimmed(leftovers.syncedStatusKey))") }
        if !sync.isEmpty { lines.append("Last register sync: \(sync.joined(separator: ", "))") }
        return lines.joined(separator: "\n")
    }

    /// Splits "R-099\nR-101" or "R-099, R-101; R-7" into its numbers,
    /// in order, without repeats.
    static func referenceNumbers(in text: String) -> [String] {
        var seen: Set<String> = []
        return text
            .split { $0.isNewline || $0 == "," || $0 == ";" }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert(normalized($0)).inserted }
    }

    /// Reference numbers compare without case or surrounding space.
    static func normalized(_ referenceNumber: String) -> String {
        referenceNumber.trimmingCharacters(in: .whitespaces).lowercased()
    }

    /// The link a register row's kind stands for: a "follow-up" row is a
    /// follow-up of the rows it names. Anything else is simply related.
    static func linkKind(forRegisterKind kind: String) -> RequestLinkKind {
        let kind = kind.lowercased()
        if kind.contains("follow") { return .followUp }
        if kind.contains("resub") { return .resubmission }
        if kind.contains("narrow") { return .narrowed }
        if kind.contains("appeal") { return .appeal }
        return .related
    }

    // MARK: Before the schema change (V8 store)

    /// Writes each request's leftovers into a note and empties the
    /// fields, in one save. Returns the related numbers to link later.
    /// The note is dated like the request, so it doesn't jump to the top
    /// of the notes; the request's own modification date is left alone.
    static func moveLeftoversIntoNotes(in context: ModelContext) throws -> [PendingLink] {
        var pending: [PendingLink] = []
        for request in try context.fetch(FetchDescriptor<CustodianSchemaV8.RecordsRequest>()) {
            let leftovers = Leftovers(
                requestType: request.requestTypeRaw,
                requestKind: request.requestKindRaw,
                statusNote: request.registerStatusNote,
                fileReferences: request.fileReferences,
                relatedReferenceNumbers: request.relatedRegisterIDs,
                syncedStatusKey: request.registerSyncedStatusKey,
                syncedAt: request.registerSyncedAt
            )
            guard let text = noteText(for: leftovers) else { continue }
            let note = CustodianSchemaV8.Note()
            note.text = text
            note.createdAt = request.registerSyncedAt ?? request.createdAt
            note.updatedAt = note.createdAt
            note.request = request
            context.insert(note)

            let numbers = referenceNumbers(in: leftovers.relatedReferenceNumbers)
            if !numbers.isEmpty {
                pending.append(PendingLink(
                    requestUID: request.uid,
                    kind: linkKind(forRegisterKind: leftovers.requestKind),
                    referenceNumbers: numbers
                ))
            }
            request.requestTypeRaw = ""
            request.requestKindRaw = ""
            request.registerStatusNote = ""
            request.fileReferences = ""
            request.relatedRegisterIDs = ""
            request.registerSyncedStatusKey = ""
            request.registerSyncedAt = nil
        }
        if context.hasChanges {
            try context.save()
        }
        return pending
    }

    // MARK: After the schema change (V9 store)

    /// Links each request to the requests its related reference numbers
    /// name. A number that names no request, or the request itself, is
    /// skipped (its note still lists it), and two requests are never
    /// linked twice.
    static func linkRelatedRequests(_ pending: [PendingLink], in context: ModelContext) throws {
        guard !pending.isEmpty else { return }
        // The frozen V9 classes: this runs on the V9 store, which a later
        // stage may still migrate on to the live schema.
        let requests = try context.fetch(FetchDescriptor<CustodianSchemaV9.RecordsRequest>())
        var byUID: [UUID: CustodianSchemaV9.RecordsRequest] = [:]
        var byNumber: [String: CustodianSchemaV9.RecordsRequest] = [:]
        for request in requests {
            byUID[request.uid] = request
            let number = normalized(request.registerID)
            if !number.isEmpty, byNumber[number] == nil { byNumber[number] = request }
        }
        for item in pending {
            guard let source = byUID[item.requestUID] else { continue }
            for number in item.referenceNumbers {
                guard let target = byNumber[normalized(number)], target !== source,
                      !areLinked(source, target) else { continue }
                let link = CustodianSchemaV9.RequestLink()
                link.kindRaw = item.kind.rawValue
                link.createdAt = source.createdAt
                context.insert(link)
                link.source = source
                link.target = target
            }
        }
        if context.hasChanges {
            try context.save()
        }
    }

    /// Whether a link already joins the two, in either direction.
    private static func areLinked(_ one: CustodianSchemaV9.RecordsRequest, _ other: CustodianSchemaV9.RecordsRequest) -> Bool {
        (one.linksOut ?? []).contains { $0.target === other } || (one.linksIn ?? []).contains { $0.source === other }
    }
}
