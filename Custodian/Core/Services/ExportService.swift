//
//  ExportService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Structured export of requests: CSV and JSON. The CSV starts with a
//  UTF-8 byte-order mark, so Excel and Numbers both read it correctly.
//

import AppKit
import Foundation
import SwiftData
import UniformTypeIdentifiers

nonisolated enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case csv
    case json

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .csv: "CSV"
        case .json: "JSON"
        }
    }

    var fileExtension: String {
        switch self {
        case .csv: "csv"
        case .json: "json"
        }
    }

    var contentType: UTType {
        switch self {
        case .csv: .commaSeparatedText
        case .json: .json
        }
    }
}

/// Flat, Codable projection of a request used by JSON export and import
/// round-trips. Field names are the import vocabulary — treat as API.
nonisolated struct RequestExportRecord: Codable, Sendable {
    var uid: String
    var title: String
    var status: String
    var workspace: String
    var agency: String
    var municipality: String
    var county: String
    var custodian: String
    var requestText: String
    var submittedAt: String
    var dueAt: String
    var completedAt: String
    var submissionMethod: String
    var confirmationNumber: String
    var assignedTo: String
    var tags: String
    var feesPaid: String
    var feeCategory: String
    var expeditedRequested: String
    var isCommercialUse: String
    var recordsReceived: String
    var referenceURL: String
    var createdAt: String
    var appealVenue: String
    var appealFiled: String
    var appealOutcome: String
    /// When the request was archived; empty when it isn't.
    var archivedAt: String
    /// Release ledger totals; empty when nothing is recorded.
    var pagesReleasedInFull: String
    var pagesReleasedInPart: String
    var pagesWithheld: String
    /// The requests this one builds on, as "kind:UID; kind:UID" (see
    /// `RequestLinkExport`). Each link is listed once, on the request it
    /// was made from.
    var linkedRequests: String
    /// The batch the request was filed in (one request sent to many
    /// agencies): its name, and its id so two batches with one name
    /// stay apart. Both empty for a request on its own.
    var batch: String = ""
    var batchID: String = ""
}

/// Links in an export cell: "follow-up:<uid>; related:<uid>".
nonisolated enum RequestLinkExport {
    static func text(for links: [(kind: RequestLinkKind, uid: UUID)]) -> String {
        links.map { "\($0.kind.rawValue):\($0.uid.uuidString)" }.joined(separator: "; ")
    }

    /// The links a cell names. Entries that aren't "kind:UID" are left
    /// out; an unknown kind reads as related.
    static func links(in text: String) -> [(kind: RequestLinkKind, uid: UUID)] {
        text.split(separator: ";").compactMap { entry in
            let parts = entry.trimmingCharacters(in: .whitespaces).split(separator: ":", maxSplits: 1)
            guard parts.count == 2, let uid = UUID(uuidString: parts[1].trimmingCharacters(in: .whitespaces)) else { return nil }
            return (RequestLinkKind(rawValue: String(parts[0]).lowercased()) ?? .related, uid)
        }
    }
}

@MainActor
enum ExportService {
    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    // MARK: Projection

    static func record(from request: RecordsRequest, statusCatalog: StatusCatalog) -> RequestExportRecord {
        let totals = request.releaseTotals
        let hasReleases = !request.releaseList.isEmpty
        let links = (request.linksOut ?? [])
            .sorted { $0.createdAt < $1.createdAt }
            .compactMap { link in link.target.map { (kind: link.kind, uid: $0.uid) } }
        return RequestExportRecord(
            uid: request.uid.uuidString,
            title: request.title,
            status: statusCatalog.name(for: request.statusKey),
            workspace: request.workspace?.name ?? "",
            agency: request.agency?.name ?? "",
            municipality: request.municipality,
            county: request.county,
            custodian: request.custodianName,
            requestText: request.requestText,
            submittedAt: request.submittedAt.map(dateFormatter.string(from:)) ?? "",
            dueAt: request.effectiveDueDate.map(dateFormatter.string(from:)) ?? "",
            completedAt: request.completedAt.map(dateFormatter.string(from:)) ?? "",
            submissionMethod: request.submissionMethod.displayName,
            confirmationNumber: request.confirmationNumber,
            assignedTo: request.assignedTo,
            tags: request.tagList.map(\.name).sorted().joined(separator: "; "),
            feesPaid: "\(request.feeSettlement.paid)",
            feeCategory: request.foiaFeeCategory?.displayName ?? "",
            expeditedRequested: request.expeditedRequested ? "Yes" : "No",
            isCommercialUse: request.isCommercialUse ? "Yes" : "No",
            recordsReceived: request.recordsReceivedSummary,
            referenceURL: request.referenceURLString,
            createdAt: dateFormatter.string(from: request.createdAt),
            appealVenue: request.currentAppeal?.venueName ?? "",
            appealFiled: request.currentAppeal?.filedOn.map(dateFormatter.string(from:)) ?? "",
            appealOutcome: request.currentAppeal?.outcome?.displayName ?? "",
            archivedAt: request.archivedAt.map(dateFormatter.string(from:)) ?? "",
            pagesReleasedInFull: hasReleases ? "\(totals.releasedInFull)" : "",
            pagesReleasedInPart: hasReleases ? "\(totals.releasedInPart)" : "",
            pagesWithheld: hasReleases ? "\(totals.withheld)" : "",
            linkedRequests: RequestLinkExport.text(for: links),
            batch: request.batch?.name ?? "",
            batchID: request.batch?.uid.uuidString ?? ""
        )
    }

    // MARK: Encoders

    static let csvHeaders = [
        "UID", "Title", "Status", "Workspace", "Agency", "Municipality",
        "County", "Custodian", "Submitted", "Due", "Completed", "Method",
        "Confirmation #", "Assigned To", "Tags", "Fees Paid", "Fee Category",
        "Expedited", "Commercial Use", "Records Received", "URL", "Created",
        "Appeal Venue", "Appeal Filed", "Appeal Outcome", "Request Text",
        "Archived", "Pages in Full", "Pages in Part", "Pages Withheld",
        "Linked Requests", "Batch", "Batch ID",
    ]

    /// The byte-order mark every CSV export starts with. Excel needs it to
    /// read accented names as UTF-8; Numbers and ImportService ignore it.
    nonisolated static let byteOrderMark = "\u{FEFF}"

    static func csvData(_ requests: [RecordsRequest], statusCatalog: StatusCatalog) -> Data {
        var rows: [[String]] = [csvHeaders]
        for request in requests {
            let record = record(from: request, statusCatalog: statusCatalog)
            rows.append([
                record.uid, record.title, record.status, record.workspace,
                record.agency, record.municipality, record.county,
                record.custodian, record.submittedAt, record.dueAt,
                record.completedAt, record.submissionMethod,
                record.confirmationNumber, record.assignedTo, record.tags,
                record.feesPaid, record.feeCategory, record.expeditedRequested,
                record.isCommercialUse, record.recordsReceived,
                record.referenceURL, record.createdAt, record.appealVenue,
                record.appealFiled, record.appealOutcome, record.requestText,
                record.archivedAt, record.pagesReleasedInFull,
                record.pagesReleasedInPart, record.pagesWithheld,
                record.linkedRequests, record.batch, record.batchID,
            ].map(spreadsheetSafe))
        }
        return Data((byteOrderMark + CSV.encode(rows)).utf8)
    }

    /// Characters that make Excel and Numbers read a cell as a formula.
    nonisolated static let formulaTriggers: Set<Character> = ["=", "+", "-", "@", "\t", "\r"]

    /// A CSV cell that a spreadsheet shows as text. A request title or an
    /// agency's reply starting with "=" or "@" would otherwise run as a
    /// formula the moment the export is opened (including HYPERLINK and
    /// external-data formulas). The leading apostrophe is the spreadsheet
    /// convention for "this is text", and ImportService removes it again.
    nonisolated static func spreadsheetSafe(_ value: String) -> String {
        guard let first = value.first, formulaTriggers.contains(first) else { return value }
        return "'" + value
    }

    static func jsonData(_ requests: [RecordsRequest], statusCatalog: StatusCatalog) throws -> Data {
        let records = requests.map { record(from: $0, statusCatalog: statusCatalog) }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(records)
    }

    static func data(for format: ExportFormat, requests: [RecordsRequest], statusCatalog: StatusCatalog) throws -> Data {
        switch format {
        case .csv: csvData(requests, statusCatalog: statusCatalog)
        case .json: try jsonData(requests, statusCatalog: statusCatalog)
        }
    }

    // MARK: Saving

    /// Standard save panel; returns the chosen destination or nil.
    static func promptForSaveLocation(suggestedName: String, contentType: UTType) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [contentType]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    @discardableResult
    static func save(data: Data, suggestedName: String, contentType: UTType) -> URL? {
        guard let url = promptForSaveLocation(suggestedName: suggestedName, contentType: contentType) else {
            return nil
        }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            NSAlert(error: error).runModal()
            return nil
        }
    }
}
