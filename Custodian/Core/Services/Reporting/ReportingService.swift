//
//  ReportingService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns requests into report facts, using the services that own each
//  figure: the deadline agenda decides overdue and due this week, the
//  deadline engine counts business days and follow-ups, the status
//  catalog names and colors statuses, and the fee settlement rule adds up
//  money. Also keeps the user's saved reports (JSON in the settings, so
//  backups carry them and no schema change is needed). Built once in
//  AppEnvironment.
//

import Foundation

@MainActor
final class ReportingService {
    private let agenda: DeadlineAgendaService
    private let deadlineEngine: DeadlineEngine
    private let statusCatalog: StatusCatalog
    private let lawRegistry: LawRegistry
    private let settings: AppSettings

    init(agenda: DeadlineAgendaService, deadlineEngine: DeadlineEngine, statusCatalog: StatusCatalog, lawRegistry: LawRegistry, settings: AppSettings) {
        self.agenda = agenda
        self.deadlineEngine = deadlineEngine
        self.statusCatalog = statusCatalog
        self.lawRegistry = lawRegistry
        self.settings = settings
    }

    /// The calendar every report counts days in: the deadline engine's,
    /// so "today" moves with the user's time zone.
    var calendar: Calendar { deadlineEngine.calendar }

    // MARK: Running

    func run(_ definition: ReportDefinition, requests: [RecordsRequest], asOf now: Date = .now) -> ReportResult {
        ReportEngine.run(definition, facts: facts(for: requests, asOf: now), asOf: now, calendar: calendar)
    }

    func statistics(for requests: [RecordsRequest], filter: ReportFilter, asOf now: Date = .now) -> ReportStatistics {
        let facts = ReportEngine.filter(facts(for: requests, asOf: now), with: filter, asOf: now, calendar: calendar)
        return ReportStatistics(facts: facts, asOf: now, calendar: calendar)
    }

    // MARK: Facts

    /// Words for laws Custodian doesn't know, so such requests still
    /// group together.
    private static let unknownLawName = "Other or No Statute"

    func facts(for requests: [RecordsRequest], asOf now: Date = .now) -> [ReportFact] {
        var facts = requests.map { fact(for: $0, asOf: now) }

        // Agencies that share a name say where they differ (two "Police
        // Department" rows become "Police Department (Newark)" and
        // "… (Trenton)"), as By Agency always has.
        var namesByKey: [String: String] = [:]
        for fact in facts { namesByKey[fact.agencyKey] = fact.agencyName }
        let keyCounts = Dictionary(namesByKey.map { ($0.value, 1) }, uniquingKeysWith: +)
        var locations: [String: String] = [:]
        for request in requests {
            if let agency = request.agency { locations[agency.assistantID] = agency.locationSummary }
        }
        for index in facts.indices where (keyCounts[facts[index].agencyName] ?? 0) > 1 {
            let key = facts[index].agencyKey
            if key.hasPrefix(Self.municipalityPrefix) {
                facts[index].agencyName += " (no agency on file)"
            } else if let location = locations[key], !location.isEmpty,
                      location.caseInsensitiveCompare(facts[index].agencyName) != .orderedSame {
                facts[index].agencyName += " (\(location))"
            }
        }
        return facts
    }

    private static let municipalityPrefix = "municipality:"
    private static let responseKinds: Set<TimelineEventKind> = [.responseReceived, .partialResponse, .completed, .noResponsiveRecords, .denied]
    /// Bookkeeping entries a chronology leaves out: the thing itself (the
    /// email, the fee) is listed instead.
    static let bookkeepingKinds: Set<TimelineEventKind> = [.noteAdded, .attachmentAdded, .emailLinked, .feeRecorded, .releaseRecorded, .created]

    func fact(for request: RecordsRequest, asOf now: Date = .now) -> ReportFact {
        let calendar = calendar
        let law = lawRegistry.law(id: request.lawID)
        let isOpen = statusCatalog.isOpen(request.statusKey)
        let outcome = ReportOutcome.outcome(forStatusKey: request.statusKey, isOpen: isOpen)

        // The Dashboard's rule: only a closed status with a completion
        // date not in the future counts as resolved.
        let resolvedAt: Date? = {
            guard let completedAt = request.completedAt, !isOpen, completedAt <= now else { return nil }
            return completedAt
        }()

        let events = request.eventsByDate
        var responseDates = events.filter { Self.responseKinds.contains($0.kind) }.map(\.occurredAt)
        if let resolvedAt, [.released, .noRecords, .denied, .partial].contains(outcome) {
            responseDates.append(resolvedAt)
        }
        if let submitted = request.submittedAt {
            let filedDay = calendar.startOfDay(for: submitted)
            responseDates = responseDates.filter { calendar.startOfDay(for: $0) >= filedDay }
        }
        let firstResponse = request.submittedAt == nil ? nil : responseDates.min()

        func calendarDays(_ start: Date?, _ end: Date?) -> Int? {
            guard let start, let end else { return nil }
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day
            return days.map { max($0, 0) }
        }

        // Overdue and due this week come from the agenda, the one source
        // the Dashboard, Up Next and the request list share. Archived
        // requests have no running deadline.
        let assessment = request.isArchived ? DeadlineAssessment.inactive : agenda.assessment(for: request, asOf: now)
        var overdueDays: Int?
        if case .overdue(let days) = assessment.phase { overdueDays = days }

        let compliance: ReportCompliance
        if request.submittedAt == nil || request.effectiveDueDate == nil || assessment.hasNoLegalDeadline {
            // No statute gives the agency a deadline: a date it gave is an estimate, never a missed deadline.
            compliance = .notMeasured
        } else if let firstResponse, let due = request.effectiveDueDate {
            if calendar.startOfDay(for: firstResponse) <= calendar.startOfDay(for: due) {
                compliance = .onTime
            } else {
                compliance = .late(businessDays: deadlineEngine.businessDaysPaused(from: due, to: firstResponse, lawID: request.lawID))
            }
        } else if let overdueDays {
            compliance = .overdue(businessDays: overdueDays)
        } else if assessment.phase != .inactive {
            compliance = .notYetDue
        } else {
            compliance = .notMeasured
        }

        let workspace = request.workspace
        let agencyKey: String
        let agencyName: String
        if let agency = request.agency {
            agencyKey = agency.assistantID
            agencyName = agency.displayName
        } else if !request.municipality.isEmpty {
            agencyKey = Self.municipalityPrefix + request.municipality.lowercased()
            agencyName = request.municipality
        } else {
            agencyKey = "unassigned"
            agencyName = "Unassigned"
        }

        let appeals = request.appealList
        let decided = appeals.filter { $0.status == .decided }
        let winning: Set<AppealOutcome> = [.accessGranted, .partialAccess, .settled]
        let emails = request.emailList
        let attachments = request.attachmentList

        var lastActivity = ([request.lastReplyAt, events.last?.occurredAt] + emails.map { $0.sentAt ?? $0.addedAt }).compactMap { $0 }.max()
        if let resolvedAt, lastActivity.map({ resolvedAt > $0 }) ?? true { lastActivity = resolvedAt }

        return ReportFact(
            id: request.uid,
            title: request.displayTitle,
            referenceNumber: request.registerID,
            confirmationNumber: request.confirmationNumber,
            workspaceID: workspace?.assistantID,
            workspaceName: workspace?.displayName ?? "No Workspace",
            agencyKey: agencyKey,
            agencyName: agencyName,
            lawID: request.lawID,
            lawName: law.map(Self.lawName) ?? Self.unknownLawName,
            jurisdictionName: law?.jurisdiction.name ?? Self.unknownLawName,
            statusKey: request.statusKey,
            statusName: statusCatalog.name(for: request.statusKey),
            statusColorHex: statusCatalog.colorHex(for: request.statusKey),
            isOpen: isOpen,
            outcome: outcome,
            submissionMethod: request.submissionMethod.displayName,
            municipality: request.municipality,
            county: request.county,
            tags: request.tagList.map(\.name).sorted { $0.localizedStandardCompare($1) == .orderedAscending },
            createdAt: request.createdAt,
            submittedAt: request.submittedAt,
            acknowledgedAt: request.acknowledgedAt,
            firstResponseAt: firstResponse,
            completedAt: resolvedAt,
            dueDate: assessment.hasNoLegalDeadline ? nil : request.effectiveDueDate,
            lastActivityAt: lastActivity,
            daysToAcknowledge: calendarDays(request.submittedAt, request.acknowledgedAt),
            daysToFirstResponse: calendarDays(request.submittedAt, firstResponse),
            businessDaysToFirstResponse: request.submittedAt.flatMap { submitted in
                firstResponse.map { deadlineEngine.businessDaysPaused(from: submitted, to: $0, lawID: request.lawID) }
            },
            daysToComplete: resolvedAt == nil ? nil : request.responseDurationDays,
            daysOpen: calendarDays(request.submittedAt, resolvedAt ?? (isOpen ? now : nil)),
            compliance: compliance,
            overdueBusinessDays: overdueDays,
            isDueThisWeek: agenda.isDueThisWeek(request, asOf: now),
            isFollowUpDue: agenda.isFollowUpDue(request, asOf: now),
            standing: Self.standingText(assessment),
            wasExtended: request.extendedDueAt != nil || !request.extensionTierID.isEmpty,
            fees: request.feeSettlement,
            feesEstimated: request.feeTotal(.estimated),
            documentCount: attachments.count,
            documentBytes: attachments.reduce(0) { $0 + $1.byteCount },
            recordsReleasedDocuments: attachments.count(where: { $0.documentKind == .recordsReleased }),
            emailsSent: emails.count(where: { $0.direction == .outgoing }),
            emailsReceived: emails.count(where: { $0.direction == .incoming }),
            appealCount: appeals.count,
            appealVenues: Array(Set(appeals.map(\.displayVenueName))).sorted(),
            appealsDecided: decided.count,
            latestAppealOutcome: request.currentAppeal?.outcome,
            appealWon: decided.contains { $0.outcome.map(winning.contains) ?? false },
            exemptions: request.exemptionList.map { ReportExemption(code: $0.code, name: $0.displayName, outcome: $0.outcome) },
            events: reportEvents(for: request),
            isArchived: request.isArchived
        )
    }

    /// "New Jersey OPRA", "Federal FOIA".
    static func lawName(_ law: any PublicRecordsLaw) -> String {
        let short = law.terminology.statuteShortName
        return law.jurisdiction.level == .federal ? "Federal \(short)" : "\(law.jurisdiction.name) \(short)"
    }

    private func reportEvents(for request: RecordsRequest) -> [ReportEvent] {
        var events: [ReportEvent] = []
        for event in request.eventList where !Self.bookkeepingKinds.contains(event.kind) {
            // The appeal steps the workflow logs ("Appeal Started", "Appeal
            // Decided", "Exemption Claimed") are custom entries by title.
            let isAppeal = event.kind == .appealed || event.kind == .litigation
                || (event.kind == .custom && (event.title.hasPrefix("Appeal") || event.title == "Exemption Claimed"))
            events.append(ReportEvent(
                id: event.assistantID, date: event.occurredAt, recordedAt: event.createdAt,
                category: isAppeal ? .appeal : .milestone,
                kindName: event.title.isEmpty ? event.kind.displayName : event.title,
                detail: event.detail
            ))
        }
        for email in request.emailList {
            let incoming = email.direction == .incoming
            let party = incoming ? email.sender : email.recipients
            events.append(ReportEvent(
                id: email.assistantID, date: email.sentAt ?? email.addedAt, recordedAt: email.addedAt,
                category: .correspondence,
                kindName: incoming ? "Email Received" : "Email Sent",
                detail: party.isEmpty ? email.displaySubject : "\(email.displaySubject) (\(incoming ? "from" : "to") \(party))"
            ))
        }
        for fee in request.feeList {
            events.append(ReportEvent(
                id: fee.assistantID, date: fee.incurredAt, recordedAt: fee.createdAt,
                category: .fee,
                kindName: fee.kind.displayName,
                detail: fee.note,
                amount: fee.kind == .refunded ? -fee.amount : fee.amount,
                countsTowardTotals: fee.kind != .estimated,
                feeKind: fee.kind
            ))
        }
        return events
    }

    // MARK: Saved reports

    /// The user's own reports, in the order they were saved.
    var savedReports: [ReportDefinition] {
        Self.decodeSaved(settings.savedReportsJSON)
    }

    /// A library or saved report by id.
    func definition(id: String) -> ReportDefinition? {
        ReportLibrary.report(id: id) ?? savedReports.first { $0.id == id }
    }

    /// Saves a report as the user's own, replacing the saved report with
    /// the same id. Library reports are never overwritten: saving one
    /// stores a copy under a new id. Returns what was saved.
    @discardableResult
    func save(_ definition: ReportDefinition) -> ReportDefinition {
        var saved = definition
        if saved.isBuiltIn {
            saved = saved.savedCopy(named: saved.name)
        }
        saved.category = .custom
        saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled Report" : saved.name
        var reports = savedReports
        if let index = reports.firstIndex(where: { $0.id == saved.id }) {
            reports[index] = saved
        } else {
            reports.append(saved)
        }
        settings.savedReportsJSON = Self.encodeSaved(reports)
        return saved
    }

    /// Removes a saved report; returns whether one was removed.
    @discardableResult
    func deleteSavedReport(id: String) -> Bool {
        var reports = savedReports
        guard let index = reports.firstIndex(where: { $0.id == id }) else { return false }
        reports.remove(at: index)
        settings.savedReportsJSON = Self.encodeSaved(reports)
        return true
    }

    nonisolated static func decodeSaved(_ json: String) -> [ReportDefinition] {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([ReportDefinition].self, from: data)) ?? []
    }

    nonisolated static func encodeSaved(_ reports: [ReportDefinition]) -> String {
        guard !reports.isEmpty else { return "" }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(reports) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension ReportingService {
    /// The agenda's standing for a request, in the words the badges use. An
    /// overdue request nobody has chased says it is the user's move.
    nonisolated static func standingText(_ assessment: DeadlineAssessment) -> String {
        switch assessment.standing {
        case .chased, .noLegalDeadline:
            return assessment.countdownText ?? ""
        case .none:
            return assessment.isOverdue ? "Overdue, your move" : ""
        }
    }
}
