//
//  ExportService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Structured export of requests: CSV (plain and Excel-flavored), JSON,
//  and Markdown. New formats implement `RequestExporting` and register in
//  `ExportFormat.allCases` — nothing else changes.
//

import AppKit
import Foundation
import SwiftData
import UniformTypeIdentifiers

nonisolated enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case csv
    case excelCSV = "excel-csv"
    case json
    case markdown

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .csv: "CSV"
        case .excelCSV: "CSV for Excel"
        case .json: "JSON"
        case .markdown: "Markdown"
        }
    }

    var fileExtension: String {
        switch self {
        case .csv, .excelCSV: "csv"
        case .json: "json"
        case .markdown: "md"
        }
    }

    var contentType: UTType {
        switch self {
        case .csv, .excelCSV: .commaSeparatedText
        case .json: .json
        case .markdown: UTType(filenameExtension: "md") ?? .plainText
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
        RequestExportRecord(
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
            archivedAt: request.archivedAt.map(dateFormatter.string(from:)) ?? ""
        )
    }

    // MARK: Encoders

    static let csvHeaders = [
        "UID", "Title", "Status", "Workspace", "Agency", "Municipality",
        "County", "Custodian", "Submitted", "Due", "Completed", "Method",
        "Confirmation #", "Assigned To", "Tags", "Fees Paid", "Fee Category",
        "Expedited", "Commercial Use", "Records Received", "URL", "Created",
        "Appeal Venue", "Appeal Filed", "Appeal Outcome", "Request Text",
        "Archived",
    ]

    static func csvData(_ requests: [RecordsRequest], statusCatalog: StatusCatalog, excelFlavored: Bool) -> Data {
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
                record.archivedAt,
            ].map(spreadsheetSafe))
        }
        var text = CSV.encode(rows)
        if excelFlavored {
            // UTF-8 BOM so Excel detects the encoding correctly.
            text = "\u{FEFF}" + text
        }
        return Data(text.utf8)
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

    static func markdownData(_ requests: [RecordsRequest], statusCatalog: StatusCatalog) -> Data {
        var lines: [String] = ["# Custodian Request Export", ""]
        lines.append("Exported \(Date.now.formatted(date: .long, time: .shortened)) — \(requests.count) request\(requests.count == 1 ? "" : "s")")
        lines.append("")
        for request in requests {
            let record = record(from: request, statusCatalog: statusCatalog)
            lines.append("## \(markdownCell(record.title.isEmpty ? "Untitled Request" : record.title))")
            lines.append("")
            lines.append("| Field | Value |")
            lines.append("| --- | --- |")
            lines.append("| Status | \(markdownCell(record.status)) |")
            if !record.workspace.isEmpty { lines.append("| Workspace | \(markdownCell(record.workspace)) |") }
            if !record.agency.isEmpty { lines.append("| Agency | \(markdownCell(record.agency)) |") }
            if !record.municipality.isEmpty { lines.append("| Municipality | \(markdownCell(record.municipality)) |") }
            if !record.county.isEmpty { lines.append("| County | \(markdownCell(record.county)) |") }
            if !record.submittedAt.isEmpty { lines.append("| Submitted | \(markdownCell(record.submittedAt)) |") }
            if !record.dueAt.isEmpty { lines.append("| Due | \(markdownCell(record.dueAt)) |") }
            if !record.completedAt.isEmpty { lines.append("| Completed | \(markdownCell(record.completedAt)) |") }
            if !record.confirmationNumber.isEmpty { lines.append("| Confirmation | \(markdownCell(record.confirmationNumber)) |") }
            if !record.tags.isEmpty { lines.append("| Tags | \(markdownCell(record.tags)) |") }
            if record.feesPaid != "0" { lines.append("| Fees Paid | $\(record.feesPaid) |") }
            if !record.feeCategory.isEmpty { lines.append("| Fee Category | \(markdownCell(record.feeCategory)) |") }
            if record.expeditedRequested == "Yes" { lines.append("| Expedited | Yes |") }
            if record.isCommercialUse == "Yes" { lines.append("| Commercial Use | Yes |") }
            if !record.archivedAt.isEmpty { lines.append("| Archived | \(markdownCell(record.archivedAt)) |") }
            lines.append("")
            if !record.requestText.isEmpty {
                lines.append(record.requestText)
                lines.append("")
            }
        }
        return Data(lines.joined(separator: "\n").utf8)
    }

    /// A value made safe for one Markdown table cell (or heading): pipes
    /// are escaped and line breaks folded into spaces, so a title or
    /// agency name can never split or end the row it sits in.
    static func markdownCell(_ value: String) -> String {
        value
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .replacingOccurrences(of: "|", with: "\\|")
    }

    static func data(for format: ExportFormat, requests: [RecordsRequest], statusCatalog: StatusCatalog) throws -> Data {
        switch format {
        case .csv: csvData(requests, statusCatalog: statusCatalog, excelFlavored: false)
        case .excelCSV: csvData(requests, statusCatalog: statusCatalog, excelFlavored: true)
        case .json: try jsonData(requests, statusCatalog: statusCatalog)
        case .markdown: markdownData(requests, statusCatalog: statusCatalog)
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
