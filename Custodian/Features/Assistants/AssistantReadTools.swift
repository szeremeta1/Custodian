//
//  AssistantReadTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The tools that only read: lists, searches, one request in full, the
//  Dashboard's figures, deadlines, agencies, contacts, a document's text,
//  and the duplicate check.
//

import Foundation
import SwiftData

extension CustodianAssistantToolbox {
    // MARK: Workspaces

    func listWorkspaces(_ scope: AssistantScope) -> AssistantReadOutcome {
        let requests = allRequests()
        let visible = workspaces().filter { scope.allows($0) }
        var rows: [JSONValue] = visible.map { workspace in
            let mine = workspace.requestList.unarchived
            return [
                "id": .string(workspace.assistantID),
                "name": .string(workspace.displayName),
                "summary": .string(workspace.summary),
                "default_law": .string(workspace.defaultLawID),
                "archived": .bool(workspace.isArchived),
                "request_count": .int(mine.count),
                "open_count": .int(mine.count(where: { statusCatalog.isOpen($0.statusKey) })),
            ]
        }
        if scope.allowsNoWorkspace {
            let loose = requests.unarchived.filter { $0.workspace == nil }
            rows.append([
                "id": .null,
                "name": "No Workspace",
                "request_count": .int(loose.count),
                "open_count": .int(loose.count(where: { statusCatalog.isOpen($0.statusKey) })),
            ])
        }
        return AssistantReadOutcome(result: ["workspaces": .array(rows)], summary: "Listed \(visible.count) workspaces")
    }

    // MARK: Searching

    func searchRequests(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let limit = try arguments.int("limit", in: 1...100) ?? 25
        let text = try arguments.string("text")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let workspace = try arguments.string("workspace").map { try resolveWorkspace($0, scope) }
        let agency = try arguments.string("agency").map(resolveAgency)
        let statuses = try arguments.stringArray("status").map { try Set($0.map(statusKey(for:))) }
        let overdueOnly = try arguments.bool("overdue")
        let openOnly = try arguments.bool("open")
        let includeArchived = try arguments.bool("include_archived") ?? false
        let dueAfter = try arguments.date("due_after")
        let dueBefore = try arguments.date("due_before")
        let filedAfter = try arguments.date("filed_after")
        let filedBefore = try arguments.date("filed_before")
        let tag = try arguments.string("tag")
        let calendar = deadlineEngine.calendar
        func dayOf(_ date: Date) -> Date { calendar.startOfDay(for: date) }

        var requests = scope.requests(allRequests())
        if !includeArchived { requests = requests.unarchived }
        let agenda = agendaService.agenda(for: requests, asOf: now())
        let overdueIDs = Set(agenda.overdueRequests.map(\.uid))

        let matches = requests.filter { request in
            if let workspace, request.workspace?.persistentModelID != workspace.persistentModelID { return false }
            if let agency, request.agency?.persistentModelID != agency.persistentModelID { return false }
            if let statuses, !statuses.contains(request.statusKey) { return false }
            if let overdueOnly, overdueIDs.contains(request.uid) != overdueOnly { return false }
            if let openOnly, statusCatalog.isOpen(request.statusKey) != openOnly { return false }
            if let tag, !request.tagList.contains(where: { $0.name.caseInsensitiveCompare(tag) == .orderedSame }) { return false }
            if dueAfter != nil || dueBefore != nil {
                guard let due = request.effectiveDueDate else { return false }
                if let dueAfter, dayOf(due) < dayOf(dueAfter) { return false }
                if let dueBefore, dayOf(due) > dayOf(dueBefore) { return false }
            }
            if filedAfter != nil || filedBefore != nil {
                guard let filed = request.submittedAt else { return false }
                if let filedAfter, dayOf(filed) < dayOf(filedAfter) { return false }
                if let filedBefore, dayOf(filed) > dayOf(filedBefore) { return false }
            }
            if !text.isEmpty, !fullText(of: request).localizedCaseInsensitiveContains(text) { return false }
            return true
        }
        .sorted { ($0.submittedAt ?? $0.createdAt) > ($1.submittedAt ?? $1.createdAt) }

        let page = try page(matches, cursor: try arguments.string("cursor"), limit: limit)
        return AssistantReadOutcome(
            result: [
                "total": .int(matches.count),
                "requests": .array(page.items.map(requestSummary)),
                "next_cursor": page.next,
            ],
            summary: text.isEmpty ? "Searched requests (\(matches.count) found)" : "Searched requests for “\(text)” (\(matches.count) found)"
        )
    }

    /// Everything about a request a search looks through, as the Search
    /// screen does: its fields, its documents' text, emails and notes.
    private func fullText(of request: RecordsRequest) -> String {
        var parts = [request.searchableText]
        parts += request.attachmentList.map(\.searchableText)
        parts += request.emailList.map(\.searchableText)
        parts += request.noteList.map(\.text)
        parts += request.tagList.map(\.name)
        return parts.joined(separator: " ")
    }

    func getRequest(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let request = try requiredRequest(arguments, scope)
        return AssistantReadOutcome(result: requestDetail(request), summary: "Read “\(request.displayTitle)”", request: request)
    }

    // MARK: Dashboard and deadlines

    func getDashboard(_ arguments: AssistantArguments, _ scope: AssistantScope) -> AssistantReadOutcome {
        var requests = scope.requests(allRequests())
        var scopeName = "all workspaces"
        if let reference = try? arguments.string("workspace"), let workspace = try? resolveWorkspace(reference, scope) {
            requests = requests.filter { $0.workspace?.persistentModelID == workspace.persistentModelID }
            scopeName = workspace.displayName
        }
        let agenda = agendaService.agenda(for: requests, asOf: now())
        let metrics = DashboardMetrics(requests: requests, statusCatalog: statusCatalog, agenda: agenda, now: now())
        let result: JSONValue = [
            "as_of": .string(AssistantDates.dayString(now())),
            "scope": .string(scopeName),
            "total_requests": .int(metrics.totalCount),
            "open_requests": .int(metrics.openCount),
            "overdue_count": .int(agenda.overdue.count),
            "oldest_overdue_business_days": .optional(metrics.oldestOverdueDays),
            "overdue": .array(agenda.overdue.map { requestSummary($0.request) }),
            // Past due but chased after the due date: waiting, not overdue.
            "chased_waiting_count": .int(agenda.chasedWaiting.count),
            "chased_waiting": .array(agenda.chasedWaiting.map { requestSummary($0.request) }),
            "due_this_week_count": .int(agenda.dueThisWeek.count),
            "next_due_date": day(metrics.nextDueDate),
            "due_this_week": .array(agenda.dueThisWeek.map { requestSummary($0.request) }),
            "fees": [
                "paid": money(metrics.feesPaid),
                "outstanding": money(metrics.feesOutstanding),
                "waived": money(metrics.feesWaived),
                "billed": money(metrics.feesBilled),
            ],
            "response_times": [
                "average_days": metrics.averageResponseDays.map(JSONValue.number) ?? .null,
                "median_days": metrics.medianResponseDays.map(JSONValue.number) ?? .null,
                "sample": .int(metrics.responseSampleCount),
            ],
            "denial_rate": metrics.denialRate.map(JSONValue.number) ?? .null,
            "appeal_rate": metrics.appealRate.map(JSONValue.number) ?? .null,
            "status_breakdown": .array(metrics.statusBreakdown.map { ["key": .string($0.key), "name": .string($0.name), "count": .int($0.count)] }),
            "top_agencies": .array(metrics.topAgencies.map { ["name": .string($0.name), "total": .int($0.total), "open": .int($0.open)] }),
            "notes": "Deadlines count business days on the request's own holiday calendar, the same figures the Dashboard and the request badges show. Archived requests are left out.",
        ]
        return AssistantReadOutcome(result: result, summary: "Read the dashboard (\(scopeName))")
    }

    func listDeadlines(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let window = try arguments.int("window_days", in: 1...365) ?? 14
        let includeOverdue = try arguments.bool("include_overdue") ?? true
        let calendar = deadlineEngine.calendar
        let today = calendar.startOfDay(for: now())
        let horizon = calendar.date(byAdding: .day, value: window, to: today) ?? today
        let agenda = agendaService.agenda(for: scope.requests(allRequests()), asOf: now())

        let entries = agenda.upNext.filter { entry in
            let due = calendar.startOfDay(for: entry.dueDate)
            if entry.isPastDue { return includeOverdue }
            return due <= horizon
        }
        let rows: [JSONValue] = entries.map { entry in
            [
                "kind": entry.kind == .response ? "agency_response" : "appeal_filing",
                "due_date": day(entry.dueDate),
                "past_due": .bool(entry.isPastDue),
                "deadline": entry.kind == .response ? deadlineJSON(entry.assessment) : ["state": entry.isAppealWindowClosed ? "missed" : "pending"],
                "appeal_venue": .optional(entry.appeal?.displayVenueName),
                "request": requestSummary(entry.request),
            ]
        }
        return AssistantReadOutcome(
            result: ["as_of": .string(AssistantDates.dayString(now())), "window_days": .int(window), "deadlines": .array(rows)],
            summary: "Listed \(rows.count) deadlines"
        )
    }

    // MARK: Agencies and contacts

    func listAgencies(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let text = try arguments.string("text") ?? ""
        let limit = try arguments.int("limit", in: 1...200) ?? 50
        let matches = agencies().filter {
            text.isEmpty || "\($0.name) \($0.municipality) \($0.county) \($0.parentOrganization)".localizedCaseInsensitiveContains(text)
        }
        let page = try page(matches, cursor: try arguments.string("cursor"), limit: limit)
        return AssistantReadOutcome(
            result: ["total": .int(matches.count), "agencies": .array(page.items.map { agencySummary($0, scope: scope) }), "next_cursor": page.next],
            summary: "Listed agencies (\(matches.count))"
        )
    }

    func getAgency(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let agency = try resolveAgency(try arguments.requiredString("agency"))
        var result = agencySummary(agency, scope: scope).objectValue ?? [:]
        result["custodian_name"] = .string(agency.custodianName)
        result["email"] = .string(agency.email)
        result["phone"] = .string(agency.phone)
        result["fax"] = .string(agency.fax)
        result["website"] = .string(agency.website)
        result["portal_url"] = .string(agency.portalURL)
        result["mailing_address"] = .string(agency.mailingAddress)
        result["appeal_office"] = .string(agency.appealOfficeContact)
        result["parent_organization"] = .string(agency.parentOrganization)
        result["preferred_submission_method"] = .string(agency.preferredSubmissionMethodRaw)
        result["notes"] = untrusted(agency.notes)
        result["closed_days"] = .array(AgencyClosures(text: agency.closedDays).days.map {
            ["date": .string($0.isoDay), "name": .string($0.name)]
        })
        result["contacts"] = .array((agency.contacts ?? []).map(contactJSON))
        let requests = scope.requests(agency.requestList)
        result["scorecard"] = scorecardJSON(reporting.scorecard(for: agency, among: requests, asOf: now()))
        result["requests"] = .array(requests
            .sorted { ($0.submittedAt ?? $0.createdAt) > ($1.submittedAt ?? $1.createdAt) }
            .map(requestSummary))
        result["notice"] = Self.untrustedNotice
        return AssistantReadOutcome(result: .object(result), summary: "Read agency “\(agency.displayName)”")
    }

    /// The agency page's Track Record, figure for figure.
    private func scorecardJSON(_ card: AgencyScorecard) -> JSONValue {
        func rate(_ value: Double?) -> JSONValue { value.map(JSONValue.number) ?? .null }
        return [
            "requests": .int(card.requestCount),
            "filed": .int(card.filedCount),
            "open": .int(card.openCount),
            "overdue": .int(card.overdueCount),
            "answered": .int(card.answeredCount),
            "median_days_to_first_response": rate(card.medianDaysToFirstResponse),
            "deadlines_measured": .int(card.measuredDeadlines),
            "on_time_rate": rate(card.onTimeRate),
            "decided": .int(card.decidedCount),
            "denial_rate": rate(card.denialRate),
            "release_rate": rate(card.releaseRate),
            "requests_charged": .int(card.feeCount),
            "typical_fee": card.typicalFee.map(money) ?? .null,
            "fees_paid": money(card.feesPaid),
            "exemptions": .array(card.exemptions.map {
                ["code": .string($0.id), "name": untrusted($0.name), "claims": .int($0.claims)]
            }),
            "summary": .optional(card.summary),
            "note": "Archived requests aren't counted. Rates are fractions from 0 to 1; null means nothing to measure yet.",
        ]
    }

    func listContacts(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let text = try arguments.string("text") ?? ""
        let limit = try arguments.int("limit", in: 1...200) ?? 50
        let agency = try arguments.string("agency").map(resolveAgency)
        let contacts = ((try? context.fetch(FetchDescriptor<Contact>(sortBy: [SortDescriptor(\.name)]))) ?? []).filter { contact in
            if let agency, contact.agency?.persistentModelID != agency.persistentModelID { return false }
            if let workspace = contact.workspace, !scope.allows(workspace) { return false }
            return text.isEmpty || "\(contact.name) \(contact.role) \(contact.organization)".localizedCaseInsensitiveContains(text)
        }
        let page = try page(contacts, cursor: try arguments.string("cursor"), limit: limit)
        return AssistantReadOutcome(
            result: ["total": .int(contacts.count), "contacts": .array(page.items.map(contactJSON)), "next_cursor": page.next, "notice": Self.untrustedNotice],
            summary: "Listed contacts (\(contacts.count))"
        )
    }

    // MARK: Documents

    func getAttachment(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let id = try arguments.requiredString("attachment")
        let offset = try arguments.int("offset", in: 0...100_000_000) ?? 0
        let length = try arguments.int("length", in: 1...100_000) ?? 20_000
        let requests = scope.requests(allRequests())

        for request in requests {
            if let attachment = request.attachmentList.first(where: { $0.assistantID == id }) {
                let text = attachment.ocrText
                let chunk = slice(text, offset: offset, length: length)
                return AssistantReadOutcome(
                    result: [
                        "id": .string(id),
                        "request_id": .string(request.uid.uuidString),
                        "file_name": .string(attachment.fileName),
                        "type": .string(attachment.category.rawValue),
                        "bytes": .int(Int(attachment.byteCount)),
                        "text_state": .string(attachment.ocrState.rawValue),
                        "sha256": .string(attachment.sha256),
                        "total_characters": .int(text.count),
                        "offset": .int(offset),
                        "text": untrusted(chunk.text),
                        "next_offset": chunk.next.map { .int($0) } ?? .null,
                        "notice": Self.untrustedNotice,
                    ],
                    summary: "Read “\(attachment.fileName)”",
                    request: request
                )
            }
            if let email = request.emailList.first(where: { $0.assistantID == id }) {
                let chunk = slice(email.bodyPreview, offset: offset, length: length)
                return AssistantReadOutcome(
                    result: [
                        "id": .string(id),
                        "request_id": .string(request.uid.uuidString),
                        "subject": .string(email.subject),
                        "from": .string(email.sender),
                        "to": .string(email.recipients),
                        "date": day(email.sentAt ?? email.addedAt),
                        "direction": .string(email.directionRaw),
                        "message_id": .string(email.messageID),
                        "sha256": .string(email.sha256),
                        "total_characters": .int(email.bodyPreview.count),
                        "offset": .int(offset),
                        "text": untrusted(chunk.text),
                        "next_offset": chunk.next.map { .int($0) } ?? .null,
                        "notice": Self.untrustedNotice,
                    ],
                    summary: "Read email “\(email.displaySubject)”",
                    request: request
                )
            }
        }
        throw AssistantToolError.notFound("No attachment or email with id \(id). Ids come from get_request.")
    }

    private func slice(_ text: String, offset: Int, length: Int) -> (text: String, next: Int?) {
        guard offset < text.count else { return ("", nil) }
        let start = text.index(text.startIndex, offsetBy: offset)
        let end = text.index(start, offsetBy: length, limitedBy: text.endIndex) ?? text.endIndex
        let next = offset + text.distance(from: start, to: end)
        return (String(text[start..<end]), next < text.count ? next : nil)
    }

    // MARK: Duplicates

    func duplicateCandidate(_ request: RecordsRequest) -> DuplicateRequestGuard.Candidate {
        DuplicateRequestGuard.Candidate(
            key: request.uid.uuidString,
            title: request.title,
            agencyKey: request.agency?.assistantID ?? request.municipality,
            confirmationNumber: request.confirmationNumber,
            date: request.submittedAt ?? request.createdAt
        )
    }

    /// Likely duplicates of `candidate` among the requests in scope.
    func duplicates(of candidate: DuplicateRequestGuard.Candidate, windowDays: Int, scope: AssistantScope) -> [JSONValue] {
        let requests = scope.requests(allRequests())
        let byKey = Dictionary(requests.map { ($0.uid.uuidString, $0) }) { first, _ in first }
        return DuplicateRequestGuard.matches(
            for: candidate,
            among: requests.map(duplicateCandidate),
            windowDays: windowDays,
            calendar: deadlineEngine.calendar
        ).compactMap { match in
            guard let request = byKey[match.key] else { return nil }
            return ["reason": .string(match.reason), "request": requestSummary(request)]
        }
    }

    func findDuplicates(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let window = try arguments.int("window_days", in: 0...365) ?? DuplicateRequestGuard.defaultWindowDays
        let candidate: DuplicateRequestGuard.Candidate
        var subject: RecordsRequest?
        if arguments.has("request") {
            let request = try requiredRequest(arguments, scope)
            subject = request
            candidate = duplicateCandidate(request)
        } else {
            let title = try arguments.requiredString("title")
            let agency = try arguments.requiredString("agency")
            candidate = DuplicateRequestGuard.Candidate(
                key: "new",
                title: title,
                agencyKey: (try? resolveAgency(agency).assistantID) ?? agency,
                confirmationNumber: try arguments.string("confirmation_number") ?? "",
                date: try arguments.date("filed_date") ?? now()
            )
        }
        let found = duplicates(of: candidate, windowDays: window, scope: scope)
        return AssistantReadOutcome(
            result: ["likely_duplicates": .array(found), "window_days": .int(window)],
            summary: "Checked for duplicates (\(found.count) found)",
            request: subject
        )
    }
}
