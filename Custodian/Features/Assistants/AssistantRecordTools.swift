//
//  AssistantRecordTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The rest of what the request window lets a person do, for assistants:
//  take a document, email, note, fee or timeline entry off a request
//  (kept aside so Undo brings it back, file and all), rename a document or
//  move it to another request, record an agency's interim reply, stop and
//  restart the statutory clock, and keep appeals and claimed exemptions.
//  Each goes through RequestWorkflowService like the app's own sheets.
//

import Foundation
import SwiftData

extension AssistantToolCatalog {
    static let attachmentArgument: (name: String, schema: JSONValue) = ("attachment", [
        "type": "string", "description": "The attachment's id (attachment-…) from get_request.",
    ])

    static let recordTools: [AssistantTool] = [
        AssistantTool(
            name: "remove_attachment",
            title: "Remove a document",
            description: "Takes a document off its request. Its file is kept aside, so undo_change (or Undo in Assistant Activity) brings it back exactly; a linked file stays where it is on disk. Use expected_version to make sure the request hasn't changed since you read it.",
            kind: .write,
            properties: [requestArgument, attachmentArgument],
            required: ["attachment"], destructive: true
        ),
        AssistantTool(
            name: "remove_email",
            title: "Remove an email",
            description: "Takes an email off its request, keeping its original aside so Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("email", string("The email's id (email-…) from get_request."))],
            required: ["email"], destructive: true
        ),
        AssistantTool(
            name: "remove_note",
            title: "Remove a note",
            description: "Removes a note from a request. Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("note", string("The note's id (note-…) from get_request."))],
            required: ["note"], destructive: true
        ),
        AssistantTool(
            name: "remove_fee",
            title: "Remove a fee entry",
            description: "Removes a fee entry recorded by mistake. Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("fee", string("The fee's id (fee-…) from get_request."))],
            required: ["fee"], destructive: true
        ),
        AssistantTool(
            name: "remove_timeline_event",
            title: "Remove a timeline entry",
            description: "Removes one entry from a request's timeline, as Delete on a timeline row does. Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("event", string("The timeline entry's id (event-…) from get_request."))],
            required: ["event"], destructive: true
        ),
        AssistantTool(
            name: "rename_attachment",
            title: "Rename a document",
            description: "Changes the name Custodian shows for a document. The stored file keeps its name, and the first name is remembered as original_file_name.",
            kind: .write,
            properties: [requestArgument, attachmentArgument, ("name", string("The new name, with its extension."))],
            required: ["attachment", "name"]
        ),
        AssistantTool(
            name: "move_attachment",
            title: "Move a document to another request",
            description: "Files a document (or, with an email id, an email) on another request instead, logged on both timelines.",
            kind: .write,
            properties: [
                requestArgument,
                ("attachment", string("The attachment's or email's id from get_request.")),
                ("to_request", string("The request to move it to: an id, an reference number or a confirmation number.")),
            ],
            required: ["attachment", "to_request"]
        ),
        AssistantTool(
            name: "record_reply",
            title: "Record an interim reply",
            description: "Records a reply from the agency that doesn't settle the request (an acknowledgement, a fee notice, a request to clarify, an extension notice), moving its last reply date. An acknowledgement of a submitted request marks it acknowledged. To record the final answer, use record_response; to move the deadline, grant_extension.",
            kind: .write,
            properties: [
                requestArgument,
                ("kind", enumeration(InterimReplyKind.allCases.map(\.rawValue), "acknowledgement, fee-notice, clarification, extension-notice or other.")),
                ("date", date("When the reply came (default today).")),
                ("summary", string("What the agency said.")),
                ("confirmation_number", string("The agency's receipt, tracking or reference number given in the reply; replaces the one on the request.")),
            ],
            required: ["request", "kind"]
        ),
        AssistantTool(
            name: "record_tolling",
            title: "Record FOIA tolling",
            description: "Records that the agency stopped the response clock to ask the requester for information or to settle fees, and when it restarted (the day the agency got the answer), as Record Tolling… does. The working days left when it stopped run again from the restart, and the result becomes the deadline override. Only for laws that allow tolling (FOIA); get_request's law lists none otherwise. For an open-ended stop under other laws, use pause_clock and resume_clock.",
            kind: .write,
            properties: [
                requestArgument,
                ("rule", string("The tolling rule's id (\"foia-information-request\", \"foia-fee-clarification\") or name; default the law's first.")),
                ("tolled_date", date("When the agency stopped the clock.")),
                ("resumed_date", date("When the agency received the answer and the clock restarted.")),
                ("note", string("A line for the timeline.")),
            ],
            required: ["request", "tolled_date", "resumed_date"]
        ),
        AssistantTool(
            name: "pause_clock",
            title: "Stop the statutory clock",
            description: "Stops a request's response clock, e.g. while an OPRA custodian waits for a certification the requester must supply (Moore v. Old Bridge) or a FOIA agency tolls to clarify. While stopped, no deadline runs, counts as overdue or reminds. resume_clock restarts it and moves the due dates out by the business days it was stopped.",
            kind: .write,
            properties: [
                requestArgument,
                ("date", date("The day the clock stopped (default today).")),
                ("reason", string("Why it stopped.")),
            ],
            required: ["request", "reason"]
        ),
        AssistantTool(
            name: "resume_clock",
            title: "Restart the statutory clock",
            description: "Restarts a stopped clock. The statutory and extended due dates move out by the business days it was stopped (on the law's holiday calendar); a deadline set by hand stays.",
            kind: .write,
            properties: [requestArgument, ("date", date("The day the clock restarted (default today)."))],
            required: ["request"]
        ),
        AssistantTool(
            name: "add_appeal",
            title: "Start an appeal",
            description: "Starts an appeal of a denial, as the Appeal sheet does: the venue (see get_request's law and venues from list_appeal_venues) sets the filing deadline. With filed_date it is also marked filed, moving the request to Appealed. Pending exemption claims are linked to it.",
            kind: .write,
            properties: [
                requestArgument,
                ("venue", string("The venue id, e.g. nj-grc, nj-superior-court, foia-agency-appeal.")),
                ("denied_date", date("When access was denied (default today).")),
                ("filed_date", date("When the appeal was filed, if it has been.")),
                ("docket", string("The docket or case number.")),
                ("notes", string("Notes on the appeal.")),
            ],
            required: ["request", "venue"]
        ),
        AssistantTool(
            name: "update_appeal",
            title: "Update an appeal",
            description: "Records what happened to an appeal: filed (filed_date, docket), a decision (outcome, decided_date, decision_summary, and optionally the request's new status), or withdrawn. Also edits its docket and notes.",
            kind: .write,
            properties: [
                requestArgument,
                ("appeal", string("The appeal's id (appeal-…) from get_request.")),
                ("filed_date", date("Mark it filed on this day.")),
                ("docket", string("The docket or case number.")),
                ("outcome", enumeration(AppealOutcome.allCases.map(\.rawValue), "The decision.")),
                ("decided_date", date("When it was decided (default today, with outcome).")),
                ("decision_summary", string("What was decided.")),
                ("new_status", string("With outcome: the request's status after the decision (a status key or name).")),
                ("withdrawn", ["type": "boolean", "description": "true: the appeal was withdrawn; the request's status before filing comes back."]),
                ("notes", string("Notes on the appeal (replaces them).")),
            ],
            required: ["appeal"]
        ),
        AssistantTool(
            name: "remove_appeal",
            title: "Remove an appeal",
            description: "Removes an appeal entered by mistake, putting back the request's status from before it was filed. Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("appeal", string("The appeal's id from get_request."))],
            required: ["appeal"], destructive: true
        ),
        AssistantTool(
            name: "add_exemption",
            title: "Record a claimed exemption",
            description: "Records an exemption the agency claimed in withholding or redacting records, for the exemption ledger.",
            kind: .write,
            properties: [
                requestArgument,
                ("code", string("The citation or code, e.g. \"N.J.S.A. 47:1A-1.1 (ACD)\" or \"(b)(7)(C)\".")),
                ("name", string("A short name, e.g. “Advisory, consultative or deliberative”.")),
                ("detail", string("What it was applied to.")),
                ("date", date("When the agency claimed it (default today).")),
            ],
            required: ["request", "code"]
        ),
        AssistantTool(
            name: "update_exemption",
            title: "Record an exemption's outcome",
            description: "Sets what happened to a claimed exemption: pending, sustained, released or withdrawn.",
            kind: .write,
            properties: [
                requestArgument,
                ("exemption", string("The exemption's id (exemption-…) from get_request.")),
                ("outcome", enumeration(ExemptionOutcome.allCases.map(\.rawValue), "pending, sustained, released or withdrawn.")),
            ],
            required: ["exemption", "outcome"]
        ),
        AssistantTool(
            name: "remove_exemption",
            title: "Remove a claimed exemption",
            description: "Removes an exemption recorded by mistake. Undo brings it back.",
            kind: .write,
            properties: [requestArgument, ("exemption", string("The exemption's id from get_request."))],
            required: ["exemption"], destructive: true
        ),
        AssistantTool(
            name: "duplicate_request",
            title: "Duplicate a request",
            description: "Makes a new draft from a request, as Duplicate in the Request menu does: the same agency, law, text and tags, none of its history.",
            kind: .write,
            properties: [requestArgument],
            required: ["request"]
        ),
    ]
}

extension CustodianAssistantToolbox {
    private typealias Change = AssistantChange

    private func outcome(_ request: RecordsRequest, _ extra: [String: JSONValue] = [:]) -> JSONValue {
        var object = extra
        object["request"] = requestSummary(request)
        return .object(object)
    }

    /// The request `arguments` names (if any) and the record with `id`
    /// on it, searching every request in scope when none is named.
    private func child<Row: AssistantRow>(
        _ key: String, _ arguments: AssistantArguments, _ scope: AssistantScope,
        _ list: (RecordsRequest) -> [Row]
    ) throws -> (request: RecordsRequest, row: Row) {
        let id = try arguments.requiredString(key)
        let candidates = try arguments.string("request").map { [try resolveRequest($0, scope)] } ?? scope.requests(allRequests())
        for request in candidates {
            if let row = list(request).first(where: { $0.assistantID == id }) { return (request, row) }
        }
        throw AssistantToolError.notFound("No \(key.replacingOccurrences(of: "_", with: " ")) \(id)\(arguments.has("request") ? " on that request" : " on a request assistants may use"). Ids are in get_request.")
    }

    // MARK: Removing

    func prepareRemoveAttachment(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, attachment) = try child("attachment", arguments, scope) { $0.attachmentList }
        let recorder = AssistantChangeRecorder()
        let name = attachment.fileName
        var change = AssistantPreparedChange(request: request, summary: "Remove “\(name)” from “\(request.displayTitle)”",
                                             preview: [Change(field: "attachments", before: name, after: "removed (kept aside for undo)")]) { [self] in
            let fields = attachment.rowFields
            let id = attachment.assistantID
            let held = await workflow.removeAttachmentKeepingFile(attachment, context: context)
            recorder.removedRow(kind: Attachment.rowKind, id: id, fields: fields, requestUID: request.uid, heldPath: held)
            return (outcome(request, ["removed": .string(id), "file_kept_for_undo": .bool(held != nil)]), request)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveEmail(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, email) = try child("email", arguments, scope) { $0.emailList }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Remove the email “\(email.displaySubject)” from “\(request.displayTitle)”",
                                             preview: [Change(field: "emails", before: email.displaySubject, after: "removed (kept aside for undo)")]) { [self] in
            let fields = email.rowFields
            let id = email.assistantID
            let held = await workflow.removeEmailKeepingFile(email, context: context)
            recorder.removedRow(kind: EmailMessage.rowKind, id: id, fields: fields, requestUID: request.uid, heldPath: held)
            return (outcome(request, ["removed": .string(id)]), request)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveNote(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, note) = try child("note", arguments, scope) { $0.noteList }
        return removal(of: note, on: request, label: "a note", preview: Change(field: "notes", before: String(note.text.prefix(80)), after: "removed")) { [self] in
            workflow.deleteNote(note, context: context)
        }
    }

    func prepareRemoveFee(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, fee) = try child("fee", arguments, scope) { $0.feeList }
        let text = "\(fee.kind.displayName): \(Formatters.currencyText(fee.amount))"
        return removal(of: fee, on: request, label: "a fee entry (\(text))", preview: Change(field: "fees", before: text, after: "removed")) { [self] in
            workflow.deleteFee(fee, context: context)
        }
    }

    func prepareRemoveEvent(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, event) = try child("event", arguments, scope) { $0.eventList }
        let text = event.title.isEmpty ? event.kind.displayName : event.title
        return removal(of: event, on: request, label: "the timeline entry “\(text)”", preview: Change(field: "timeline", before: text, after: "removed")) { [self] in
            workflow.deleteEvent(event, context: context)
        }
    }

    func prepareRemoveExemption(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, claim) = try child("exemption", arguments, scope) { $0.exemptionList }
        return removal(of: claim, on: request, label: "the exemption “\(claim.displayName)”", preview: Change(field: "exemptions", before: claim.displayName, after: "removed")) { [self] in
            workflow.removeExemption(claim, context: context)
        }
    }

    func prepareRemoveAppeal(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, appeal) = try child("appeal", arguments, scope) { $0.appealList }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Remove the appeal to \(appeal.displayVenueName) from “\(request.displayTitle)”",
                                             preview: [Change(field: "appeals", before: appeal.displayVenueName, after: "removed")]) { [self] in
            // Claims it challenged lose their link; watch them so Undo relinks.
            for claim in appeal.exemptions ?? [] { recorder.watch(claim) }
            recorder.removed(appeal)
            workflow.deleteAppeal(appeal, context: context)
            return (outcome(request), request)
        }
        change.recorder = recorder
        return change
    }

    /// A removal of a request's child that Undo can recreate.
    private func removal<Row: AssistantRow>(
        of row: Row, on request: RecordsRequest, label: String, preview: Change,
        _ remove: @escaping @MainActor () -> Void
    ) -> AssistantPreparedChange {
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Remove \(label) from “\(request.displayTitle)”", preview: [preview]) { [self] in
            let id = row.assistantID
            recorder.removed(row)
            remove()
            return (outcome(request, ["removed": .string(id)]), request)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Documents

    func prepareRenameAttachment(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, attachment) = try child("attachment", arguments, scope) { $0.attachmentList }
        let name = (try arguments.requiredString("name") as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != ".." else { throw AssistantToolError.invalid("name can't be blank.") }
        guard name != attachment.fileName else { throw AssistantToolError.invalid("The document is already called “\(name)”.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Rename “\(attachment.fileName)” to “\(name)”",
                                             preview: [Change(field: "file_name", before: attachment.fileName, after: name)]) { [self] in
            recorder.watch(attachment)
            workflow.renameAttachment(attachment, to: name, context: context)
            return (outcome(request, ["attachment_id": .string(attachment.assistantID), "file_name": .string(attachment.fileName)]), request)
        }
        change.recorder = recorder
        return change
    }

    func prepareMoveAttachment(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let id = try arguments.requiredString("attachment")
        let target = try resolveRequest(try arguments.requiredString("to_request"), scope)
        let recorder = AssistantChangeRecorder()
        let summary: String
        let row: any AssistantRow
        let source: RecordsRequest
        let name: String
        if id.hasPrefix("email-") {
            let found = try child("attachment", arguments, scope) { $0.emailList }
            source = found.request
            row = found.row
            name = found.row.displaySubject
        } else {
            let found = try child("attachment", arguments, scope) { $0.attachmentList }
            source = found.request
            row = found.row
            name = found.row.fileName
        }
        guard source.uid != target.uid else { throw AssistantToolError.invalid("It's already on “\(target.displayTitle)”.") }
        summary = "Move “\(name)” from “\(source.displayTitle)” to “\(target.displayTitle)”"
        var change = AssistantPreparedChange(request: source, summary: summary,
                                             preview: [Change(field: "request", before: source.displayTitle, after: target.displayTitle)]) { [self] in
            recorder.watch(row)
            recorder.touch(target.uid.uuidString)
            if let event = workflow.moveFiled(row, from: source, to: target, context: context) {
                recorder.created(event)
            }
            return (outcome(source, ["moved": .string(id), "to_request": requestSummary(target)]), source)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Replies and the clock

    func prepareRecordReply(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard let kind = try arguments.choice("kind", from: Dictionary(uniqueKeysWithValues: InterimReplyKind.allCases.map { ($0.rawValue, $0) })) else {
            throw AssistantToolError.invalid("kind is required: \(InterimReplyKind.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        let date = try arguments.date("date") ?? now()
        try notInFuture(date, "date")
        let summary = try arguments.string("summary") ?? ""
        let confirmation = try arguments.string("confirmation_number")?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let confirmation, confirmation.isEmpty { throw AssistantToolError.invalid("confirmation_number can't be blank; leave it out to keep the one on the request.") }
        var preview = [Change(field: "last_reply_date", before: day(request.lastReplyAt).stringValue ?? "", after: AssistantDates.dayString(max(date, request.lastReplyAt ?? date)))]
        if kind == .acknowledgement, request.statusKey == BuiltInStatus.submitted.rawValue {
            preview.append(Change(field: "status", before: statusCatalog.name(for: request.statusKey), after: statusCatalog.name(for: BuiltInStatus.acknowledged.rawValue)))
        }
        if let confirmation, confirmation != request.confirmationNumber {
            preview.append(Change(field: "confirmation_number", before: request.confirmationNumber, after: confirmation))
        }
        return AssistantPreparedChange(request: request, summary: "Record a \(kind.displayName.lowercased()) on “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.recordReply(request, kind: kind, on: date, summary: summary, confirmationNumber: confirmation ?? "", context: context)
            return (outcome(request), request)
        }
    }

    func prepareRecordTolling(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let rules = lawRegistry.law(id: request.lawID)?.tollingRules ?? []
        guard !rules.isEmpty else {
            throw AssistantToolError.invalid("“\(request.displayTitle)” is under a law that doesn't let the agency toll the clock. Use pause_clock and resume_clock for a stop.")
        }
        guard request.submittedAt != nil, let due = request.effectiveDueDate else {
            throw AssistantToolError.invalid("Tolling applies once the request is filed and has a deadline.")
        }
        let rule: TollingRule
        if let wanted = try arguments.string("rule") {
            guard let match = rules.first(where: { $0.id == wanted || $0.name.caseInsensitiveCompare(wanted) == .orderedSame }) else {
                throw AssistantToolError.invalid("Unknown rule “\(wanted)”. Rules: \(rules.map(\.id).joined(separator: ", ")).")
            }
            rule = match
        } else {
            rule = rules[0]
        }
        guard let tolled = try arguments.date("tolled_date"), let resumed = try arguments.date("resumed_date") else {
            throw AssistantToolError.invalid("tolled_date and resumed_date are required.")
        }
        try notInFuture(resumed, "resumed_date")
        guard resumed >= tolled else { throw AssistantToolError.invalid("resumed_date can't be before tolled_date.") }
        let note = try arguments.string("note") ?? ""
        let newDue = deadlineEngine.tolledDueDate(dueDate: due, tolledOn: tolled, resumedOn: resumed, lawID: request.lawID)
        let preview = [Change(field: "deadline_override", before: day(request.overrideDueAt).stringValue ?? "", after: AssistantDates.dayString(newDue))]
        return AssistantPreparedChange(request: request, summary: "Record tolling (\(rule.name)) on “\(request.displayTitle)”", preview: preview) { [self] in
            let result = workflow.recordTolling(request, rule: rule, tolledOn: tolled, resumedOn: resumed, note: note, context: context)
            return (outcome(request, ["due": day(result)]), request)
        }
    }

    func preparePauseClock(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard request.submittedAt != nil else { throw AssistantToolError.invalid("A draft has no clock to stop; it starts when the request is filed.") }
        guard request.openClockPause == nil else { throw AssistantToolError.invalid("The clock is already stopped; resume_clock restarts it.") }
        let date = try arguments.date("date") ?? now()
        try notInFuture(date, "date")
        let reason = try arguments.requiredString("reason")
        return AssistantPreparedChange(request: request, summary: "Stop the clock on “\(request.displayTitle)”",
                                       preview: [Change(field: "clock", before: "running", after: "stopped \(AssistantDates.dayString(date)): \(reason)")]) { [self] in
            let pause = try workflow.pauseClock(request, on: date, reason: reason, context: context)
            return (outcome(request, ["clock_stop_id": .string(pause.assistantID)]), request)
        }
    }

    func prepareResumeClock(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard let pause = request.openClockPause else { throw AssistantToolError.invalid("The clock isn't stopped.") }
        let date = try arguments.date("date") ?? now()
        try notInFuture(date, "date")
        let days = deadlineEngine.businessDaysPaused(from: pause.startedOn, to: date, lawID: request.lawID)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Restart the clock on “\(request.displayTitle)”",
                                             preview: [Change(field: "clock", before: "stopped since \(AssistantDates.dayString(pause.startedOn))", after: "running; due dates move \(days) business days")]) { [self] in
            recorder.watch(pause)
            try workflow.resumeClock(request, on: date, context: context)
            return (outcome(request, ["business_days_added": .int(days)]), request)
        }
        change.recorder = recorder
        return change
    }

    private func notInFuture(_ date: Date, _ name: String) throws {
        if deadlineEngine.calendar.startOfDay(for: date) > deadlineEngine.calendar.startOfDay(for: now()) {
            throw AssistantToolError.invalid("\(name) can't be in the future.")
        }
    }

    // MARK: Appeals and exemptions

    func prepareAddAppeal(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let venues = lawRegistry.law(id: request.lawID)?.appealOptions ?? []
        let venueID = try arguments.requiredString("venue")
        guard let venue = venues.first(where: { $0.id == venueID || $0.name.caseInsensitiveCompare(venueID) == .orderedSame }) else {
            throw AssistantToolError.invalid("Unknown venue “\(venueID)” for this request's law. Venues: \(venues.map(\.id).joined(separator: ", ")).")
        }
        let denied = try arguments.date("denied_date") ?? now()
        let filed = try arguments.date("filed_date")
        if let filed { try notInFuture(filed, "filed_date") }
        let docket = try arguments.string("docket") ?? ""
        let notes = try arguments.string("notes") ?? ""
        var preview = [Change(field: "appeals", before: "", after: "\(venue.name), denied \(AssistantDates.dayString(denied))")]
        if let filed { preview.append(Change(field: "status", before: statusCatalog.name(for: request.statusKey), after: "Appealed (filed \(AssistantDates.dayString(filed)))")) }
        return AssistantPreparedChange(request: request, summary: "Start an appeal to \(venue.name) on “\(request.displayTitle)”", preview: preview) { [self] in
            let appeal = workflow.startAppeal(for: request, venue: venue, deniedOn: denied, notes: notes, context: context)
            if let filed {
                workflow.markAppealFiled(appeal, on: filed, docketNumber: docket, context: context)
            } else if !docket.isEmpty {
                appeal.docketNumber = docket
                try? context.save()
            }
            return (outcome(request, ["appeal_id": .string(appeal.assistantID), "filing_deadline": day(appeal.filingDeadline)]), request)
        }
    }

    func prepareUpdateAppeal(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, appeal) = try child("appeal", arguments, scope) { $0.appealList }
        let filed = try arguments.date("filed_date")
        if let filed { try notInFuture(filed, "filed_date") }
        let docket = try arguments.string("docket")
        let outcomeValue = try arguments.choice("outcome", from: Dictionary(uniqueKeysWithValues: AppealOutcome.allCases.map { ($0.rawValue, $0) }))
        let decided = try arguments.date("decided_date") ?? now()
        let decisionSummary = try arguments.string("decision_summary") ?? ""
        let newStatus = try arguments.string("new_status").map(statusKey(for:))
        let withdrawn = try arguments.bool("withdrawn") ?? false
        let notes = try arguments.string("notes")
        if withdrawn, outcomeValue != nil { throw AssistantToolError.invalid("An appeal is either decided (outcome) or withdrawn, not both.") }
        if filed != nil, appeal.status != .preparing { throw AssistantToolError.invalid("The appeal is already \(appeal.status.displayName.lowercased()).") }
        if newStatus != nil, outcomeValue == nil { throw AssistantToolError.invalid("new_status goes with outcome.") }

        var preview: [Change] = []
        if let filed { preview.append(Change(field: "appeal", before: appeal.status.displayName, after: "Filed \(AssistantDates.dayString(filed))")) }
        if let docket, docket != appeal.docketNumber { preview.append(Change(field: "docket", before: appeal.docketNumber, after: docket)) }
        if let outcomeValue { preview.append(Change(field: "appeal", before: appeal.status.displayName, after: "Decided: \(outcomeValue.displayName)")) }
        if withdrawn { preview.append(Change(field: "appeal", before: appeal.status.displayName, after: "Withdrawn")) }
        if let notes, notes != appeal.notes { preview.append(Change(field: "appeal_notes", before: appeal.notes, after: notes)) }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change on the appeal.") }

        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Update the appeal to \(appeal.displayVenueName) on “\(request.displayTitle)”", preview: preview) { [self] in
            recorder.watch(appeal)
            for claim in appeal.exemptions ?? [] { recorder.watch(claim) }
            if let filed {
                workflow.markAppealFiled(appeal, on: filed, docketNumber: docket ?? "", context: context)
            } else if let docket {
                appeal.docketNumber = docket
                appeal.updatedAt = .now
            }
            if let notes { appeal.notes = notes; appeal.updatedAt = .now }
            if let outcomeValue {
                workflow.recordAppealDecision(appeal, outcome: outcomeValue, on: decided, summary: decisionSummary,
                                              newRequestStatusKey: newStatus, context: context)
            }
            if withdrawn { workflow.withdrawAppeal(appeal, context: context) }
            try? context.save()
            return (outcome(request, ["appeal_id": .string(appeal.assistantID), "appeal_status": .string(appeal.statusRaw)]), request)
        }
        change.recorder = recorder
        return change
    }

    func prepareAddExemption(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let code = try arguments.requiredString("code")
        let name = try arguments.string("name") ?? ""
        let detail = try arguments.string("detail") ?? ""
        let date = try arguments.date("date") ?? now()
        return AssistantPreparedChange(request: request, summary: "Record the exemption \(name.isEmpty ? code : name) on “\(request.displayTitle)”",
                                       preview: [Change(field: "exemptions", before: "", after: name.isEmpty ? code : "\(code) (\(name))")]) { [self] in
            let claim = workflow.recordExemption(code: code, name: name, on: request, detail: detail, claimedOn: date, context: context)
            return (outcome(request, ["exemption_id": .string(claim.assistantID)]), request)
        }
    }

    func prepareUpdateExemption(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let (request, claim) = try child("exemption", arguments, scope) { $0.exemptionList }
        guard let value = try arguments.choice("outcome", from: Dictionary(uniqueKeysWithValues: ExemptionOutcome.allCases.map { ($0.rawValue, $0) })) else {
            throw AssistantToolError.invalid("outcome is required.")
        }
        guard value != claim.outcome else { throw AssistantToolError.invalid("The exemption is already \(value.displayName.lowercased()).") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: request, summary: "Mark the exemption \(claim.displayName) \(value.displayName.lowercased())",
                                             preview: [Change(field: "exemption", before: claim.outcome.displayName, after: value.displayName)]) { [self] in
            recorder.watch(claim)
            workflow.setExemptionOutcome(claim, to: value, context: context)
            return (outcome(request), request)
        }
        change.recorder = recorder
        return change
    }

    func prepareDuplicateRequest(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let source = try requiredRequest(arguments, scope)
        return AssistantPreparedChange(request: nil, summary: "Duplicate “\(source.displayTitle)”",
                                       preview: [Change(field: "request", before: "", after: "\(source.displayTitle) Copy (draft)")]) { [self] in
            let copy = workflow.duplicate(source, context: context)
            return (requestSummary(copy), copy)
        }
    }
}

extension AssistantChangeRecorder {
    /// Records a removal from fields captured before the record went.
    func removedRow(kind: String, id: String, fields: AssistantRowFields, requestUID: UUID?, heldPath: String?) {
        appendRemoved(AssistantRemovedRow(kind: kind, id: id, fields: fields, requestUID: requestUID, heldPath: heldPath))
    }
}
