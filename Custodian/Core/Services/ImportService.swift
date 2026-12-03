//
//  ImportService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reading request spreadsheets: CSV, Excel (.xlsx), JSON and pasted
//  tables become an ImportPreview, and header names map onto request
//  fields. Planning and applying an import is ImportEngine's job.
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
    case pagesInFull
    case pagesInPart
    case pagesWithheld
    case linkedRequests
    case batchName
    case batchID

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
        case .pagesInFull: "Pages Released in Full"
        case .pagesInPart: "Pages Released in Part"
        case .pagesWithheld: "Pages Withheld"
        case .linkedRequests: "Linked Requests"
        case .batchName: "Batch"
        case .batchID: "Batch ID"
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
        case .pagesInFull: ["pages in full", "pages released in full", "pages released", "pages granted in full", "full pages"]
        case .pagesInPart: ["pages in part", "pages released in part", "pages redacted", "pages granted in part", "partial pages"]
        case .pagesWithheld: ["pages withheld", "pages denied", "withheld pages", "pages withheld in full"]
        case .linkedRequests: ["linked requests", "links", "related requests"]
        case .batchName: ["batch", "batch name", "batch request"]
        case .batchID: ["batch id", "batchid", "batch uid"]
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

    /// The named columns no field uses: what the header rules (and the
    /// remembered layout) couldn't place. Columns without a header are
    /// left out, since there is nothing to recognise them by.
    func unmappedColumns(headers: [String]) -> [Int] {
        let used = Set(columns.values)
        return headers.indices.filter { index in
            !used.contains(index) && !headers[index].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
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
