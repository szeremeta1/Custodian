//
//  RegisterSyncService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Brings the library in line with the Hub's records register. Idempotent,
//  keyed on the register's R-number: the first sync creates one request
//  per row (with a backdated timeline) or adopts a request that was
//  entered by hand before the register existed; every later sync updates
//  the register-owned fields in place and logs new replies once.
//
//  Ownership rules — what a sync may write:
//  - Always: the register fields (R-number, channel, recipient, type,
//    kind, topic, identifiers, register status, files, related rows,
//    last reply, agency-stated due date).
//  - On create only: title, request text, law, agency, workspace,
//    method, filing date, statutory due date, status.
//  - Later: the status only while it still equals what the last sync
//    wrote (an edit made in Custodian wins); a receipt number only into
//    an empty field; a filing date only into an empty field.
//

import Foundation
import SwiftData

nonisolated struct RegisterAdoption: Sendable, Equatable {
    var registerID: String
    var requestTitle: String
}

nonisolated struct RegisterSyncReport: Sendable, Equatable {
    var created: [String] = []
    var updated: [String] = []
    var unchanged: [String] = []
    var adoptions: [RegisterAdoption] = []
    /// Requests in the library that no register row describes.
    var unregisteredTitles: [String] = []

    var summary: String {
        var parts = ["\(created.count) added", "\(updated.count) updated", "\(unchanged.count) unchanged"]
        if !adoptions.isEmpty { parts.append("\(adoptions.count) matched to existing requests") }
        return parts.joined(separator: ", ")
    }
}

@MainActor
struct RegisterSyncService {
    let deadlineEngine: DeadlineEngine
    let statusCatalog: StatusCatalog
    var calendar: Calendar = .current

    /// Workspace for rows whose topic is "Other" (or blank).
    static let generalWorkspaceNames = ["Personal Requests", "Municipal Requests"]
    static let fallbackWorkspaceName = "Other Requests"

    func sync(_ entries: [RegisterEntry], context: ModelContext, now: Date = .now) -> RegisterSyncReport {
        var report = RegisterSyncReport()
        let existing = (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []

        var byKey: [String: RecordsRequest] = [:]
        for request in existing where !request.registerID.isEmpty && byKey[request.registerID] == nil {
            byKey[request.registerID] = request
        }

        let adopted = adoptions(
            for: entries.filter { byKey[$0.id] == nil },
            among: existing.filter { $0.registerID.isEmpty }
        )

        var agencies = Dictionary(
            ((try? context.fetch(FetchDescriptor<Agency>())) ?? []).map { ($0.name.lowercased(), $0) }
        ) { first, _ in first }
        var workspaces = Dictionary(
            ((try? context.fetch(FetchDescriptor<Workspace>())) ?? []).map { ($0.name.lowercased(), $0) }
        ) { first, _ in first }

        for entry in entries {
            if let request = byKey[entry.id] {
                if update(request, from: entry, context: context, now: now) {
                    report.updated.append(entry.id)
                } else {
                    report.unchanged.append(entry.id)
                }
            } else if let request = adopted[entry.id] {
                adopt(request, from: entry, context: context, now: now)
                byKey[entry.id] = request
                report.adoptions.append(RegisterAdoption(registerID: entry.id, requestTitle: request.title))
            } else {
                let request = create(from: entry, agencies: &agencies, workspaces: &workspaces, context: context, now: now)
                byKey[entry.id] = request
                report.created.append(entry.id)
            }
        }

        report.unregisteredTitles = existing
            .filter { $0.registerID.isEmpty }
            .map(\.displayTitle)
            .sorted()
        try? context.save()
        // A bulk change isn't one undoable step: the undo history ends here.
        context.clearUndoHistory()
        return report
    }

    // MARK: Create

    private func create(
        from entry: RegisterEntry,
        agencies: inout [String: Agency],
        workspaces: inout [String: Workspace],
        context: ModelContext,
        now: Date
    ) -> RecordsRequest {
        let lawID = RecordsRegister.lawID(for: entry)
        let method = RecordsRegister.submissionMethod(forChannel: entry.channel)
        let agency = findOrCreateAgency(for: entry, lawID: lawID, method: method, in: &agencies, context: context)
        let workspace = findOrCreateWorkspace(for: entry, lawID: lawID, in: &workspaces, context: context)

        let request = RecordsRequest(title: RecordsRegister.cleanTitle(entry.subject), workspace: workspace, agency: agency)
        request.registerID = entry.id
        request.lawID = lawID
        request.requestText = entry.recordsSought
        request.submissionMethod = method
        request.submittedAt = entry.filedOn
        request.statutoryDueAt = entry.filedOn.flatMap {
            deadlineEngine.statutoryDueDate(forSubmissionOn: $0, lawID: lawID)
        }
        request.confirmationNumber = RecordsRegister.normalizedReceipt(entry.receiptNumber)
        request.createdAt = entry.filedOn ?? now
        request.updatedAt = now
        context.insert(request)
        _ = writeRegisterFields(entry, to: request)

        let status = RecordsRegister.status(forStatusText: entry.statusText)
        request.statusKey = status.rawValue
        request.registerSyncedStatusKey = status.rawValue
        stampMilestones(for: status, on: request, at: entry.replyDate)
        request.registerSyncedAt = now

        // Backdated history: Created → Submitted → reply → outcome.
        let anchor = entry.filedOn ?? entry.replyDate ?? now
        addEvent(.created, detail: "Imported from the records register (\(entry.id)).", at: anchor.addingTimeInterval(-60), to: request, context: context)
        if let filed = entry.filedOn {
            var detail = "Submitted via \(method.displayName)."
            if let due = request.statutoryDueAt {
                detail += " Response due \(due.formatted(date: .abbreviated, time: .omitted))."
            }
            addEvent(.submitted, detail: detail, at: filed, to: request, context: context)
        }
        if let reply = entry.replyDate {
            addEvent(.responseReceived, detail: entry.statusText, at: reply, to: request, context: context)
        }
        if let kind = status.timelineEventKind, status != .submitted {
            addEvent(kind, detail: "Register: \(entry.statusText)", at: entry.replyDate ?? anchor, to: request, context: context)
        }
        return request
    }

    // MARK: Adopt

    /// A hand-entered request gets its register fields; what was entered
    /// by hand (title, agency, workspace, a recorded outcome) stays. An
    /// open hand-entered status takes the register's newer news, since the
    /// register is the authoritative log of what happened since.
    private func adopt(_ request: RecordsRequest, from entry: RegisterEntry, context: ModelContext, now: Date) {
        request.registerID = entry.id
        let previousReply = request.lastReplyAt
        _ = writeRegisterFields(entry, to: request)
        if let reply = entry.replyDate, previousReply.map({ reply > $0 }) ?? true {
            addEvent(.responseReceived, detail: entry.statusText, at: reply, to: request, context: context)
        }
        let registerStatus = RecordsRegister.status(forStatusText: entry.statusText)
        if statusCatalog.isOpen(request.statusKey), registerStatus != .submitted,
           request.statusKey != registerStatus.rawValue {
            request.statusKey = registerStatus.rawValue
            stampMilestones(for: registerStatus, on: request, at: entry.replyDate)
            let kind = registerStatus.timelineEventKind ?? .statusChanged
            addEvent(kind, detail: "Register: \(entry.statusText)", at: entry.replyDate ?? now, to: request, context: context)
        }
        if request.confirmationNumber.isEmpty {
            request.confirmationNumber = RecordsRegister.normalizedReceipt(entry.receiptNumber)
        }
        if request.submittedAt == nil, let filed = entry.filedOn {
            request.submittedAt = filed
            request.statutoryDueAt = deadlineEngine.statutoryDueDate(forSubmissionOn: filed, lawID: request.lawID)
        }
        // The register's reading of the status is recorded, so a later
        // sync never mistakes a kept hand-entered status for its own.
        request.registerSyncedStatusKey = registerStatus.rawValue
        request.registerSyncedAt = now
        request.updatedAt = now
        addEvent(.custom, title: "Linked to Records Register", detail: "Matched to register row \(entry.id).", at: now, to: request, context: context)
    }

    // MARK: Update

    private func update(_ request: RecordsRequest, from entry: RegisterEntry, context: ModelContext, now: Date) -> Bool {
        let previousReply = request.lastReplyAt
        var changed = writeRegisterFields(entry, to: request)

        if let reply = entry.replyDate, previousReply.map({ reply > $0 }) ?? true {
            addEvent(.responseReceived, detail: entry.statusText, at: reply, to: request, context: context)
        }

        let registerStatus = RecordsRegister.status(forStatusText: entry.statusText)
        if request.statusKey == request.registerSyncedStatusKey, request.statusKey != registerStatus.rawValue {
            request.statusKey = registerStatus.rawValue
            stampMilestones(for: registerStatus, on: request, at: entry.replyDate)
            let kind = registerStatus.timelineEventKind ?? .statusChanged
            addEvent(kind, detail: "Register: \(entry.statusText)", at: entry.replyDate ?? now, to: request, context: context)
            changed = true
        }
        if request.registerSyncedStatusKey != registerStatus.rawValue, request.statusKey == registerStatus.rawValue {
            changed = true
        }
        if request.statusKey == registerStatus.rawValue {
            request.registerSyncedStatusKey = registerStatus.rawValue
        }

        let receipt = RecordsRegister.normalizedReceipt(entry.receiptNumber)
        if request.confirmationNumber.isEmpty, !receipt.isEmpty {
            request.confirmationNumber = receipt
            changed = true
        }
        if request.submittedAt == nil, let filed = entry.filedOn {
            request.submittedAt = filed
            request.statutoryDueAt = deadlineEngine.statutoryDueDate(forSubmissionOn: filed, lawID: request.lawID)
            changed = true
        }

        request.registerSyncedAt = now
        if changed { request.updatedAt = now }
        return changed
    }

    // MARK: Register-owned fields

    /// Writes every register-owned field; returns whether anything changed.
    private func writeRegisterFields(_ entry: RegisterEntry, to request: RecordsRequest) -> Bool {
        var changed = false
        func set<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<RecordsRequest, Value>, _ value: Value) {
            if request[keyPath: keyPath] != value {
                request[keyPath: keyPath] = value
                changed = true
            }
        }
        let references = entry.fileReferences
            .split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        set(\.channelDetail, entry.channel)
        set(\.recipient, entry.recipient)
        set(\.requestTypeRaw, entry.type)
        set(\.requestKindRaw, entry.kind)
        set(\.topic, entry.topic)
        set(\.identifiers, entry.identifiers)
        set(\.registerStatusNote, entry.statusText)
        set(\.fileReferences, references)
        set(\.relatedRegisterIDs, RecordsRegister.relatedIDs(in: entry, excluding: entry.id).joined(separator: "\n"))
        set(\.lastReplyAt, entry.replyDate)
        set(\.agencyStatedDueAt, RecordsRegister.statedDueDate(in: entry.statusText, filedOn: entry.filedOn, calendar: calendar))
        return changed
    }

    private func stampMilestones(for status: BuiltInStatus, on request: RecordsRequest, at date: Date?) {
        if status == .acknowledged, request.acknowledgedAt == nil {
            request.acknowledgedAt = date ?? request.submittedAt
        }
        if status.isResolution {
            request.completedAt = date ?? request.completedAt
        } else {
            request.completedAt = nil
        }
    }

    private func addEvent(
        _ kind: TimelineEventKind,
        title: String = "",
        detail: String,
        at date: Date,
        to request: RecordsRequest,
        context: ModelContext
    ) {
        let event = TimelineEvent(kind: kind, title: title, detail: detail, occurredAt: date)
        event.request = request
        context.insert(event)
    }

    // MARK: Agencies & workspaces

    private func findOrCreateAgency(
        for entry: RegisterEntry,
        lawID: String,
        method: SubmissionMethod,
        in cache: inout [String: Agency],
        context: ModelContext
    ) -> Agency? {
        let name = entry.agency.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        if let agency = cache[name.lowercased()] { return agency }

        let agency = Agency(name: name)
        let recipient = entry.recipient.trimmingCharacters(in: .whitespaces)
        if recipient.range(of: #"^[^\s@;,]+@[^\s@;,]+\.[a-z]{2,}$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            agency.email = recipient
        } else if !recipient.contains(" "), !recipient.contains("@"), recipient.contains(".") {
            agency.portalURL = recipient.hasPrefix("http") ? recipient : "https://\(recipient)"
        }
        agency.preferredSubmissionMethodRaw = method.rawValue
        if lawID == FederalFOIA.lawID { agency.defaultLawID = lawID }
        context.insert(agency)
        cache[name.lowercased()] = agency
        return agency
    }

    private func findOrCreateWorkspace(
        for entry: RegisterEntry,
        lawID: String,
        in cache: inout [String: Workspace],
        context: ModelContext
    ) -> Workspace? {
        // "KXYZ/Sample Story" files under KXYZ; the full topic stays on the request.
        let topic = entry.topic.split(separator: "/").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        let isGeneral = topic.isEmpty || topic.caseInsensitiveCompare("Other") == .orderedSame
        if isGeneral {
            for name in Self.generalWorkspaceNames {
                if let workspace = cache[name.lowercased()] { return workspace }
            }
        }
        let name = isGeneral ? Self.fallbackWorkspaceName : topic
        if let workspace = cache[name.lowercased()] { return workspace }

        let palette = CustodianPalette.hexValues
        let seed = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        let workspace = Workspace(
            name: name,
            summary: "Requests from the records register (topic: \(name)).",
            iconSystemName: "tray.full",
            colorHex: palette[seed % palette.count],
            sortOrder: cache.count
        )
        workspace.defaultLawID = lawID == RecordsRegister.otherLawID ? NewJerseyOPRA.lawID : lawID
        context.insert(workspace)
        cache[name.lowercased()] = workspace
        return workspace
    }

    // MARK: Adoption

    private func adoptions(for entries: [RegisterEntry], among candidates: [RecordsRequest]) -> [String: RecordsRequest] {
        guard !entries.isEmpty, !candidates.isEmpty else { return [:] }
        var pairs: [(score: Int, entry: Int, candidate: Int)] = []
        for (e, entry) in entries.enumerated() {
            for (c, request) in candidates.enumerated() {
                if let score = RegisterMatcher.score(RegisterMatcher.Candidate(request), entry, calendar: calendar) {
                    pairs.append((score, e, c))
                }
            }
        }
        // Best match first, one-to-one; ties break on register order.
        pairs.sort { ($0.score, -$0.entry, -$0.candidate) > ($1.score, -$1.entry, -$1.candidate) }
        var usedEntries = Set<Int>()
        var usedCandidates = Set<Int>()
        var result: [String: RecordsRequest] = [:]
        for pair in pairs where !usedEntries.contains(pair.entry) && !usedCandidates.contains(pair.candidate) {
            usedEntries.insert(pair.entry)
            usedCandidates.insert(pair.candidate)
            result[entries[pair.entry].id] = candidates[pair.candidate]
        }
        return result
    }
}

/// Decides whether a hand-entered request is the same request a register
/// row describes. A shared receipt number is decisive; otherwise the
/// filing dates must be within three days, the venue must agree, and the
/// title must share at least two significant words with the subject.
nonisolated enum RegisterMatcher {
    nonisolated struct Candidate: Sendable {
        var title: String
        var venue: String
        var confirmationNumber: String
        var submittedAt: Date?
        var method: SubmissionMethod

        @MainActor
        init(_ request: RecordsRequest) {
            title = request.title
            venue = [request.agency?.name ?? "", request.municipality].joined(separator: " ")
            confirmationNumber = request.confirmationNumber
            submittedAt = request.submittedAt
            method = request.submissionMethod
        }

        init(title: String, venue: String, confirmationNumber: String = "", submittedAt: Date?, method: SubmissionMethod = .email) {
            self.title = title
            self.venue = venue
            self.confirmationNumber = confirmationNumber
            self.submittedAt = submittedAt
            self.method = method
        }
    }

    static let maximumDayGap = 3

    private static let stopwords: Set<String> = [
        "opra", "foia", "foi", "request", "requests", "records", "record", "public", "police",
        "department", "dept", "township", "borough", "county", "city", "office", "clerk", "the",
        "and", "for", "via", "from", "with", "all", "any", "gov", "com", "org", "net", "www",
        "http", "https", "new", "jersey", "state", "copies", "copy", "re",
    ]

    static func significantWords(_ text: String) -> Set<String> {
        Set(RecordsRegister.tokens(text).filter { word in
            guard !stopwords.contains(word) else { return false }
            if word.range(of: #"^(19|20)\d{2}$"#, options: .regularExpression) != nil { return false }
            let hasDigit = word.contains { $0.isNumber }
            let hasLetter = word.contains { $0.isLetter }
            return word.count >= 3 || (hasDigit && hasLetter)
        })
    }

    private static func squash(_ text: String) -> String {
        String(text.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    static func score(_ candidate: Candidate, _ entry: RegisterEntry, calendar: Calendar) -> Int? {
        var dayGap: Int?
        if let submitted = candidate.submittedAt, let filed = entry.filedOn {
            let days = calendar.dateComponents(
                [.day], from: calendar.startOfDay(for: submitted), to: calendar.startOfDay(for: filed)
            ).day ?? 0
            dayGap = abs(days)
        }

        let receipt = squash(RecordsRegister.normalizedReceipt(entry.receiptNumber))
        let confirmation = squash(candidate.confirmationNumber)
        if !receipt.isEmpty, !confirmation.isEmpty,
           receipt == confirmation
            || (confirmation.count >= 5 && receipt.contains(confirmation))
            || (receipt.count >= 5 && confirmation.contains(receipt)) {
            return 1000 - min(dayGap ?? 0, 500)
        }

        guard let gap = dayGap, gap <= maximumDayGap else { return nil }

        let venue = significantWords(candidate.venue)
        let entryVenue = significantWords(entry.agency + " " + entry.recipient)
        if !venue.isEmpty, venue.isDisjoint(with: entryVenue) { return nil }

        let titleWords = significantWords(candidate.title)
        let titleOverlap = titleWords.intersection(significantWords(entry.subject)).count
        guard titleOverlap >= 2 else { return nil }

        let everything = significantWords([entry.subject, entry.recordsSought, entry.identifiers, entry.agency].joined(separator: " "))
        let overallOverlap = titleWords.union(venue).intersection(everything).count

        var score = titleOverlap * 20 + overallOverlap * 5 + (maximumDayGap - gap) * 2
        if RecordsRegister.submissionMethod(forChannel: entry.channel) == candidate.method { score += 15 }
        return score
    }
}
