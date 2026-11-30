//
//  CorrectionsService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Applies a corrections file: a JSON list of edits to existing requests
//  (status changes, recorded responses, extensions, appeals, fees,
//  milestones, workspace moves and a short list of field edits). Every
//  edit goes through `RequestWorkflowService` or an ordinary property edit
//  on the main `ModelContext`, so CloudKit mirroring, undo bookkeeping and
//  notification scheduling behave exactly as for an edit made in the UI.
//
//  The service is built for being run twice and for being run on a library
//  that is only partly in the state the file expects:
//  - A request is found by its register id, or by title and filing date.
//    A reference that finds no request, or more than one, refuses the
//    whole file: nothing is applied and the report says why.
//  - Each edit checks the request first and does nothing when the request
//    already has the value (the report says "already in place").
//  - Every edit, applied or skipped, is listed in the report.
//

import CryptoKit
import Foundation
import SwiftData

// MARK: - File format

/// The file: `{"format": "custodian-corrections/1", "requests": [...]}`.
nonisolated struct CorrectionsFile: Codable, Sendable {
    static let formatID = "custodian-corrections/1"

    var format: String
    var name: String?
    var generated: String?
    var note: String?
    var requests: [CorrectionRequest]
}

/// All edits for one request.
nonisolated struct CorrectionRequest: Codable, Sendable {
    var ref: CorrectionRef
    var ops: [CorrectionOp]
}

/// How a request is found. `registerID` is tried first; `title` (with
/// `submittedOn`, when given) finds requests entered by hand that have no
/// register row. `expectTitle` is a safety check on whatever was found.
nonisolated struct CorrectionRef: Codable, Sendable {
    var registerID: String?
    var title: String?
    var submittedOn: String?
    var expectTitle: String?

    var label: String {
        registerID ?? title.map { "“\($0)”" } ?? "(no reference)"
    }
}

/// One edit. `op` selects which of the other fields are read:
/// - `setStatus`: status, on?, note?
/// - `recordResponse`: outcome (complete|partial|no-records|denied), summary, on
/// - `grantExtension`: until, noticeOn?, note?
/// - `startAppeal`: venueID, venueName, deniedOn?, filedOn?, docket?, appealStatus (preparing|filed), note?
/// - `addFee`: kind (estimated|charged|paid|refunded|waived), amount, date, note?
/// - `addMilestone`: kind? (a timeline kind, default custom), title, detail?, date
/// - `removeEvent`: kind, date, detail? (exact text of the entry to remove)
/// - `moveToWorkspace`: workspace (name)
/// - `setField`: field (completedAt|acknowledgedAt|lastReplyAt|confirmationNumber|recordsReceivedSummary), value (null clears)
/// Dates are `yyyy-MM-dd`.
nonisolated struct CorrectionOp: Codable, Sendable {
    var op: String
    var status: String?
    var outcome: String?
    var summary: String?
    var on: String?
    var note: String?
    var until: String?
    var noticeOn: String?
    var venueID: String?
    var venueName: String?
    var deniedOn: String?
    var filedOn: String?
    var docket: String?
    var appealStatus: String?
    var kind: String?
    var amount: Decimal?
    var date: String?
    var title: String?
    var detail: String?
    var workspace: String?
    var field: String?
    var value: String?
}

// MARK: - Report

nonisolated enum CorrectionResult: String, Codable, Sendable {
    case applied
    case alreadyInPlace = "already-in-place"
    case refused
}

nonisolated struct CorrectionLogEntry: Codable, Sendable, Equatable {
    var request: String
    var op: String
    var result: CorrectionResult
    var detail: String
}

nonisolated struct CorrectionsReport: Codable, Sendable {
    var fileName: String
    var sha256: String
    var startedAt: Date
    var requestCount: Int
    var opCount: Int
    var entries: [CorrectionLogEntry]
    /// Set when the file could not be read or used at all.
    var fatalError: String?

    var appliedCount: Int { entries.filter { $0.result == .applied }.count }
    var alreadyInPlaceCount: Int { entries.filter { $0.result == .alreadyInPlace }.count }
    var refusedCount: Int { entries.filter { $0.result == .refused }.count + (fatalError == nil ? 0 : 1) }
    /// True when the file was used (not refused), whether or not it
    /// changed anything.
    var wasApplied: Bool { refusedCount == 0 }

    var summary: String {
        if let fatalError { return "Refused: \(fatalError)" }
        if refusedCount > 0 { return "Refused: \(refusedCount) problem(s); nothing was changed." }
        return "\(appliedCount) change(s) applied, \(alreadyInPlaceCount) already in place."
    }

    /// Plain-text report, one line per edit.
    func text() -> String {
        var lines = [
            "Custodian corrections report",
            "File: \(fileName)",
            "SHA-256: \(sha256)",
            "Run: \(ISO8601DateFormatter().string(from: startedAt))",
            "Requests: \(requestCount), edits: \(opCount)",
            "Result: \(summary)",
            "",
        ]
        if let fatalError { lines.append("REFUSED  \(fatalError)") }
        for entry in entries {
            let tag: String
            switch entry.result {
            case .applied: tag = "APPLIED "
            case .alreadyInPlace: tag = "IN PLACE"
            case .refused: tag = "REFUSED "
            }
            lines.append("\(tag)  \(entry.request)  \(entry.op)  \(entry.detail)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    func jsonData() -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try? encoder.encode(self)
    }
}

// MARK: - Service

/// Why a reference or an edit was refused.
nonisolated struct CorrectionProblem: Error, ExpressibleByStringInterpolation, Sendable {
    var message: String
    init(stringLiteral value: String) { message = value }
}

@MainActor
struct CorrectionsService {
    let workflow: RequestWorkflowService
    let statusCatalog: StatusCatalog
    var calendar: Calendar = .current

    static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Number of requests and edits in a file, for a confirmation prompt;
    /// nil when it isn't a corrections file.
    static func counts(in data: Data) -> (requests: Int, edits: Int)? {
        guard let file = try? JSONDecoder().decode(CorrectionsFile.self, from: data),
              file.format == CorrectionsFile.formatID else { return nil }
        return (file.requests.count, file.requests.reduce(0) { $0 + $1.ops.count })
    }

    // MARK: Apply

    func apply(data: Data, fileName: String, context: ModelContext, now: Date = .now) -> CorrectionsReport {
        var report = CorrectionsReport(
            fileName: fileName, sha256: Self.sha256Hex(of: data), startedAt: now,
            requestCount: 0, opCount: 0, entries: [], fatalError: nil
        )
        let file: CorrectionsFile
        do {
            file = try JSONDecoder().decode(CorrectionsFile.self, from: data)
        } catch {
            report.fatalError = "not a corrections file (\(error.localizedDescription))"
            return report
        }
        guard file.format == CorrectionsFile.formatID else {
            report.fatalError = "unknown format “\(file.format)” (expected \(CorrectionsFile.formatID))"
            return report
        }
        report.requestCount = file.requests.count
        report.opCount = file.requests.reduce(0) { $0 + $1.ops.count }

        // Phase 1: resolve every reference and check every edit. One problem
        // anywhere refuses the whole file, so it is never half applied.
        let library = Library(context: context)
        var plan: [(request: RecordsRequest, label: String, ops: [(CorrectionOp, Action)])] = []
        for item in file.requests {
            let label = item.ref.label
            switch resolve(item.ref, in: library) {
            case .failure(let problem):
                report.entries.append(.init(request: label, op: "-", result: .refused, detail: problem.message))
                continue
            case .success(let request):
                var prepared: [(CorrectionOp, Action)] = []
                for op in item.ops {
                    switch prepare(op, for: request, library: library) {
                    case .failure(let problem):
                        report.entries.append(.init(request: label, op: op.op, result: .refused, detail: problem.message))
                    case .success(let action):
                        prepared.append((op, action))
                    }
                }
                plan.append((request, label, prepared))
            }
        }
        guard report.refusedCount == 0 else { return report }

        // Phase 2: apply.
        for item in plan {
            for (op, action) in item.ops {
                let (result, detail) = execute(action, on: item.request, context: context, now: now)
                report.entries.append(.init(request: item.label, op: op.op, result: result, detail: detail))
            }
        }
        try? context.save()
        // A bulk change isn't one undoable step: the undo history ends here.
        context.clearUndoHistory()
        workflow.rescheduleNotifications(context: context)
        return report
    }

    // MARK: Library lookup

    private struct Library {
        var requests: [RecordsRequest]
        var workspaces: [Workspace]

        init(context: ModelContext) {
            requests = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
            workspaces = (try? context.fetch(FetchDescriptor<Workspace>())) ?? []
        }
    }

    private static func normalized(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private func resolve(_ ref: CorrectionRef, in library: Library) -> Result<RecordsRequest, CorrectionProblem> {
        var found: RecordsRequest?
        if let id = ref.registerID?.trimmingCharacters(in: .whitespaces), !id.isEmpty {
            let matches = library.requests.filter { $0.registerID == id }
            if matches.count > 1 { return .failure("register id \(id) matches \(matches.count) requests") }
            found = matches.first
        }
        if found == nil, let title = ref.title, !title.isEmpty {
            var matches = library.requests.filter { Self.normalized($0.title) == Self.normalized(title) }
            if let day = ref.submittedOn {
                guard let date = parseDay(day) else { return .failure("bad submittedOn “\(day)”") }
                matches = matches.filter { $0.submittedAt.map { calendar.isDate($0, inSameDayAs: date) } ?? false }
            }
            if matches.count > 1 { return .failure("title “\(title)” matches \(matches.count) requests") }
            found = matches.first
        }
        guard let request = found else {
            return .failure("no such request (unknown id; nothing guessed)")
        }
        if let expected = ref.expectTitle, !expected.isEmpty,
           !Self.normalized(request.title).hasPrefix(Self.normalized(expected)) {
            return .failure("title mismatch: the request found is “\(request.title)”, the file expects “\(expected)…”")
        }
        return .success(request)
    }

    // MARK: Preparing edits

    private enum Field: String {
        case completedAt, acknowledgedAt, lastReplyAt, confirmationNumber, recordsReceivedSummary
    }

    private enum Action {
        case setStatus(key: String, on: Date?, note: String)
        case recordResponse(ResponseOutcome, summary: String, on: Date)
        case grantExtension(until: Date, noticeOn: Date?, note: String)
        case startAppeal(venue: AppealVenue, deniedOn: Date?, filedOn: Date?, docket: String, filed: Bool, notes: String)
        case addFee(FeeKind, amount: Decimal, on: Date, note: String)
        case addMilestone(TimelineEventKind, title: String, detail: String, on: Date)
        case removeEvent(TimelineEventKind, on: Date, detail: String?)
        case move(Workspace)
        case setDate(Field, Date?)
        case setText(Field, String)
    }

    private func parseDay(_ text: String) -> Date? {
        guard text.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return RecordsRegister.parseDate(text, calendar: calendar)
    }

    private func prepare(_ op: CorrectionOp, for request: RecordsRequest, library: Library) -> Result<Action, CorrectionProblem> {
        func day(_ name: String, _ text: String?, required: Bool) -> Result<Date?, CorrectionProblem> {
            guard let text, !text.isEmpty else {
                return required ? .failure("missing \(name)") : .success(nil)
            }
            guard let date = parseDay(text) else { return .failure("bad date for \(name): “\(text)” (use yyyy-MM-dd)") }
            return .success(date)
        }
        func required(_ name: String, _ text: String?) -> Result<Date, CorrectionProblem> {
            switch day(name, text, required: true) {
            case .failure(let problem): .failure(problem)
            case .success(let date): .success(date!)
            }
        }

        switch op.op {
        case "setStatus":
            guard let key = op.status, BuiltInStatus(rawValue: key) != nil || statusCatalog.definition(for: key) != nil else {
                return .failure("unknown status “\(op.status ?? "")”")
            }
            if case .failure(let p) = day("on", op.on, required: false) { return .failure(p) }
            return .success(.setStatus(key: key, on: parse(op.on), note: op.note ?? ""))

        case "recordResponse":
            guard let raw = op.outcome, let outcome = ResponseOutcome(rawValue: raw) else {
                return .failure("unknown outcome “\(op.outcome ?? "")”")
            }
            switch required("on", op.on) {
            case .failure(let p): return .failure(p)
            case .success(let date): return .success(.recordResponse(outcome, summary: op.summary ?? "", on: date))
            }

        case "grantExtension":
            switch required("until", op.until) {
            case .failure(let p): return .failure(p)
            case .success(let until):
                if case .failure(let p) = day("noticeOn", op.noticeOn, required: false) { return .failure(p) }
                return .success(.grantExtension(until: until, noticeOn: parse(op.noticeOn), note: op.note ?? ""))
            }

        case "startAppeal":
            guard let venueID = op.venueID, !venueID.isEmpty else { return .failure("missing venueID") }
            for (name, text) in [("deniedOn", op.deniedOn), ("filedOn", op.filedOn)] {
                if case .failure(let p) = day(name, text, required: false) { return .failure(p) }
            }
            let status = op.appealStatus ?? "filed"
            guard status == "filed" || status == "preparing" else { return .failure("unknown appealStatus “\(status)”") }
            let venue = AppealVenue(
                id: venueID, name: op.venueName ?? venueID,
                summary: "Recorded from a corrections file.", filingWindow: nil
            )
            return .success(.startAppeal(
                venue: venue, deniedOn: parse(op.deniedOn), filedOn: parse(op.filedOn),
                docket: op.docket ?? "", filed: status == "filed", notes: op.note ?? ""
            ))

        case "addFee":
            guard let raw = op.kind, let kind = FeeKind(rawValue: raw) else { return .failure("unknown fee kind “\(op.kind ?? "")”") }
            guard let amount = op.amount, amount >= 0 else { return .failure("missing or negative amount") }
            switch required("date", op.date) {
            case .failure(let p): return .failure(p)
            case .success(let date): return .success(.addFee(kind, amount: amount, on: date, note: op.note ?? ""))
            }

        case "addMilestone":
            let kind: TimelineEventKind
            if let raw = op.kind {
                guard let parsed = TimelineEventKind(rawValue: raw) else { return .failure("unknown timeline kind “\(raw)”") }
                kind = parsed
            } else {
                kind = .custom
            }
            guard let title = op.title, !title.isEmpty else { return .failure("missing title") }
            switch required("date", op.date) {
            case .failure(let p): return .failure(p)
            case .success(let date): return .success(.addMilestone(kind, title: title, detail: op.detail ?? "", on: date))
            }

        case "removeEvent":
            guard let raw = op.kind, let kind = TimelineEventKind(rawValue: raw) else {
                return .failure("unknown timeline kind “\(op.kind ?? "")”")
            }
            switch required("date", op.date) {
            case .failure(let p): return .failure(p)
            case .success(let date): return .success(.removeEvent(kind, on: date, detail: op.detail))
            }

        case "moveToWorkspace":
            guard let name = op.workspace, !name.isEmpty else { return .failure("missing workspace") }
            let matches = library.workspaces.filter { $0.name.caseInsensitiveCompare(name) == .orderedSame }
            guard matches.count == 1, let workspace = matches.first else {
                return .failure(matches.isEmpty ? "unknown workspace “\(name)”" : "workspace “\(name)” is ambiguous")
            }
            return .success(.move(workspace))

        case "setField":
            guard let raw = op.field, let field = Field(rawValue: raw) else {
                return .failure("field “\(op.field ?? "")” is not editable by a corrections file")
            }
            switch field {
            case .completedAt, .acknowledgedAt, .lastReplyAt:
                if case .failure(let p) = day(raw, op.value, required: false) { return .failure(p) }
                return .success(.setDate(field, parse(op.value)))
            case .confirmationNumber, .recordsReceivedSummary:
                return .success(.setText(field, op.value ?? ""))
            }

        default:
            return .failure("unknown op “\(op.op)”")
        }
    }

    private func parse(_ text: String?) -> Date? {
        text.flatMap { parseDay($0) }
    }

    // MARK: Executing edits

    private func dayText(_ date: Date?) -> String {
        guard let date else { return "none" }
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private func sameDay(_ a: Date?, _ b: Date?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (let a?, let b?): calendar.isDate(a, inSameDayAs: b)
        default: false
        }
    }

    private func hasEvent(_ request: RecordsRequest, kind: TimelineEventKind, on date: Date, title: String? = nil) -> Bool {
        request.eventList.contains { event in
            event.kind == kind && calendar.isDate(event.occurredAt, inSameDayAs: date)
                && (title.map { event.title == $0 } ?? true)
        }
    }

    private func execute(
        _ action: Action, on request: RecordsRequest, context: ModelContext, now: Date
    ) -> (CorrectionResult, String) {
        switch action {
        case .setStatus(let key, let date, let note):
            guard request.statusKey != key else { return (.alreadyInPlace, "status already \(statusCatalog.name(for: key))") }
            let old = statusCatalog.name(for: request.statusKey)
            workflow.changeStatus(request, to: key, note: note, on: date ?? now, context: context)
            return (.applied, "status \(old) → \(statusCatalog.name(for: key))")

        case .recordResponse(let outcome, let summary, let date):
            let sameStatus = request.statusKey == outcome.statusKey
            let sameCompletion = outcome.isTerminal ? sameDay(request.completedAt, date) : request.completedAt == nil
            let sameSummary = summary.isEmpty || request.recordsReceivedSummary == summary
            if sameStatus && sameCompletion && sameSummary {
                return (.alreadyInPlace, "\(outcome.displayName) on \(dayText(date)) already recorded")
            }
            if sameStatus && hasEvent(request, kind: outcome.eventKind, on: date) {
                // The outcome is on the timeline (a register sync wrote it):
                // fix the fields without adding a second entry.
                if !summary.isEmpty { request.recordsReceivedSummary = summary }
                if outcome.isTerminal { request.completedAt = date }
                request.updatedAt = now
                return (.applied, "\(outcome.displayName): completed \(dayText(date)), summary set; timeline entry already there")
            }
            let oldStatus = statusCatalog.name(for: request.statusKey)
            workflow.recordResponse(request, outcome: outcome, summary: summary, on: date, context: context)
            return (.applied, "\(oldStatus) → \(outcome.displayName), \(dayText(date)); summary set")

        case .grantExtension(let until, let noticeOn, let note):
            if request.statusKey == BuiltInStatus.extensionGranted.rawValue, sameDay(request.extendedDueAt, until),
               noticeOn == nil || sameDay(request.extensionNoticeOn, noticeOn) {
                return (.alreadyInPlace, "extension to \(dayText(until)) already recorded")
            }
            let old = statusCatalog.name(for: request.statusKey)
            workflow.grantExtension(request, until: until, tier: nil, noticeOn: noticeOn, note: note, on: noticeOn ?? now, context: context)
            return (.applied, "\(old) → Extension Granted until \(dayText(until)), notice \(dayText(noticeOn))")

        case .startAppeal(let venue, let deniedOn, let filedOn, let docket, let filed, let notes):
            if let existing = request.appealList.first(where: {
                $0.venueID == venue.id && $0.status != .withdrawn && (docket.isEmpty || $0.docketNumber == docket || $0.docketNumber.isEmpty)
            }) {
                return (.alreadyInPlace, "appeal “\(existing.displayVenueName)” already recorded (\(existing.status.displayName))")
            }
            // The denial being appealed: the date given, else the filing
            // date, else when the request was resolved or last answered.
            var assumed = ""
            let denied: Date
            if let deniedOn {
                denied = deniedOn
            } else if let fallback = filedOn ?? request.completedAt ?? request.lastReplyAt ?? request.submittedAt {
                denied = fallback
                assumed = " (denial date not given: \(dayText(fallback)) used)"
            } else {
                denied = now
                assumed = " (denial date not given: today used)"
            }
            let appeal = workflow.startAppeal(for: request, venue: venue, deniedOn: denied, notes: notes, context: context)
            var detail = "appeal started with \(venue.name)\(assumed)"
            if filed {
                if let filedOn {
                    workflow.markAppealFiled(appeal, on: filedOn, docketNumber: docket, context: context)
                    detail += ", filed \(dayText(filedOn))"
                } else {
                    // Filed on a date nobody recorded: mark it filed without one.
                    appeal.status = .filed
                    if !docket.isEmpty { appeal.docketNumber = docket }
                    appeal.updatedAt = now
                    if request.statusKey != BuiltInStatus.appealed.rawValue {
                        workflow.changeStatus(request, to: BuiltInStatus.appealed.rawValue,
                                              note: "Appeal filed (date not recorded).", on: now, context: context)
                    }
                    detail += ", marked filed (filing date not recorded)"
                }
            }
            if !docket.isEmpty { detail += ", docket \(docket)" }
            return (.applied, detail)

        case .addFee(let kind, let amount, let date, let note):
            if request.feeList.contains(where: { $0.kind == kind && $0.amount == amount && sameDay($0.incurredAt, date) }) {
                return (.alreadyInPlace, "\(kind.displayName) fee \(amount) on \(dayText(date)) already recorded")
            }
            workflow.addFee(amount: amount, kind: kind, note: note, on: date, to: request, context: context)
            return (.applied, "fee \(kind.displayName) \(amount) on \(dayText(date))")

        case .addMilestone(let kind, let title, let detail, let date):
            let duplicate = kind == .custom
                ? hasEvent(request, kind: .custom, on: date, title: title)
                : hasEvent(request, kind: kind, on: date)
            if duplicate { return (.alreadyInPlace, "\(kind.displayName) “\(title)” on \(dayText(date)) already on the timeline") }
            workflow.addMilestone(title: title, detail: detail, date: date, kind: kind, to: request, context: context)
            return (.applied, "milestone \(kind.displayName) “\(title)” on \(dayText(date))")

        case .removeEvent(let kind, let date, let detail):
            let matches = request.eventList.filter { event in
                event.kind == kind && calendar.isDate(event.occurredAt, inSameDayAs: date)
                    && (detail == nil || event.detail == detail)
            }
            guard !matches.isEmpty else { return (.alreadyInPlace, "no \(kind.displayName) entry on \(dayText(date)) to remove") }
            for event in matches { workflow.deleteEvent(event, context: context) }
            return (.applied, "removed \(matches.count) \(kind.displayName) entry on \(dayText(date))")

        case .move(let workspace):
            guard request.workspace?.persistentModelID != workspace.persistentModelID else {
                return (.alreadyInPlace, "already in “\(workspace.displayName)”")
            }
            let from = request.workspace?.displayName ?? "no workspace"
            workflow.move(request, to: workspace, context: context)
            return (.applied, "moved “\(from)” → “\(workspace.displayName)”")

        case .setDate(let field, let value):
            let current: Date?
            switch field {
            case .completedAt: current = request.completedAt
            case .acknowledgedAt: current = request.acknowledgedAt
            case .lastReplyAt: current = request.lastReplyAt
            default: current = nil
            }
            guard !sameDay(current, value) else { return (.alreadyInPlace, "\(field.rawValue) already \(dayText(value))") }
            switch field {
            case .completedAt: request.completedAt = value
            case .acknowledgedAt: request.acknowledgedAt = value
            case .lastReplyAt: request.lastReplyAt = value
            default: break
            }
            request.updatedAt = now
            return (.applied, "\(field.rawValue) \(dayText(current)) → \(dayText(value))")

        case .setText(let field, let value):
            let current: String
            switch field {
            case .confirmationNumber: current = request.confirmationNumber
            case .recordsReceivedSummary: current = request.recordsReceivedSummary
            default: current = ""
            }
            guard current != value else { return (.alreadyInPlace, "\(field.rawValue) already set") }
            switch field {
            case .confirmationNumber: request.confirmationNumber = value
            case .recordsReceivedSummary: request.recordsReceivedSummary = value
            default: break
            }
            request.updatedAt = now
            let shown = current.isEmpty ? "(empty)" : "“\(current.prefix(60))”"
            return (.applied, "\(field.rawValue) \(shown) → “\(value.prefix(80))”")
        }
    }
}
