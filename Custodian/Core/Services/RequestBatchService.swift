//
//  RequestBatchService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Reads a batch (one request sent to many agencies) as a grid: who has
//  been sent it, who answered, what they released and what they charged.
//  Nothing here is recomputed: overdue days come from the deadline
//  agenda, open or resolved from the status catalog, fees from
//  `FeeSettlement` and pages from the release ledger, so a batch's
//  figures agree with the request list, the Dashboard and the reports.
//  The batch's letters and its progress CSV are made here too. Changes
//  to a batch go through `RequestWorkflowService`. Built once in
//  AppEnvironment.
//

import Foundation
import SwiftData

/// Where one request in a batch stands.
nonisolated enum BatchStage: String, CaseIterable, Sendable {
    /// A draft: not sent to the agency yet.
    case notFiled = "not-filed"
    /// Sent; nothing back yet and not late.
    case waiting
    /// Sent, and the agency's response is past due.
    case overdue
    /// Still open, but the agency has replied at least once.
    case replied
    /// Closed: completed, denied, no records, withdrawn.
    case resolved

    var displayName: String {
        switch self {
        case .notFiled: "Not Filed"
        case .waiting: "Waiting"
        case .overdue: "Overdue"
        case .replied: "Reply Received"
        case .resolved: "Resolved"
        }
    }

    var systemImage: String {
        switch self {
        case .notFiled: "pencil.circle"
        case .waiting: "clock"
        case .overdue: "exclamationmark.triangle.fill"
        case .replied: "tray.and.arrow.down"
        case .resolved: "checkmark.circle.fill"
        }
    }

    /// The stage of a request with these facts. Resolved wins over
    /// everything; a late response wins over an earlier partial reply.
    static func stage(isOpen: Bool, isFiled: Bool, isOverdue: Bool, hasReply: Bool) -> BatchStage {
        if !isOpen { return .resolved }
        if !isFiled { return .notFiled }
        if isOverdue { return .overdue }
        return hasReply ? .replied : .waiting
    }
}

/// One line of a batch's grid: one agency's request.
nonisolated struct BatchRow: Identifiable, Equatable, Sendable {
    var requestUID: UUID
    var agencyName: String
    var referenceNumber: String
    /// The law's short name ("OPRA", "FOIA").
    var lawName: String
    var statusName: String
    var stage: BatchStage
    var filedOn: Date?
    /// The effective due date (override, then extension, then statutory).
    var dueOn: Date?
    /// Business days past due, as the deadline engine counts them; nil
    /// when the response isn't late.
    var businessDaysOverdue: Int?
    /// The last reply, or the day the request was resolved.
    var answeredOn: Date?
    var confirmationNumber: String
    var pages: ReleaseTotals
    var fees: FeeSettlement

    var id: UUID { requestUID }

    // Sort keys for the grid's columns: a blank date sorts after every
    // real one, and stages sort in the order a request moves through them.
    var filedSortKey: Date { filedOn ?? .distantFuture }
    var dueSortKey: Date { dueOn ?? .distantFuture }
    var answeredSortKey: Date { answeredOn ?? .distantFuture }
    var stageSortKey: Int { BatchStage.allCases.firstIndex(of: stage) ?? 0 }
}

/// A batch at a glance. Pure: counts and sums over its rows.
nonisolated struct BatchProgress: Equatable, Sendable {
    var requestCount = 0
    var notFiledCount = 0
    var waitingCount = 0
    var overdueCount = 0
    var repliedCount = 0
    var resolvedCount = 0
    var pages = ReleaseTotals()
    var fees = FeeSettlement.zero

    init(rows: [BatchRow]) {
        requestCount = rows.count
        for row in rows {
            switch row.stage {
            case .notFiled: notFiledCount += 1
            case .waiting: waitingCount += 1
            case .overdue: overdueCount += 1
            case .replied: repliedCount += 1
            case .resolved: resolvedCount += 1
            }
            pages.releasedInFull += row.pages.releasedInFull
            pages.releasedInPart += row.pages.releasedInPart
            pages.withheld += row.pages.withheld
            fees = fees + row.fees
        }
    }

    /// Requests sent to their agency.
    var filedCount: Int { requestCount - notFiledCount }

    /// Agencies that have replied at least once or closed the request.
    var answeredCount: Int { repliedCount + resolvedCount }

    /// Resolved requests as a share of the batch, 0…1.
    var resolvedShare: Double {
        requestCount == 0 ? 0 : Double(resolvedCount) / Double(requestCount)
    }

    /// "12 requests · 9 filed · 4 answered · 2 overdue". Overdue is left
    /// out when nothing is late.
    var summary: String {
        var parts = [
            "\(requestCount) request\(requestCount == 1 ? "" : "s")",
            "\(filedCount) filed",
            "\(answeredCount) answered",
        ]
        if overdueCount > 0 { parts.append("\(overdueCount) overdue") }
        return parts.joined(separator: " · ")
    }
}

/// A letter written for one request of a batch.
nonisolated struct BatchLetter: Identifiable, Sendable {
    var requestUID: UUID
    var agencyName: String
    /// File name without an extension: reference number, then agency.
    var fileName: String
    var document: GeneratedDocument

    var id: UUID { requestUID }
}

@MainActor
final class RequestBatchService {
    private let agenda: DeadlineAgendaService
    private let statusCatalog: StatusCatalog
    private let lawRegistry: LawRegistry
    private let generator: RequestGeneratorService
    private let settings: AppSettings

    init(
        agenda: DeadlineAgendaService,
        statusCatalog: StatusCatalog,
        lawRegistry: LawRegistry,
        generator: RequestGeneratorService,
        settings: AppSettings
    ) {
        self.agenda = agenda
        self.statusCatalog = statusCatalog
        self.lawRegistry = lawRegistry
        self.generator = generator
        self.settings = settings
    }

    // MARK: The grid

    /// The batch's grid, one row per request, by agency.
    func rows(for batch: RequestBatch, asOf now: Date = .now) -> [BatchRow] {
        batch.requestsByAgency.map { row(for: $0, asOf: now) }
    }

    func row(for request: RecordsRequest, asOf now: Date = .now) -> BatchRow {
        // An archived request has no running deadline anywhere else in
        // the app, so it is never late here either.
        let assessment = request.isArchived ? DeadlineAssessment.inactive : agenda.assessment(for: request, asOf: now)
        var daysOverdue: Int?
        if case .overdue(let days) = assessment.phase { daysOverdue = days }
        let isOpen = statusCatalog.isOpen(request.statusKey)
        return BatchRow(
            requestUID: request.uid,
            agencyName: request.agency?.displayName ?? request.custodianName,
            referenceNumber: request.registerID,
            lawName: lawRegistry.law(id: request.lawID)?.terminology.statuteShortName ?? "",
            statusName: statusCatalog.name(for: request.statusKey),
            stage: BatchStage.stage(
                isOpen: isOpen,
                isFiled: request.submittedAt != nil,
                isOverdue: assessment.isOverdue,
                hasReply: request.lastReplyAt != nil
            ),
            filedOn: request.submittedAt,
            dueOn: request.effectiveDueDate,
            businessDaysOverdue: daysOverdue,
            answeredOn: isOpen ? request.lastReplyAt : (request.completedAt ?? request.lastReplyAt),
            confirmationNumber: request.confirmationNumber,
            pages: request.releaseTotals,
            fees: request.feeSettlement
        )
    }

    func progress(for batch: RequestBatch, asOf now: Date = .now) -> BatchProgress {
        BatchProgress(rows: rows(for: batch, asOf: now))
    }

    // MARK: Progress CSV

    static let csvHeaders = [
        "Reference No.", "Agency", "Law", "Status", "Progress", "Filed", "Due",
        "Business Days Overdue", "Answered", "Confirmation #",
        "Pages in Full", "Pages in Part", "Pages Withheld",
        "Fees Charged", "Fees Paid", "Fees Outstanding", "Fees Waived", "UID",
    ]

    /// The grid as a spreadsheet: one line per agency, in the grid's
    /// order, written the way every other CSV export is (byte-order
    /// mark, cells that can't run as formulas).
    func csvData(for batch: RequestBatch, asOf now: Date = .now) -> Data {
        func day(_ date: Date?) -> String { date.map(ExportService.dateFormatter.string(from:)) ?? "" }
        var lines: [[String]] = [Self.csvHeaders]
        for row in rows(for: batch, asOf: now) {
            lines.append([
                row.referenceNumber, row.agencyName, row.lawName, row.statusName, row.stage.displayName,
                day(row.filedOn), day(row.dueOn), row.businessDaysOverdue.map { "\($0)" } ?? "",
                day(row.answeredOn), row.confirmationNumber,
                "\(row.pages.releasedInFull)", "\(row.pages.releasedInPart)", "\(row.pages.withheld)",
                "\(row.fees.billed)", "\(row.fees.paid)", "\(row.fees.outstanding)", "\(row.fees.waived)",
                row.requestUID.uuidString,
            ].map(ExportService.spreadsheetSafe))
        }
        return Data((ExportService.byteOrderMark + CSV.encode(lines)).utf8)
    }

    // MARK: Letters

    /// One request letter per request in the batch, each from the
    /// template `RequestGeneratorService.preferredTemplate` picks for
    /// that request (tailored to its agency, then written for its law,
    /// then the any-law letter), so every agency's letter cites its own
    /// statute and deadline. A request no template fits is left out.
    func letters(for batch: RequestBatch, templates: [RequestTemplate]) -> [BatchLetter] {
        var usedNames: Set<String> = []
        return batch.requestsByAgency.compactMap { request in
            guard let template = RequestGeneratorService.preferredTemplate(
                kind: .requestLetter, lawID: request.lawID, agency: request.agency, from: templates
            ) else { return nil }
            let document = generator.generate(from: template, request: request, agency: request.agency, settings: settings)
            let agencyName = request.agency?.displayName ?? request.custodianName
            var name = Self.fileName(referenceNumber: request.registerID, agencyName: agencyName)
            // Two agencies with one name and no reference numbers.
            var suffix = 2
            let base = name
            while !usedNames.insert(name.lowercased()).inserted {
                name = "\(base) \(suffix)"
                suffix += 1
            }
            return BatchLetter(requestUID: request.uid, agencyName: agencyName, fileName: name, document: document)
        }
    }

    /// Writes each letter as a PDF into `folder`, replacing a file of the
    /// same name. Returns the files written, in the letters' order.
    @discardableResult
    func writeLetters(_ letters: [BatchLetter], to folder: URL) throws -> [URL] {
        var written: [URL] = []
        for letter in letters {
            guard let data = PDFRenderer.renderLetter(title: letter.document.title, body: letter.document.body) else { continue }
            let url = folder.appending(path: letter.fileName + ".pdf")
            try data.write(to: url, options: .atomic)
            written.append(url)
        }
        return written
    }

    /// "R-042 Township of Example": safe as a file name on any volume.
    nonisolated static func fileName(referenceNumber: String, agencyName: String) -> String {
        let parts = [referenceNumber, agencyName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let joined = parts.isEmpty ? "Letter" : parts.joined(separator: " ")
        let forbidden = CharacterSet(charactersIn: "/:\\\0").union(.newlines).union(.controlCharacters)
        let cleaned = joined.unicodeScalars.map { forbidden.contains($0) ? "-" : String($0) }.joined()
        return String(cleaned.prefix(120))
    }
}
