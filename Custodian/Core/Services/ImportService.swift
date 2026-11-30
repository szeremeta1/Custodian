//
//  ImportService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  CSV and JSON import with user-controlled field mapping. The pipeline is
//  preview → map → apply; agencies and tags are created on the fly and
//  matched case-insensitively so re-imports don't duplicate them.
//

import Foundation
import SwiftData

/// The request fields an imported column can map onto.
nonisolated enum ImportField: String, CaseIterable, Identifiable, Sendable {
    case uid
    case title
    case agencyName
    case municipality
    case county
    case custodianName
    case requestText
    case statusName
    case submittedDate
    case dueDate
    case completedDate
    case submissionMethod
    case confirmationNumber
    case assignedTo
    case tags
    case feesPaid
    case feeCategory
    case expedited
    case commercialUse
    case recordsReceived
    case referenceURL
    case notes
    case archivedDate
    case acknowledgedDate
    case responseDate
    case workspaceName
    case statute

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .uid: "Unique ID"
        case .title: "Title"
        case .agencyName: "Agency"
        case .municipality: "Municipality"
        case .county: "County"
        case .custodianName: "Records Custodian"
        case .requestText: "Request Text"
        case .statusName: "Status"
        case .submittedDate: "Date Submitted"
        case .dueDate: "Date Due"
        case .completedDate: "Date Completed"
        case .submissionMethod: "Submission Method"
        case .confirmationNumber: "Confirmation Number"
        case .assignedTo: "Assigned To"
        case .tags: "Tags"
        case .feesPaid: "Fees Paid"
        case .feeCategory: "Fee Category"
        case .expedited: "Expedited Processing"
        case .commercialUse: "Commercial Use"
        case .recordsReceived: "Records Received"
        case .referenceURL: "URL"
        case .notes: "Notes"
        case .archivedDate: "Date Archived"
        case .acknowledgedDate: "Date Acknowledged"
        case .responseDate: "Date of Response"
        case .workspaceName: "Workspace"
        case .statute: "Law"
        }
    }

    /// Header names that auto-map to this field, compared after
    /// `ImportService.normalizedHeader` (so "Date Submitted", "date_submitted"
    /// and JSON's "submittedAt"-style keys all meet the same alias).
    var headerAliases: [String] {
        switch self {
        case .uid: ["uid", "id", "request id", "custodian id", "unique id"]
        case .title: ["title", "request title", "name", "request", "subject", "topic", "request subject", "summary", "short description", "request name"]
        case .agencyName: [
            "agency", "agency name", "department", "public body", "public agency", "authority", "office",
            "government body", "public authority", "recipient", "sent to", "to", "organization", "organisation",
            "custodial agency", "agency or body", "entity",
        ]
        case .municipality: ["municipality", "town", "city", "township", "borough"]
        case .county: ["county"]
        case .custodianName: ["custodian", "records custodian", "clerk", "foia officer", "records officer", "contact", "contact name"]
        case .requestText: [
            "request text", "records", "description", "records requested", "records sought", "request details",
            "details", "full request", "wording", "request wording", "text",
        ]
        case .statusName: ["status", "state", "resolution", "outcome", "current status", "request status", "disposition", "result"]
        case .submittedDate: [
            "submitted", "date submitted", "submission date", "submitted at", "submitted on", "sent", "date sent",
            "filed", "date filed", "filed date", "submitted date", "filed on", "filing date", "requested", "date requested",
            "request date", "date", "date of request", "opened", "date opened", "sent on", "date made", "made on",
        ]
        case .dueDate: [
            "due", "due date", "date due", "due at", "response due", "response date due", "deadline", "due by",
            "response deadline", "statutory deadline", "statutory due date", "expected by",
        ]
        case .completedDate: [
            "completed", "date completed", "completedat", "closed", "date closed", "resolved", "resolution date",
            "received", "closed on", "completed on", "date fulfilled", "fulfilled", "close date", "final response date",
        ]
        case .submissionMethod: ["method", "submission method", "submissionmethod", "submitted via", "delivery method", "channel", "how sent", "via", "sent via"]
        case .confirmationNumber: [
            "confirmation", "confirmation #", "confirmation number", "confirmation no", "case number", "case #", "case no",
            "receipt", "receipt number", "receipt #", "reference", "reference number", "reference #", "ref", "ref no",
            "tracking", "tracking number", "tracking #", "request number", "request #", "request no", "control number",
            "control #", "foia number", "foia #", "opra number", "opra #", "ticket", "ticket number", "agency reference",
            "their reference", "file number",
        ]
        case .assignedTo: ["assigned", "assigned to", "owner", "requester", "requested by", "filed by"]
        case .tags: ["tags", "labels", "categories", "category", "keywords"]
        case .feesPaid: ["fees", "fees paid", "fee", "cost", "amount paid", "paid", "fee paid", "charges"]
        case .feeCategory: ["fee category", "feecategory", "foia fee category", "requester category"]
        case .expedited: ["expedited", "expedited requested", "expeditedrequested", "expedited processing"]
        case .commercialUse: ["commercial use", "commercial", "iscommercialuse", "commercial requester"]
        case .recordsReceived: ["records received", "recordsreceived", "records received summary", "what was received", "records released"]
        case .referenceURL: ["url", "link", "reference url", "portal link", "portal url", "web link"]
        case .notes: ["notes", "comments", "description notes", "note", "remarks", "memo"]
        case .archivedDate: ["archived", "archived at", "date archived", "archived on"]
        case .acknowledgedDate: ["acknowledged", "date acknowledged", "acknowledged on", "acknowledgement date", "acknowledgment date", "ack date", "date received by agency"]
        case .responseDate: ["response date", "date of response", "responded", "responded on", "date responded", "reply date", "last reply", "last response", "response received"]
        case .workspaceName: ["workspace", "project", "investigation", "matter", "folder", "story"]
        case .statute: ["law", "statute", "jurisdiction", "act", "request type", "type", "regime"]
        }
    }
}

/// Parsed-but-not-yet-imported tabular data.
nonisolated struct ImportPreview: Sendable {
    var headers: [String]
    var rows: [[String]]
}

nonisolated struct ImportMapping: Sendable {
    /// Column index for each mapped field.
    var columns: [ImportField: Int] = [:]

    func value(_ field: ImportField, in row: [String]) -> String? {
        guard let index = columns[field], index < row.count else { return nil }
        var value = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
        // Undo ExportService.spreadsheetSafe: "'=…" was exported as text.
        if value.hasPrefix("'"), let next = value.dropFirst().first,
           ExportService.formulaTriggers.contains(next) {
            value.removeFirst()
        }
        return value.isEmpty ? nil : value
    }
}

nonisolated struct ImportResult: Sendable {
    var created = 0
    /// Every row not imported: untitled rows plus duplicates.
    var skipped = 0
    /// Rows left out because the library (or an earlier row of the same
    /// file) already has that request.
    var duplicates = 0
    /// Rows left out for want of a title.
    var untitled: Int { skipped - duplicates }
}

/// What importing a file would do right now, without doing it.
nonisolated struct ImportPlan: Sendable {
    var new = 0
    var duplicates = 0
    var untitled = 0
}

/// Recognises a request the library already has, so importing the same
/// file twice (or a sheet that overlaps what's already tracked) never makes
/// copies. A row is a duplicate when it carries a unique ID we already hold,
/// or the same confirmation number (at the same agency, when both name
/// one), or the same title, agency and filed date.
nonisolated struct ImportDuplicateIndex {
    private var uids = Set<UUID>()
    private var confirmations: [String: Set<String>] = [:]
    private var composites = Set<String>()

    private static func norm(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func day(_ date: Date?) -> String {
        guard let date else { return "" }
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    /// Whether `row` is already present. With `remember`, a row that isn't
    /// is recorded, so a repeat later in the same file is caught too.
    mutating func isDuplicate(
        uid: UUID?, title: String, agency: String, confirmation: String, filed: Date?, remember: Bool = true
    ) -> Bool {
        if let uid, uids.contains(uid) { return true }
        let agencyKey = Self.norm(agency)
        let confirmationKey = Self.norm(confirmation)
        if !confirmationKey.isEmpty, let known = confirmations[confirmationKey],
           known.contains(agencyKey) || known.contains("") || agencyKey.isEmpty {
            return true
        }
        let composite = [Self.norm(title), agencyKey, Self.day(filed)].joined(separator: "\u{1F}")
        if composites.contains(composite) { return true }
        if remember {
            if let uid { uids.insert(uid) }
            if !confirmationKey.isEmpty { confirmations[confirmationKey, default: []].insert(agencyKey) }
            composites.insert(composite)
        }
        return false
    }

    /// Seeds the index with what the library already holds.
    mutating func add(_ request: RecordsRequest) {
        _ = isDuplicate(
            uid: request.uid,
            title: request.displayTitle,
            agency: request.agency?.name ?? request.municipality,
            confirmation: request.confirmationNumber,
            filed: request.submittedAt
        )
    }
}

nonisolated enum ImportServiceError: Error, LocalizedError {
    case unreadable
    case emptyFile

    var errorDescription: String? {
        switch self {
        case .unreadable: "The file could not be read as a spreadsheet (CSV, Excel or JSON)."
        case .emptyFile: "The file contains no rows to import."
        }
    }
}

@MainActor
enum ImportService {
    // MARK: Preview

    static func preview(csvData data: Data) throws -> ImportPreview {
        var text = String(decoding: data, as: UTF8.self)
        if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
        let rows = CSV.parse(text)
        guard let headers = rows.first, rows.count > 1 else {
            throw ImportServiceError.emptyFile
        }
        return ImportPreview(headers: headers, rows: Array(rows.dropFirst()))
    }

    /// JSON import accepts an array of flat objects; keys become headers.
    static func preview(jsonData data: Data) throws -> ImportPreview {
        guard let objects = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !objects.isEmpty else {
            throw ImportServiceError.unreadable
        }
        var headers: [String] = []
        var seen = Set<String>()
        for object in objects {
            for key in object.keys.sorted() where seen.insert(key).inserted {
                headers.append(key)
            }
        }
        let rows = objects.map { object in
            headers.map { key in object[key].map(cellText) ?? "" }
        }
        return ImportPreview(headers: headers, rows: rows)
    }

    /// One JSON value as a cell. Arrays (a tag list, say) become the
    /// "; "-separated list a spreadsheet would hold; nested objects and
    /// nulls carry nothing importable.
    private static func cellText(_ value: Any) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        if let array = value as? [Any] {
            return array.map(cellText).filter { !$0.isEmpty }.joined(separator: "; ")
        }
        return ""
    }

    /// An Excel workbook's first sheet; the first non-blank row is the header.
    static func preview(xlsxData data: Data) throws -> ImportPreview {
        let rows = try XLSXReader.rows(of: data)
        guard let headers = rows.first, rows.count > 1 else { throw ImportServiceError.emptyFile }
        return ImportPreview(headers: headers, rows: Array(rows.dropFirst()))
    }

    /// A table pasted from a spreadsheet (tab-separated, as Numbers and
    /// Excel copy cells) or typed as CSV.
    static func preview(pastedText text: String) throws -> ImportPreview {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if lines.first?.contains("\t") == true {
            let rows = lines.map { $0.components(separatedBy: "\t") }
            let width = rows.map(\.count).max() ?? 0
            let padded = rows.map { $0 + Array(repeating: "", count: width - $0.count) }
            guard let headers = padded.first, padded.count > 1 else { throw ImportServiceError.emptyFile }
            return ImportPreview(headers: headers, rows: Array(padded.dropFirst()))
        }
        return try preview(csvData: Data(text.utf8))
    }

    static func preview(fileURL: URL) throws -> ImportPreview {
        let accessing = fileURL.startAccessingSecurityScopedResource()
        defer { if accessing { fileURL.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: fileURL)
        switch fileURL.pathExtension.lowercased() {
        case "json": return try preview(jsonData: data)
        case "xlsx": return try preview(xlsxData: data)
        case "tsv", "tab": return try preview(pastedText: String(decoding: data, as: UTF8.self))
        default: return try preview(csvData: data)
        }
    }

    // MARK: Mapping

    /// Best-effort automatic mapping from header names.
    static func guessMapping(headers: [String]) -> ImportMapping {
        var mapping = ImportMapping()
        for (index, header) in headers.enumerated() {
            let normalized = normalizedHeader(header)
            for field in ImportField.allCases where mapping.columns[field] == nil {
                if field.headerAliases.contains(where: { normalizedHeader($0) == normalized }) {
                    mapping.columns[field] = index
                    break
                }
            }
        }
        return mapping
    }

    /// A header reduced to lowercase letters and digits: spaces, case,
    /// underscores and punctuation don't decide whether a column maps.
    /// "#" reads as "number" ("Request #" is a request number, not a
    /// title), and a parenthetical note ("Filed (MM/DD/YYYY)") is dropped.
    static func normalizedHeader(_ header: String) -> String {
        var text = header.lowercased()
        if let open = text.firstIndex(of: "("), open != text.startIndex {
            text = String(text[..<open])
        }
        text = text.replacingOccurrences(of: "#", with: " number")
        return String(text.unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }

    // MARK: Plan

    /// Counts how many rows would be new, already in the library, or
    /// unusable (no title), so the preview can say so before anything is
    /// written.
    static func plan(preview: ImportPreview, mapping: ImportMapping, context: ModelContext) -> ImportPlan {
        var plan = ImportPlan()
        var index = ImportDuplicateIndex()
        for request in (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? [] { index.add(request) }
        for row in preview.rows {
            guard let title = mapping.value(.title, in: row) else {
                plan.untitled += 1
                continue
            }
            if index.isDuplicate(
                uid: mapping.value(.uid, in: row).flatMap(UUID.init(uuidString:)),
                title: title,
                agency: mapping.value(.agencyName, in: row) ?? mapping.value(.municipality, in: row) ?? "",
                confirmation: mapping.value(.confirmationNumber, in: row) ?? "",
                filed: mapping.value(.submittedDate, in: row).flatMap(parseDate)
            ) {
                plan.duplicates += 1
            } else {
                plan.new += 1
            }
        }
        return plan
    }

    // MARK: Apply

    static func apply(
        preview: ImportPreview,
        mapping: ImportMapping,
        workspace: Workspace?,
        statusCatalog: StatusCatalog,
        deadlineEngine: DeadlineEngine,
        context: ModelContext
    ) -> ImportResult {
        var result = ImportResult()
        var agencyCache: [String: Agency] = [:]
        let existingAgencies = (try? context.fetch(FetchDescriptor<Agency>())) ?? []
        for agency in existingAgencies {
            agencyCache[agency.name.lowercased()] = agency
        }

        let statusKeyByName = Dictionary(
            statusCatalog.definitions.map { ($0.name.lowercased(), $0.key) }
        ) { first, _ in first }

        // A row for a request we already have (same unique ID, same
        // confirmation number, or same title, agency and filed date) is a
        // re-import, not a new request.
        var duplicateIndex = ImportDuplicateIndex()
        for existing in (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? [] {
            duplicateIndex.add(existing)
        }

        for row in preview.rows {
            guard let title = mapping.value(.title, in: row), !title.isEmpty else {
                result.skipped += 1
                continue
            }

            let importedUID = mapping.value(.uid, in: row).flatMap(UUID.init(uuidString:))
            if duplicateIndex.isDuplicate(
                uid: importedUID,
                title: title,
                agency: mapping.value(.agencyName, in: row) ?? mapping.value(.municipality, in: row) ?? "",
                confirmation: mapping.value(.confirmationNumber, in: row) ?? "",
                filed: mapping.value(.submittedDate, in: row).flatMap(parseDate)
            ) {
                result.skipped += 1
                result.duplicates += 1
                continue
            }

            let request = RecordsRequest(title: title, workspace: workspace)
            if let importedUID {
                request.uid = importedUID
            }

            if let agencyName = mapping.value(.agencyName, in: row) {
                let key = agencyName.lowercased()
                let agency: Agency
                if let cached = agencyCache[key] {
                    agency = cached
                } else {
                    agency = Agency(name: agencyName)
                    agency.municipality = mapping.value(.municipality, in: row) ?? ""
                    agency.county = mapping.value(.county, in: row) ?? ""
                    agency.custodianName = mapping.value(.custodianName, in: row) ?? ""
                    context.insert(agency)
                    agencyCache[key] = agency
                }
                request.agency = agency
                request.adoptAgencyDefaults(from: agency)
            }

            request.municipality = mapping.value(.municipality, in: row) ?? request.municipality
            request.county = mapping.value(.county, in: row) ?? request.county
            request.custodianName = mapping.value(.custodianName, in: row) ?? request.custodianName
            request.requestText = mapping.value(.requestText, in: row) ?? ""
            request.confirmationNumber = mapping.value(.confirmationNumber, in: row) ?? ""
            request.assignedTo = mapping.value(.assignedTo, in: row) ?? ""
            request.recordsReceivedSummary = mapping.value(.recordsReceived, in: row) ?? ""
            request.referenceURLString = mapping.value(.referenceURL, in: row) ?? ""

            // An explicit method column wins over the agency's preference
            // adopted above.
            if let methodText = mapping.value(.submissionMethod, in: row),
               let method = submissionMethod(named: methodText) {
                request.submissionMethod = method
            }

            if let categoryText = mapping.value(.feeCategory, in: row),
               let category = feeCategory(named: categoryText) {
                request.foiaFeeCategory = category
            }
            if let expedited = mapping.value(.expedited, in: row).flatMap(parseBool) {
                request.expeditedRequested = expedited
            }
            if let commercial = mapping.value(.commercialUse, in: row).flatMap(parseBool) {
                request.isCommercialUse = commercial
            }
            // An archive date (our exports), or a plain Yes from a sheet
            // that only marks archived rows.
            if let archivedText = mapping.value(.archivedDate, in: row) {
                if let archived = parseDate(archivedText) {
                    request.archivedAt = archived
                } else if parseBool(archivedText) == true {
                    request.archivedAt = .now
                }
            }

            var statusFromFile = false
            if let statusName = mapping.value(.statusName, in: row) {
                let lowered = statusName.lowercased()
                if let key = statusKeyByName[lowered] ?? BuiltInStatus(rawValue: lowered)?.rawValue {
                    request.statusKey = key
                    statusFromFile = true
                }
            }

            var submittedDate: Date?
            if let dateText = mapping.value(.submittedDate, in: row),
               let submitted = parseDate(dateText) {
                submittedDate = submitted
                request.submittedAt = submitted
                request.statutoryDueAt = deadlineEngine.statutoryDueDate(
                    forSubmissionOn: submitted,
                    lawID: request.lawID
                )
            }

            // An explicit due-date column is the historical truth; it wins
            // over the recomputed statutory date.
            if let dueText = mapping.value(.dueDate, in: row),
               let due = parseDate(dueText) {
                request.statutoryDueAt = due
            }

            // A completion date resolves the request, unless the file names
            // a status that is still open: then the date can't be a
            // resolution (an open request with completedAt counts as both
            // open and resolved), so it is kept as the day a reply arrived.
            var completedDate: Date?
            var replyDate: Date?
            if let completedText = mapping.value(.completedDate, in: row),
               let completed = parseDate(completedText) {
                if !statusFromFile {
                    request.statusKey = BuiltInStatus.completed.rawValue
                }
                if statusCatalog.isOpen(request.statusKey) {
                    replyDate = completed
                } else {
                    completedDate = completed
                    request.completedAt = completed
                }
            }

            // Read whole or not at all, like a typed fee: Decimal(string:)
            // would take "12abc" as $12. Files carry US-formatted dollar
            // amounts (ours, and NJ/federal agency sheets) whatever this
            // Mac's locale is.
            if let feeText = mapping.value(.feesPaid, in: row) {
                if let amount = MoneyInput.amount(from: feeText, locale: feeLocale), amount > 0 {
                    let fee = FeeRecord(amount: amount, kind: .paid, note: "Imported", incurredAt: completedDate ?? replyDate ?? submittedDate ?? .now)
                    fee.request = request
                    context.insert(fee)
                }
            }

            if let tagText = mapping.value(.tags, in: row) {
                let names = tagText
                    .split(whereSeparator: { $0 == ";" || $0 == "," })
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .filter { !$0.isEmpty }
                for name in names {
                    request.addTag(TagService.findOrCreate(named: name, context: context))
                }
            }

            context.insert(request)

            if let noteText = mapping.value(.notes, in: row) {
                let note = Note(text: noteText)
                note.request = request
                context.insert(note)
            }

            // Timeline events are backdated to the imported dates so the
            // history reads correctly: Created → Submitted → Completed.
            let anchor = submittedDate ?? completedDate ?? replyDate
            if let anchor {
                request.createdAt = anchor
            }
            let created = TimelineEvent(
                kind: .created,
                detail: "Imported.",
                occurredAt: anchor?.addingTimeInterval(-60) ?? .now
            )
            created.request = request
            context.insert(created)

            if let submittedDate {
                let event = TimelineEvent(kind: .submitted, occurredAt: submittedDate)
                event.request = request
                context.insert(event)
            }
            if let replyDate {
                let event = TimelineEvent(kind: .responseReceived, occurredAt: replyDate)
                event.request = request
                context.insert(event)
            }
            if let completedDate {
                let statusEventKind = BuiltInStatus(rawValue: request.statusKey)?.timelineEventKind ?? .completed
                let event = TimelineEvent(kind: statusEventKind, occurredAt: completedDate)
                event.request = request
                context.insert(event)
            }

            result.created += 1
        }

        try? context.save()
        // A bulk change isn't one undoable step: the undo history ends here.
        context.clearUndoHistory()
        return result
    }

    // MARK: Field values

    /// The number format fee columns are read in.
    private static let feeLocale = Locale(identifier: "en_US")

    /// Matches a submission method by display name or raw value,
    /// case-insensitively — covers our own exports and hand-typed sheets.
    private static func submissionMethod(named text: String) -> SubmissionMethod? {
        SubmissionMethod.allCases.first {
            $0.displayName.caseInsensitiveCompare(text) == .orderedSame
                || $0.rawValue.caseInsensitiveCompare(text) == .orderedSame
        }
    }

    /// Matches a FOIA fee category by display name or raw value.
    private static func feeCategory(named text: String) -> FOIAFeeCategory? {
        FOIAFeeCategory.allCases.first {
            $0.displayName.caseInsensitiveCompare(text) == .orderedSame
                || $0.rawValue.caseInsensitiveCompare(text) == .orderedSame
        }
    }

    /// Accepts the boolean spellings a spreadsheet plausibly contains.
    static func parseBool(_ text: String) -> Bool? {
        switch text.trimmingCharacters(in: .whitespaces).lowercased() {
        case "yes", "y", "true", "1": true
        case "no", "n", "false", "0": false
        default: nil
        }
    }

    // MARK: Dates

    static func parseDate(_ text: String) -> Date? {
        ImportDateParser.parse(text)
    }
}

// MARK: - Tags

@MainActor
enum TagService {
    /// Case-insensitive find-or-create keeps tag names unique without a
    /// store-level constraint (which CloudKit sync would forbid).
    static func findOrCreate(named name: String, context: ModelContext) -> Tag {
        let existing = (try? context.fetch(FetchDescriptor<Tag>())) ?? []
        if let match = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            return match
        }
        let colors = CustodianPalette.hexValues
        let tag = Tag(name: name, colorHex: colors[abs(name.hashValue) % colors.count])
        context.insert(tag)
        return tag
    }
}
