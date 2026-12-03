//
//  RequestRowWriter.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns one planned row into a request (with a backdated timeline, so
//  history reads Created → Submitted → … in the order it happened), or
//  fills the empty fields of a request that already exists and records
//  what it filled. Agencies, workspaces and tags are found or created
//  once per import and stamped with the batch.
//

import Foundation
import SwiftData

@MainActor
struct RequestRowWriter {
    let engine: ImportEngine
    let batch: ImportBatch
    let context: ModelContext

    private var agencies: [String: Agency] = [:]
    private var workspaces: [String: Workspace] = [:]
    /// Links named by rows added so far, made once every row is in (a
    /// row can name a request further down the file).
    private var pendingLinks: [(request: RecordsRequest, text: String)] = []
    /// Request batches (one request sent to many agencies) the rows
    /// name, found or made once per import.
    private var requestBatches: [RequestBatch] = []

    /// The number format fee columns are read in: files carry US-formatted
    /// dollar amounts whatever this Mac's locale is.
    private static let feeLocale = Locale(identifier: "en_US")

    init(engine: ImportEngine, batch: ImportBatch, context: ModelContext) {
        self.engine = engine
        self.batch = batch
        self.context = context
        for agency in (try? context.fetch(FetchDescriptor<Agency>())) ?? [] {
            agencies[agency.name.lowercased()] = agencies[agency.name.lowercased()] ?? agency
        }
        for workspace in (try? context.fetch(FetchDescriptor<Workspace>())) ?? [] {
            workspaces[workspace.name.lowercased()] = workspaces[workspace.name.lowercased()] ?? workspace
        }
        requestBatches = ((try? context.fetch(FetchDescriptor<RequestBatch>())) ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    // MARK: New requests

    @discardableResult
    mutating func insert(_ values: ImportedRequestValues, raw row: [String], mapping: ImportMapping, workspace: Workspace?) -> RecordsRequest {
        let request = RecordsRequest(title: values.title, workspace: workspaceNamed(values.workspaceName) ?? workspace)
        request.importBatchID = batch.uid
        if let uid = values.uid { request.uid = uid }
        request.lawID = values.lawID

        if let agency = agencyNamed(values.agencyName, row: row, mapping: mapping) {
            request.agency = agency
            request.adoptAgencyDefaults(from: agency)
        }
        request.municipality = mapping.value(.municipality, in: row) ?? request.municipality
        request.county = mapping.value(.county, in: row) ?? request.county
        request.custodianName = mapping.value(.custodianName, in: row) ?? request.custodianName
        request.requestText = mapping.value(.requestText, in: row) ?? ""
        request.confirmationNumber = values.confirmationNumber
        request.assignedTo = mapping.value(.assignedTo, in: row) ?? ""
        request.recordsReceivedSummary = mapping.value(.recordsReceived, in: row) ?? ""
        request.referenceURLString = mapping.value(.referenceURL, in: row) ?? ""
        if let method = mapping.value(.submissionMethod, in: row).flatMap(Self.submissionMethod(named:)) {
            request.submissionMethod = method
        }
        if let category = mapping.value(.feeCategory, in: row).flatMap(Self.feeCategory(named:)) {
            request.foiaFeeCategory = category
        }
        if let expedited = mapping.value(.expedited, in: row).flatMap(ImportService.parseBool) {
            request.expeditedRequested = expedited
        }
        if let commercial = mapping.value(.commercialUse, in: row).flatMap(ImportService.parseBool) {
            request.isCommercialUse = commercial
        }
        if let archivedText = mapping.value(.archivedDate, in: row) {
            if let archived = ImportDateParser.parse(archivedText) {
                request.archivedAt = archived
            } else if ImportService.parseBool(archivedText) == true {
                request.archivedAt = .now
            }
        }

        // Dates and status.
        request.submittedAt = values.filedAt
        request.statutoryDueAt = values.dueAt
        request.importedDueDateSource = values.dueSource
        request.acknowledgedAt = values.acknowledgedAt
        request.lastReplyAt = values.responseAt
        request.statusKey = status(for: values)
        // A completion date resolves the request, unless its status is
        // still open: then the date is when a reply arrived, not the end
        // (an open request with completedAt would count as both).
        var replyAt = values.responseAt
        if let completed = values.completedAt {
            if engine.statusCatalog.isOpen(request.statusKey) {
                replyAt = replyAt ?? completed
                request.lastReplyAt = replyAt
            } else {
                request.completedAt = completed
            }
        }

        if let feeText = mapping.value(.feesPaid, in: row),
           let amount = MoneyInput.amount(from: feeText, locale: Self.feeLocale), amount > 0 {
            let fee = FeeRecord(amount: amount, kind: .paid, note: "Imported",
                                incurredAt: request.completedAt ?? replyAt ?? values.filedAt ?? .now)
            fee.importBatchID = batch.uid
            fee.request = request
            context.insert(fee)
        }
        if let tagText = mapping.value(.tags, in: row) {
            for name in tagText.split(whereSeparator: { $0 == ";" || $0 == "," })
                .map({ $0.trimmingCharacters(in: .whitespaces) }).filter({ !$0.isEmpty }) {
                request.addTag(tagNamed(name))
            }
        }

        context.insert(request)
        let pages = [ImportField.pagesInFull, .pagesInPart, .pagesWithheld].map { Self.pageCount(mapping.value($0, in: row)) }
        if pages.contains(where: { $0 > 0 }) {
            let entry = ReleaseEntry(
                receivedOn: request.completedAt ?? replyAt ?? values.filedAt ?? .now,
                pagesReleasedInFull: pages[0], pagesReleasedInPart: pages[1], pagesWithheld: pages[2],
                note: "Imported"
            )
            entry.importBatchID = batch.uid
            entry.request = request
            context.insert(entry)
        }
        if let linkText = mapping.value(.linkedRequests, in: row) {
            pendingLinks.append((request, linkText))
        }
        request.batch = requestBatch(
            named: mapping.value(.batchName, in: row),
            id: mapping.value(.batchID, in: row).flatMap(UUID.init(uuidString:)),
            requestText: request.requestText
        )
        if let noteText = mapping.value(.notes, in: row) {
            let note = Note(text: noteText)
            note.request = request
            context.insert(note)
        }
        backdateTimeline(of: request, values: values, replyAt: replyAt)
        return request
    }

    /// A page count from a cell: digits, with any thousands separators;
    /// anything else is zero.
    private static func pageCount(_ text: String?) -> Int {
        guard let text else { return 0 }
        let digits = text.filter { $0 != "," && $0 != " " }
        return max(0, Int(digits) ?? 0)
    }

    /// Makes the links the added rows named, to requests in this file or
    /// already in the library. A link whose other request isn't found,
    /// or that already exists, is left out. The links go when the import
    /// is reverted, with the requests that own them.
    mutating func linkAddedRequests() {
        guard !pendingLinks.isEmpty else { return }
        let byUID = Dictionary(
            ((try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []).map { ($0.uid, $0) }
        ) { first, _ in first }
        for pending in pendingLinks {
            for named in RequestLinkExport.links(in: pending.text) {
                guard let other = byUID[named.uid], other !== pending.request,
                      pending.request.link(with: other) == nil else { continue }
                let link = RequestLink(kind: named.kind)
                context.insert(link)
                link.source = pending.request
                link.target = other
            }
        }
        pendingLinks = []
    }

    /// The status: what the sheet says (as mapped), else what the dates imply.
    private func status(for values: ImportedRequestValues) -> String {
        if let key = values.statusKey { return key }
        if values.completedAt != nil { return BuiltInStatus.completed.rawValue }
        if values.responseAt != nil { return BuiltInStatus.partialResponse.rawValue }
        if values.acknowledgedAt != nil { return BuiltInStatus.acknowledged.rawValue }
        if values.filedAt != nil { return BuiltInStatus.submitted.rawValue }
        return BuiltInStatus.draft.rawValue
    }

    private func backdateTimeline(of request: RecordsRequest, values: ImportedRequestValues, replyAt: Date?) {
        let anchor = values.filedAt ?? values.acknowledgedAt ?? replyAt ?? request.completedAt
        if let anchor { request.createdAt = anchor }
        func event(_ kind: TimelineEventKind, _ date: Date?, detail: String = "") {
            guard let date else { return }
            let event = TimelineEvent(kind: kind, detail: detail, occurredAt: date)
            event.request = request
            context.insert(event)
        }
        event(.created, anchor?.addingTimeInterval(-60) ?? .now, detail: "Imported from \(batch.sourceSummary).")
        event(.submitted, values.filedAt)
        event(.acknowledged, values.acknowledgedAt)
        event(.responseReceived, replyAt)
        if let completed = request.completedAt {
            event(BuiltInStatus(rawValue: request.statusKey)?.timelineEventKind ?? .completed, completed)
        }
    }

    // MARK: Merging into an existing request

    /// Fills `fields` on `request` where they are empty; returns what it
    /// filled, with the previous (empty) values, for a revert.
    mutating func merge(
        _ values: ImportedRequestValues, raw row: [String], mapping: ImportMapping,
        into request: RecordsRequest, fields: [ImportField]
    ) -> [ImportFieldChange] {
        let filled = ImportEngine.filledFields(of: request)
        var changes: [ImportFieldChange] = []
        func fill(_ field: ImportField, _ apply: () -> Bool) {
            guard fields.contains(field), !filled.contains(field) else { return }
            let previous = Self.currentValue(of: field, on: request)
            if apply() { changes.append(ImportFieldChange(requestUID: request.uid, field: field.rawValue, previous: previous)) }
        }
        func text(_ field: ImportField, _ keyPath: ReferenceWritableKeyPath<RecordsRequest, String>) {
            fill(field) {
                guard let value = mapping.value(field, in: row) else { return false }
                request[keyPath: keyPath] = value
                return true
            }
        }
        func date(_ field: ImportField, _ value: Date?, _ keyPath: ReferenceWritableKeyPath<RecordsRequest, Date?>) {
            fill(field) {
                guard let value else { return false }
                request[keyPath: keyPath] = value
                return true
            }
        }
        text(.requestText, \.requestText)
        text(.confirmationNumber, \.confirmationNumber)
        text(.custodianName, \.custodianName)
        text(.municipality, \.municipality)
        text(.county, \.county)
        text(.referenceURL, \.referenceURLString)
        text(.recordsReceived, \.recordsReceivedSummary)
        text(.assignedTo, \.assignedTo)
        date(.submittedDate, values.filedAt, \.submittedAt)
        date(.acknowledgedDate, values.acknowledgedAt, \.acknowledgedAt)
        date(.responseDate, values.responseAt, \.lastReplyAt)
        date(.completedDate, values.completedAt, \.completedAt)
        fill(.dueDate) {
            guard let due = values.dueAt else { return false }
            request.statutoryDueAt = due
            request.importedDueDateSource = values.dueSource
            return true
        }
        fill(.submissionMethod) {
            guard let method = mapping.value(.submissionMethod, in: row).flatMap(Self.submissionMethod(named:)) else { return false }
            request.submissionMethod = method
            return true
        }
        fill(.statusName) {
            guard let key = values.statusKey else { return false }
            request.statusKey = key
            return true
        }
        if !changes.isEmpty {
            request.updatedAt = .now
            let names = changes.compactMap { ImportField(rawValue: $0.field)?.displayName }
            let event = TimelineEvent(
                kind: .custom,
                title: "Updated by Import",
                detail: "Filled in \(names.joined(separator: ", ")) from \(batch.sourceSummary)."
            )
            event.importBatchID = batch.uid
            event.request = request
            context.insert(event)
        }
        return changes
    }

    /// A field's value as text, for the change log.
    static func currentValue(of field: ImportField, on request: RecordsRequest) -> String {
        func date(_ value: Date?) -> String { value.map { $0.ISO8601Format() } ?? "" }
        switch field {
        case .requestText: return request.requestText
        case .confirmationNumber: return request.confirmationNumber
        case .custodianName: return request.custodianName
        case .municipality: return request.municipality
        case .county: return request.county
        case .referenceURL: return request.referenceURLString
        case .recordsReceived: return request.recordsReceivedSummary
        case .assignedTo: return request.assignedTo
        case .submittedDate: return date(request.submittedAt)
        case .acknowledgedDate: return date(request.acknowledgedAt)
        case .responseDate: return date(request.lastReplyAt)
        case .completedDate: return date(request.completedAt)
        case .dueDate: return date(request.statutoryDueAt)
        case .submissionMethod: return request.submissionMethodRaw
        case .statusName: return request.statusKey
        default: return ""
        }
    }

    /// Puts a field back to a value recorded by `currentValue`.
    static func restore(_ field: ImportField, to value: String, on request: RecordsRequest) {
        func date() -> Date? { value.isEmpty ? nil : try? Date(value, strategy: .iso8601) }
        switch field {
        case .requestText: request.requestText = value
        case .confirmationNumber: request.confirmationNumber = value
        case .custodianName: request.custodianName = value
        case .municipality: request.municipality = value
        case .county: request.county = value
        case .referenceURL: request.referenceURLString = value
        case .recordsReceived: request.recordsReceivedSummary = value
        case .assignedTo: request.assignedTo = value
        case .submittedDate: request.submittedAt = date()
        case .acknowledgedDate: request.acknowledgedAt = date()
        case .responseDate: request.lastReplyAt = date()
        case .completedDate: request.completedAt = date()
        case .dueDate:
            request.statutoryDueAt = date()
            request.importedDueDateSource = nil
        case .submissionMethod: if !value.isEmpty { request.submissionMethodRaw = value }
        case .statusName: if !value.isEmpty { request.statusKey = value }
        default: break
        }
    }

    // MARK: Find or create

    private mutating func agencyNamed(_ name: String, row: [String], mapping: ImportMapping) -> Agency? {
        guard !name.isEmpty else { return nil }
        if let agency = agencies[name.lowercased()] { return agency }
        let agency = Agency(name: name)
        agency.municipality = mapping.value(.municipality, in: row) ?? ""
        agency.county = mapping.value(.county, in: row) ?? ""
        agency.custodianName = mapping.value(.custodianName, in: row) ?? ""
        agency.importBatchID = batch.uid
        context.insert(agency)
        agencies[name.lowercased()] = agency
        return agency
    }

    private mutating func workspaceNamed(_ name: String) -> Workspace? {
        guard !name.isEmpty else { return nil }
        if let workspace = workspaces[name.lowercased()] { return workspace }
        let workspace = Workspace(name: name, sortOrder: workspaces.count)
        workspace.importBatchID = batch.uid
        context.insert(workspace)
        workspaces[name.lowercased()] = workspace
        return workspace
    }

    /// The request batch a row names: the one with its id, else the one
    /// with its name, else a new one (stamped with this import, so a
    /// revert removes it). Nil when the row names no batch.
    private mutating func requestBatch(named name: String?, id: UUID?, requestText: String) -> RequestBatch? {
        guard name != nil || id != nil else { return nil }
        if let id, let match = requestBatches.first(where: { $0.uid == id }) { return match }
        if id == nil, let name,
           let match = requestBatches.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return match
        }
        let created = RequestBatch(name: name ?? "Imported Batch", requestText: requestText)
        if let id { created.uid = id }
        created.importBatchID = batch.uid
        context.insert(created)
        requestBatches.append(created)
        return created
    }

    private func tagNamed(_ name: String) -> Tag {
        let existing = (try? context.fetch(FetchDescriptor<Tag>())) ?? []
        if let match = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return match }
        let tag = TagService.findOrCreate(named: name, context: context)
        tag.importBatchID = batch.uid
        return tag
    }

    // MARK: Field values

    /// A submission method by display name or raw value.
    static func submissionMethod(named text: String) -> SubmissionMethod? {
        SubmissionMethod.allCases.first {
            $0.displayName.caseInsensitiveCompare(text) == .orderedSame
                || $0.rawValue.caseInsensitiveCompare(text) == .orderedSame
        }
    }

    /// A FOIA fee category by display name or raw value.
    static func feeCategory(named text: String) -> FOIAFeeCategory? {
        FOIAFeeCategory.allCases.first {
            $0.displayName.caseInsensitiveCompare(text) == .orderedSame
                || $0.rawValue.caseInsensitiveCompare(text) == .orderedSame
        }
    }
}
