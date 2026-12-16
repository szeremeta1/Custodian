//
//  AssistantLinkTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What schema V9 added to a request, for assistants: links to other
//  requests, the release ledger (pages released in full, in part and
//  withheld) and the contact log. Each goes through
//  RequestWorkflowService like the request window's own sheets.
//

import Foundation
import SwiftData

extension AssistantToolCatalog {
    static let linkTools: [AssistantTool] = [
        AssistantTool(
            name: "link_requests",
            title: "Link two requests",
            description: "Links a request to the one it builds on: request is a follow-up, resubmission, narrowed version or appeal of to, the same request sent twice, or just related. Two requests carry one link at most. get_request lists a request's links from both ends.",
            kind: .write,
            properties: [
                requestArgument,
                ("to", string("The earlier request it builds on: id, reference number or title.")),
                ("kind", enumeration(RequestLinkKind.allCases.map(\.rawValue), "How request relates to to (default related).")),
                ("note", string("Why they're linked.")),
            ],
            required: ["request", "to"]
        ),
        AssistantTool(
            name: "unlink_requests",
            title: "Remove a link between requests",
            description: "Removes a link between two requests. Both requests stay exactly as they were. Undo brings the link back.",
            kind: .write,
            properties: [requestArgument, ("link", string("The link's id (link-…) from get_request."))],
            required: ["link"], destructive: true
        ),
        AssistantTool(
            name: "record_release",
            title: "Record released pages",
            description: "Adds a line to a request's release ledger: how many pages a response released in full, released in part (with redactions) and withheld. At least one count must be above zero. get_request totals the ledger.",
            kind: .write,
            properties: [
                requestArgument,
                ("received", date("The day the response arrived (default today).")),
                ("pages_in_full", pageCount("Pages released in full.")),
                ("pages_in_part", pageCount("Pages released with redactions.")),
                ("pages_withheld", pageCount("Pages withheld entirely.")),
                ("note", string("What this release was.")),
            ],
            required: ["request"]
        ),
        AssistantTool(
            name: "update_release",
            title: "Correct a release ledger line",
            description: "Corrects a release ledger line's day, page counts or note. Only what you pass changes.",
            kind: .write,
            properties: [
                requestArgument,
                ("release", string("The ledger line's id (release-…) from get_request.")),
                ("received", date("The day the response arrived.")),
                ("pages_in_full", pageCount("Pages released in full.")),
                ("pages_in_part", pageCount("Pages released with redactions.")),
                ("pages_withheld", pageCount("Pages withheld entirely.")),
                ("note", string("What this release was.")),
            ],
            required: ["release"]
        ),
        AssistantTool(
            name: "remove_release",
            title: "Remove a release ledger line",
            description: "Removes a release ledger line recorded by mistake. Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("release", string("The ledger line's id (release-…) from get_request."))],
            required: ["release"], destructive: true
        ),
        AssistantTool(
            name: "log_contact",
            title: "Log a call or conversation",
            description: "Logs a phone call, portal message or conversation with the agency on a request's timeline, so a verbal promise has a dated record. This only records it; Custodian never contacts anyone.",
            kind: .write,
            properties: [
                requestArgument,
                ("method", enumeration(ContactMethod.allCases.map(\.rawValue), "phone, portal, in-person or other (default phone).")),
                ("person", string("Who it was with.")),
                ("summary", string("What was said.")),
                ("promised", string("What the agency promised, if anything.")),
                ("date", date("When it happened (default today).")),
            ],
            required: ["request", "summary"]
        ),
        AssistantTool(
            name: "log_follow_up",
            title: "Log a follow-up sent",
            description: "Records a follow-up you sent the agency (a chase, a status inquiry, a final notice, a request for mediation) and when to follow up next. A follow-up after the due date takes the request off Overdue: it shows as chased, waiting until next_follow_up (default: a working week after the follow-up), and is overdue again if that day comes with no answer. A sent email filed with file_correspondence counts as a follow-up too; use this for portal messages, letters, calls and mediation, or to set the next date. This only records it; Custodian never contacts anyone.",
            kind: .write,
            properties: [
                requestArgument,
                ("date", date("When it was sent (default today).")),
                ("channel", enumeration(FollowUpChannel.allCases.map(\.rawValue), "email, portal, phone, letter, mediation or other.")),
                ("summary", string("What it asked or said.")),
                ("next_follow_up", date("When to follow up again if there is no answer, e.g. the end of the window a final notice gave. Default: five business days after date.")),
            ],
            required: ["request"]
        ),
    ]

    private static func pageCount(_ description: String) -> JSONValue {
        integer(description, minimum: 0, maximum: 10_000_000)
    }
}

extension CustodianAssistantToolbox {
    private typealias Change = AssistantChange

    private static let pageRange = 0...10_000_000

    private func outcome(_ request: RecordsRequest, _ extra: [String: JSONValue] = [:]) -> JSONValue {
        var object = extra
        object["request"] = requestSummary(request)
        return .object(object)
    }

    /// The request `arguments` names (if any) and its record with the id
    /// under `key`; without a request, every request in scope is tried.
    private func owned<Row: AssistantRow>(
        _ key: String, _ arguments: AssistantArguments, _ scope: AssistantScope,
        _ list: (RecordsRequest) -> [Row]
    ) throws -> (request: RecordsRequest, row: Row) {
        let id = try arguments.requiredString(key)
        let candidates = try arguments.string("request").map { [try resolveRequest($0, scope)] } ?? scope.requests(allRequests())
        for request in candidates {
            if let row = list(request).first(where: { $0.assistantID == id }) { return (request, row) }
        }
        throw AssistantToolError.notFound("No \(key) \(id)\(arguments.has("request") ? " on that request" : " on a request assistants may use"). Ids are in get_request.")
    }

    // MARK: Reading

    /// A request's links, from both ends, as get_request shows them.
    func linkedRequestsJSON(_ request: RecordsRequest) -> JSONValue {
        .array(request.linkedRequests.map { linked in
            [
                "id": .string(linked.link.assistantID),
                "kind": .string(linked.link.kindRaw),
                "reads": .string(linked.label),
                "direction": .string(linked.isOutgoing ? "this request builds on the other" : "the other builds on this request"),
                "request": requestSummary(linked.other),
                "note": untrusted(linked.link.note),
            ]
        })
    }

    /// A request's release ledger and its totals.
    func releasesJSON(_ request: RecordsRequest) -> JSONValue {
        let totals = request.releaseTotals
        return [
            "pages": .int(totals.pageCount),
            "pages_in_full": .int(totals.releasedInFull),
            "pages_in_part": .int(totals.releasedInPart),
            "pages_withheld": .int(totals.withheld),
            "entries": .array(request.releasesByDate.map { entry in
                [
                    "id": .string(entry.assistantID),
                    "received": day(entry.receivedOn),
                    "pages_in_full": .int(entry.pagesReleasedInFull),
                    "pages_in_part": .int(entry.pagesReleasedInPart),
                    "pages_withheld": .int(entry.pagesWithheld),
                    "note": untrusted(entry.note),
                ]
            }),
        ]
    }

    // MARK: Links

    func prepareLinkRequests(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let other = try resolveRequest(try arguments.requiredString("to"), scope)
        let kind = try arguments.choice("kind", from: Dictionary(uniqueKeysWithValues: RequestLinkKind.allCases.map { ($0.rawValue, $0) })) ?? .related
        let note = try arguments.string("note") ?? ""
        guard request !== other else { throw AssistantToolError.invalid(RequestLinkError.sameRequest.errorDescription ?? "") }
        guard request.link(with: other) == nil else { throw AssistantToolError.invalid(RequestLinkError.alreadyLinked.errorDescription ?? "") }
        let preview = [Change(field: "links", before: "", after: "\(kind.displayName) “\(other.displayTitle)”")]
        return AssistantPreparedChange(request: request, summary: "Link “\(request.displayTitle)” to “\(other.displayTitle)”", preview: preview) { [self] in
            let link = try workflow.linkRequests(request, to: other, kind: kind, note: note, context: context)
            return (outcome(request, ["link_id": .string(link.assistantID)]), request)
        }
    }

    func prepareUnlinkRequests(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, link) = try owned("link", arguments, scope) { $0.linkedRequests.map(\.link) }
        let other = link.source === request ? link.target : link.source
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(
            request: request,
            summary: "Remove the link between “\(request.displayTitle)” and “\(other?.displayTitle ?? "another request")”",
            preview: [Change(field: "links", before: other?.displayTitle ?? "", after: "removed")]
        ) { [self] in
            let id = link.assistantID
            recorder.removed(link)
            workflow.removeLink(link, context: context)
            return (outcome(request, ["removed": .string(id)]), request)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Release ledger

    func prepareRecordRelease(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let received = try arguments.date("received") ?? now()
        var totals = ReleaseTotals()
        totals.releasedInFull = try arguments.int("pages_in_full", in: Self.pageRange) ?? 0
        totals.releasedInPart = try arguments.int("pages_in_part", in: Self.pageRange) ?? 0
        totals.withheld = try arguments.int("pages_withheld", in: Self.pageRange) ?? 0
        let note = try arguments.string("note") ?? ""
        guard totals.pageCount > 0 else { throw AssistantToolError.invalid(ReleaseEntryError.noPages.errorDescription ?? "") }
        let preview = [Change(field: "releases", before: "", after: "\(AssistantDates.dayString(received)): \(totals.summary)")]
        return AssistantPreparedChange(request: request, summary: "Record released pages on “\(request.displayTitle)”", preview: preview) { [self] in
            let entry = try workflow.recordRelease(
                receivedOn: received, pagesReleasedInFull: totals.releasedInFull, pagesReleasedInPart: totals.releasedInPart,
                pagesWithheld: totals.withheld, note: note, to: request, context: context
            )
            return (outcome(request, ["release_id": .string(entry.assistantID), "releases": releasesJSON(request)]), request)
        }
    }

    func prepareUpdateRelease(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, entry) = try owned("release", arguments, scope) { $0.releaseList }
        let received = try arguments.date("received") ?? entry.receivedOn
        let inFull = try arguments.int("pages_in_full", in: Self.pageRange) ?? entry.pagesReleasedInFull
        let inPart = try arguments.int("pages_in_part", in: Self.pageRange) ?? entry.pagesReleasedInPart
        let withheld = try arguments.int("pages_withheld", in: Self.pageRange) ?? entry.pagesWithheld
        let note = try arguments.string("note") ?? entry.note
        guard inFull + inPart + withheld > 0 else { throw AssistantToolError.invalid(ReleaseEntryError.noPages.errorDescription ?? "") }

        var preview: [Change] = []
        if received != entry.receivedOn {
            preview.append(Change(field: "received", before: AssistantDates.dayString(entry.receivedOn), after: AssistantDates.dayString(received)))
        }
        if inFull != entry.pagesReleasedInFull { preview.append(Change(field: "pages_in_full", before: "\(entry.pagesReleasedInFull)", after: "\(inFull)")) }
        if inPart != entry.pagesReleasedInPart { preview.append(Change(field: "pages_in_part", before: "\(entry.pagesReleasedInPart)", after: "\(inPart)")) }
        if withheld != entry.pagesWithheld { preview.append(Change(field: "pages_withheld", before: "\(entry.pagesWithheld)", after: "\(withheld)")) }
        if note != entry.note { preview.append(Change(field: "release_note", before: entry.note, after: note)) }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change on the release.") }

        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Correct a release on “\(request.displayTitle)”", preview: preview) { [self] in
            recorder.watch(entry)
            try workflow.updateRelease(
                entry, receivedOn: received, pagesReleasedInFull: inFull, pagesReleasedInPart: inPart,
                pagesWithheld: withheld, note: note, context: context
            )
            return (outcome(request, ["release_id": .string(entry.assistantID), "releases": releasesJSON(request)]), request)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveRelease(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, entry) = try owned("release", arguments, scope) { $0.releaseList }
        var totals = ReleaseTotals()
        totals.releasedInFull = entry.pagesReleasedInFull
        totals.releasedInPart = entry.pagesReleasedInPart
        totals.withheld = entry.pagesWithheld
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(
            request: request,
            summary: "Remove a release (\(totals.summary)) from “\(request.displayTitle)”",
            preview: [Change(field: "releases", before: totals.summary, after: "removed")]
        ) { [self] in
            let id = entry.assistantID
            recorder.removed(entry)
            workflow.deleteRelease(entry, context: context)
            return (outcome(request, ["removed": .string(id)]), request)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Contact log

    func prepareLogContact(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let method = try arguments.choice("method", from: Dictionary(uniqueKeysWithValues: ContactMethod.allCases.map { ($0.rawValue, $0) })) ?? .phone
        let person = try arguments.string("person") ?? ""
        let summary = try arguments.requiredString("summary")
        let promised = try arguments.string("promised") ?? ""
        let date = try arguments.date("date") ?? now()
        let title = RequestWorkflowService.contactTitle(method: method, person: person)
        let preview = [Change(field: "timeline", before: "", after: "\(AssistantDates.dayString(date)): \(title)")]
        return AssistantPreparedChange(request: request, summary: "Log “\(title)” on “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.logContact(request, method: method, person: person, summary: summary, promised: promised, on: date, context: context)
            return (outcome(request), request)
        }
    }

    func prepareLogFollowUp(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let channel = try arguments.choice("channel", from: Dictionary(uniqueKeysWithValues: FollowUpChannel.allCases.map { ($0.rawValue, $0) }))
        let summary = try arguments.string("summary") ?? ""
        let date = try arguments.date("date") ?? now()
        let next = try arguments.date("next_follow_up")
        if let next, deadlineEngine.calendar.startOfDay(for: next) <= deadlineEngine.calendar.startOfDay(for: date) {
            throw AssistantToolError.invalid("next_follow_up must be after the day the follow-up was sent.")
        }
        let preview = [
            Change(field: "timeline", before: "", after: "\(AssistantDates.dayString(date)): Follow-Up Sent"),
            Change(
                field: "follow_up_date",
                before: day(deadlineEngine.followUpDate(for: request, statusCatalog: statusCatalog)).stringValue ?? "",
                after: next.map(AssistantDates.dayString) ?? "computed"
            ),
        ]
        return AssistantPreparedChange(request: request, summary: "Log a follow-up sent on “\(request.displayTitle)”", preview: preview) { [self] in
            let followUp = workflow.logFollowUp(request, channel: channel, summary: summary, on: date, nextFollowUp: next, context: context)
            return (outcome(request, ["next_follow_up": day(followUp)]), request)
        }
    }
}
