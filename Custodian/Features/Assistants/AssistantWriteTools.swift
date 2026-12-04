//
//  AssistantWriteTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The tools that change things. Each one validates its arguments as the
//  matching sheet would, describes the change for the approval panel, and
//  then makes it through `RequestWorkflowService`, the same calls the app's
//  own sheets make, so the timeline, deadlines and reminders follow. None
//  of them deletes anything, sends anything or pays anything.
//

import Foundation
import SwiftData

extension CustodianAssistantToolbox {
    private typealias Change = AssistantChange

    private func result(_ request: RecordsRequest, _ extra: [String: JSONValue] = [:]) -> JSONValue {
        var object = extra
        object["request"] = requestSummary(request)
        return .object(object)
    }

    // MARK: create_request

    func prepareCreateRequest(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let title = try arguments.requiredString("title")
        let agencyName = try arguments.requiredString("agency")
        let existingAgency = try? resolveAgency(agencyName)
        let workspace = try arguments.string("workspace").map { try resolveWorkspace($0, scope) }
        if workspace == nil, !scope.allowsNoWorkspace {
            throw AssistantToolError.outOfScope("Assistants may only add requests to the workspaces the user allowed; name one with workspace.")
        }
        let lawID = try arguments.string("law").map(lawID(for:))
        let method = try arguments.choice("submission_method", from: Dictionary(uniqueKeysWithValues: SubmissionMethod.allCases.map { ($0.rawValue, $0) }))
        let filed = try arguments.date("filed_date")
        if let filed, deadlineEngine.calendar.startOfDay(for: filed) > deadlineEngine.calendar.startOfDay(for: now()) {
            throw AssistantToolError.invalid("filed_date can't be in the future; leave it out to keep the request a draft.")
        }
        let confirmation = try arguments.string("confirmation_number")?.trimmingCharacters(in: .whitespaces) ?? ""
        let text = try arguments.string("records_requested") ?? ""
        let contacts = try arguments.string("contacts") ?? ""
        let tags = try arguments.stringArray("tags")?.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
        let referenceNumber = try arguments.string("reference_number")?.trimmingCharacters(in: .whitespaces)
        if let referenceNumber, let other = allRequests().first(where: { ReferenceNumbering.isTaken(referenceNumber, among: [$0.registerID]) }) {
            throw AssistantToolError(code: "reference_number_taken", message: "\(referenceNumber) is already the reference number of “\(other.displayTitle)”.",
                                     details: ["request": .string(other.uid.uuidString)])
        }
        let received = try arguments.date("agency_received_date")
        if received != nil, filed == nil { throw AssistantToolError.invalid("agency_received_date needs filed_date.") }
        let allowDuplicate = try arguments.bool("allow_duplicate") ?? false
        let duplicateReason = try arguments.string("duplicate_reason")?.trimmingCharacters(in: .whitespaces) ?? ""

        let candidate = DuplicateRequestGuard.Candidate(
            key: "new",
            title: title,
            agencyKey: existingAgency?.assistantID ?? agencyName,
            confirmationNumber: confirmation,
            date: filed ?? now()
        )
        let found = duplicates(of: candidate, windowDays: DuplicateRequestGuard.defaultWindowDays, scope: scope)
        if !found.isEmpty {
            guard allowDuplicate else {
                throw AssistantToolError(
                    code: "likely_duplicate",
                    message: "This looks like a request already in Custodian. Check likely_duplicates; if it really is a new request, call again with allow_duplicate: true and a duplicate_reason.",
                    details: ["likely_duplicates": .array(found)]
                )
            }
            guard !duplicateReason.isEmpty else {
                throw AssistantToolError.invalid("allow_duplicate needs a duplicate_reason saying why this isn't a duplicate.")
            }
        }

        var preview: [Change] = [
            Change(field: "title", before: "", after: title),
            Change(field: "agency", before: "", after: existingAgency?.displayName ?? "\(agencyName) (new agency)"),
            Change(field: "workspace", before: "", after: workspace?.displayName ?? "No Workspace"),
        ]
        if let filed { preview.append(Change(field: "filed_date", before: "", after: AssistantDates.dayString(filed))) }
        if !confirmation.isEmpty { preview.append(Change(field: "confirmation_number", before: "", after: confirmation)) }
        if !duplicateReason.isEmpty { preview.append(Change(field: "duplicate_reason", before: "", after: duplicateReason)) }

        return AssistantPreparedChange(request: nil, summary: "Create “\(title)”", preview: preview) { [self] in
            let agency = existingAgency ?? {
                let created = Agency(name: agencyName)
                context.insert(created)
                return created
            }()
            let request = workflow.createRequest(title: title, in: workspace, agency: agency, referenceNumber: referenceNumber, context: context)
            workflow.editDetails(of: request, undoName: "New Request", context: context) { request in
                if let lawID { request.lawID = lawID }
                if let method { request.submissionMethod = method }
                request.requestText = text
                request.recipient = contacts
                if !confirmation.isEmpty { request.confirmationNumber = confirmation }
                for name in tags { request.addTag(TagService.findOrCreate(named: name, context: context)) }
            }
            if !duplicateReason.isEmpty {
                workflow.addMilestone(title: "Filed Despite Possible Duplicate", detail: duplicateReason, date: now(), to: request, context: context)
            }
            if let filed {
                workflow.markSubmitted(request, on: filed, method: method ?? request.submissionMethod, confirmationNumber: confirmation, context: context)
            }
            if let received { workflow.setAgencyReceivedDate(request, to: received, context: context) }
            return (result(request), request)
        }
    }

    // MARK: update_request

    func prepareUpdateRequest(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let textFields: [(argument: String, keyPath: ReferenceWritableKeyPath<RecordsRequest, String>)] = [
            ("title", \.title), ("records_requested", \.requestText), ("confirmation_number", \.confirmationNumber),
            ("assigned_to", \.assignedTo), ("records_received_summary", \.recordsReceivedSummary),
            ("reference_url", \.referenceURLString), ("custodian_name", \.custodianName), ("recipient", \.recipient),
            ("topic", \.topic), ("identifiers", \.identifiers),
        ]
        var edits: [(ReferenceWritableKeyPath<RecordsRequest, String>, String)] = []
        var preview: [Change] = []
        for field in textFields where arguments.has(field.argument) {
            var value = try arguments.string(field.argument) ?? ""
            if field.argument == "title" {
                value = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !value.isEmpty else { throw AssistantToolError.invalid("title can't be blank.") }
            }
            guard request[keyPath: field.keyPath] != value else { continue }
            edits.append((field.keyPath, value))
            preview.append(Change(field: field.argument, before: request[keyPath: field.keyPath], after: value))
        }
        let method = try arguments.choice("submission_method", from: Dictionary(uniqueKeysWithValues: SubmissionMethod.allCases.map { ($0.rawValue, $0) }))
        if let method, method != request.submissionMethod {
            preview.append(Change(field: "submission_method", before: request.submissionMethodRaw, after: method.rawValue))
        }
        let commercial = try arguments.bool("commercial_use")
        if let commercial, commercial != request.isCommercialUse {
            preview.append(Change(field: "commercial_use", before: request.isCommercialUse ? "yes" : "no", after: commercial ? "yes" : "no"))
        }
        let setsStatedDue = arguments.has("agency_stated_due_date")
        let statedDue = try arguments.date("agency_stated_due_date")
        if setsStatedDue {
            preview.append(Change(field: "agency_stated_due_date", before: day(request.agencyStatedDueAt).stringValue ?? "", after: statedDue.map(AssistantDates.dayString) ?? ""))
        }
        let setsOverride = arguments.has("deadline_override")
        let override = try arguments.date("deadline_override")
        if setsOverride {
            preview.append(Change(field: "deadline_override", before: day(request.overrideDueAt).stringValue ?? "", after: override.map(AssistantDates.dayString) ?? ""))
        }
        let tags = try arguments.stringArray("tags")?.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let tags {
            preview.append(Change(field: "tags", before: request.tagList.map(\.displayName).joined(separator: ", "), after: tags.joined(separator: ", ")))
        }
        let record = try recordCorrections(arguments, request)
        preview += record.preview
        guard !preview.isEmpty else {
            throw AssistantToolError.invalid("Nothing to change: pass at least one field with a new value.")
        }

        return AssistantPreparedChange(request: request, summary: "Update “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.editDetails(of: request, context: context) { request in
                for (keyPath, value) in edits { request[keyPath: keyPath] = value }
                if let method { request.submissionMethod = method }
                if let commercial { request.isCommercialUse = commercial }
                if setsStatedDue { request.agencyStatedDueAt = statedDue }
                if let tags {
                    request.tags = tags.map { TagService.findOrCreate(named: $0, context: context) }
                }
            }
            if setsOverride {
                workflow.overrideDeadline(request, to: override, context: context)
            }
            try record.apply()
            return (result(request), request)
        }
    }

    /// The record fields update_request can correct, beyond the plain
    /// text ones: the reference number, the filed and received dates, the
    /// last reply, the agency, the law, the venue and FOIA facts.
    private func recordCorrections(_ arguments: AssistantArguments, _ request: RecordsRequest) throws -> (preview: [Change], apply: () throws -> Void) {
        var preview: [Change] = []
        var steps: [() throws -> Void] = []

        if arguments.has("reference_number") {
            let value = (try arguments.string("reference_number") ?? "").trimmingCharacters(in: .whitespaces)
            if value != request.registerID {
                if let other = allRequests().first(where: { $0.uid != request.uid && ReferenceNumbering.isTaken(value, among: [$0.registerID]) }) {
                    throw AssistantToolError(code: "reference_number_taken", message: "\(value) is already the reference number of “\(other.displayTitle)”.",
                                             details: ["request": .string(other.uid.uuidString)])
                }
                preview.append(Change(field: "reference_number", before: request.registerID, after: value))
                steps.append { [self] in try workflow.setReferenceNumber(request, to: value, context: context) }
            }
        }
        if arguments.has("filed_date") {
            guard let filed = try arguments.date("filed_date") else { throw AssistantToolError.invalid("filed_date can't be cleared; set the status back to draft instead.") }
            guard request.submittedAt != nil else { throw AssistantToolError.invalid("The request isn't filed yet; use set_status submitted with date.") }
            if deadlineEngine.calendar.startOfDay(for: filed) > deadlineEngine.calendar.startOfDay(for: now()) {
                throw AssistantToolError.invalid("filed_date can't be in the future.")
            }
            preview.append(Change(field: "filed_date", before: day(request.submittedAt).stringValue ?? "", after: AssistantDates.dayString(filed)))
            steps.append { [self] in workflow.correctFiledDate(request, to: filed, context: context) }
        }
        if arguments.has("agency_received_date") {
            let received = try arguments.date("agency_received_date")
            if received != nil, request.submittedAt == nil { throw AssistantToolError.invalid("A draft has no received date; file it first.") }
            if let received, let filed = request.submittedAt,
               deadlineEngine.calendar.startOfDay(for: received) < deadlineEngine.calendar.startOfDay(for: filed) {
                throw AssistantToolError.invalid("agency_received_date can't be before the filed date (\(AssistantDates.dayString(filed))).")
            }
            preview.append(Change(field: "agency_received_date", before: day(request.agencyReceivedAt).stringValue ?? "", after: received.map(AssistantDates.dayString) ?? ""))
            steps.append { [self] in workflow.setAgencyReceivedDate(request, to: received, context: context) }
        }
        if arguments.has("last_reply_date") {
            let reply = try arguments.date("last_reply_date")
            preview.append(Change(field: "last_reply_date", before: day(request.lastReplyAt).stringValue ?? "", after: reply.map(AssistantDates.dayString) ?? ""))
            steps.append { [self] in workflow.setLastReplyDate(request, to: reply, context: context) }
        }
        if let reference = try arguments.string("agency") {
            let agency = try resolveAgency(reference)
            if agency.persistentModelID != request.agency?.persistentModelID {
                preview.append(Change(field: "agency", before: request.agency?.displayName ?? "", after: agency.displayName))
                steps.append { [self] in workflow.changeAgency(of: request, to: agency, context: context) }
            }
        }
        if let reference = try arguments.string("law") {
            let law = try lawID(for: reference)
            if law != request.lawID {
                preview.append(Change(field: "law", before: request.lawID, after: law))
                if request.submittedAt == nil {
                    steps.append { [self] in try workflow.changeLaw(of: request, to: law, context: context) }
                } else {
                    // A filed request under the wrong law: a correction,
                    // which works the statutory due date out again.
                    let closures = arguments.has("agency") ? AgencyClosures.none : request.agencyClosures
                    let newDue = request.clockStartDate.flatMap { deadlineEngine.statutoryDueDate(forSubmissionOn: $0, lawID: law, closures: closures) }
                    preview.append(Change(field: "statutory_due_date", before: day(request.statutoryDueAt).stringValue ?? "", after: newDue.map(AssistantDates.dayString) ?? ""))
                    steps.append { [self] in workflow.correctLaw(of: request, to: law, context: context) }
                }
            }
        }
        var plain: [(ReferenceWritableKeyPath<RecordsRequest, String>, String, String)] = []
        for (argument, path) in [("municipality", \RecordsRequest.municipality), ("county", \RecordsRequest.county)] {
            if let value = try arguments.string(argument), value != request[keyPath: path] {
                plain.append((path, value, argument))
            }
        }
        if let category = try arguments.choice("fee_category", from: Dictionary(uniqueKeysWithValues: FOIAFeeCategory.allCases.map { ($0.rawValue, $0) })),
           category.rawValue != request.feeCategoryRaw {
            guard request.lawID == FederalFOIA.lawID else { throw AssistantToolError.invalid("fee_category applies only to FOIA requests.") }
            plain.append((\.feeCategoryRaw, category.rawValue, "fee_category"))
        }
        for (path, value, name) in plain {
            preview.append(Change(field: name, before: request[keyPath: path], after: value))
        }
        let expedited = try arguments.bool("expedited")
        if let expedited, expedited != request.expeditedRequested {
            guard request.lawID == FederalFOIA.lawID else { throw AssistantToolError.invalid("expedited applies only to FOIA requests.") }
            preview.append(Change(field: "expedited_requested", before: request.expeditedRequested ? "yes" : "no", after: expedited ? "yes" : "no"))
        }
        if !plain.isEmpty || expedited != nil {
            steps.append { [self] in
                workflow.editDetails(of: request, context: context) { request in
                    for (path, value, _) in plain { request[keyPath: path] = value }
                    if let expedited { request.expeditedRequested = expedited }
                }
            }
        }
        return (preview, { for step in steps { try step() } })
    }

    // MARK: Status and responses

    func prepareSetStatus(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let key = try statusKey(for: try arguments.requiredString("status"))
        let date = try arguments.date("date") ?? now()
        let note = try arguments.string("note") ?? ""
        guard key != request.statusKey || key == BuiltInStatus.submitted.rawValue else {
            throw AssistantToolError.invalid("The request is already \(statusCatalog.name(for: key)).")
        }
        // Reopening a resolved request undoes a result: say why.
        let reopens = !statusCatalog.isOpen(request.statusKey) && statusCatalog.isOpen(key)
        let reason = try arguments.string("reason")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if reopens, reason.isEmpty {
            throw AssistantToolError.invalid("“\(request.displayTitle)” is \(statusCatalog.name(for: request.statusKey)); moving it back to \(statusCatalog.name(for: key)) reopens it. Pass reason saying why (it goes on the timeline).")
        }
        var preview = [Change(field: "status", before: statusCatalog.name(for: request.statusKey), after: statusCatalog.name(for: key))]
        // Reopening a filed request keeps its filed date; only a first
        // submission sets one.
        let submits = key == BuiltInStatus.submitted.rawValue && !(reopens && request.submittedAt != nil)
        if submits {
            guard arguments.has("date") else {
                throw AssistantToolError.invalid("Marking a request submitted needs date: the day it was filed.")
            }
            preview.append(Change(field: "filed_date", before: day(request.submittedAt).stringValue ?? "", after: AssistantDates.dayString(date)))
        }
        return AssistantPreparedChange(request: request, summary: "Set “\(request.displayTitle)” to \(statusCatalog.name(for: key))", preview: preview) { [self] in
            if submits {
                workflow.markSubmitted(request, on: date, method: request.submissionMethod, context: context)
            } else {
                let line = reopens ? ["Reopened: \(reason)", note].filter { !$0.isEmpty }.joined(separator: ". ") : note
                workflow.changeStatus(request, to: key, note: line, on: date, context: context)
            }
            return (result(request), request)
        }
    }

    func prepareRecordResponse(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard let outcome = try arguments.choice("outcome", from: Dictionary(uniqueKeysWithValues: ResponseOutcome.allCases.map { ($0.rawValue, $0) })) else {
            throw AssistantToolError.invalid("outcome is required: complete, partial, no-records or denied.")
        }
        let date = try arguments.date("date") ?? now()
        let summary = try arguments.string("summary") ?? ""
        let received = try arguments.string("records_received")
        let preview = [
            Change(field: "status", before: statusCatalog.name(for: request.statusKey), after: statusCatalog.name(for: outcome.statusKey)),
            Change(field: "response", before: "", after: "\(outcome.displayName) on \(AssistantDates.dayString(date))" + (summary.isEmpty ? "" : ": \(summary)")),
        ]
        return AssistantPreparedChange(request: request, summary: "Record a response (\(outcome.displayName)) on “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.recordResponse(request, outcome: outcome, summary: summary, on: date, context: context)
            if let received, !received.isEmpty {
                workflow.editDetails(of: request, undoName: "Record Response", context: context) { $0.recordsReceivedSummary = received }
            }
            return (result(request), request)
        }
    }

    func prepareAddMilestone(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let title = try arguments.requiredString("title")
        let date = try arguments.date("date") ?? now()
        let detail = try arguments.string("detail") ?? ""
        let preview = [Change(field: "timeline", before: "", after: "\(AssistantDates.dayString(date)): \(title)")]
        return AssistantPreparedChange(request: request, summary: "Add “\(title)” to “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.addMilestone(title: title, detail: detail, date: date, to: request, context: context)
            return (result(request), request)
        }
    }

    // MARK: Fees

    func prepareAddFee(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard let amount = try arguments.money("amount") else { throw AssistantToolError.invalid("amount is required, like \"25.00\".") }
        guard let kind = try arguments.choice("kind", from: Dictionary(uniqueKeysWithValues: FeeKind.allCases.map { ($0.rawValue, $0) })) else {
            throw AssistantToolError.invalid("kind is required: \(FeeKind.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        let note = try arguments.string("note") ?? ""
        let preview = [Change(field: "fees", before: "", after: "\(kind.displayName): \(Formatters.currencyText(amount))" + (note.isEmpty ? "" : " (\(note))"))]
        return AssistantPreparedChange(request: request, summary: "Add a \(kind.displayName.lowercased()) fee of \(Formatters.currencyText(amount)) to “\(request.displayTitle)”", preview: preview) { [self] in
            let fee = workflow.addFee(amount: amount, kind: kind, note: note, to: request, context: context)
            return (result(request, ["fee_id": .string(fee.assistantID)]), request)
        }
    }

    func prepareMarkFeePaid(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let feeID = try arguments.requiredString("fee")
        guard let fee = request.feeList.first(where: { $0.assistantID == feeID }) else {
            throw AssistantToolError.notFound("No fee \(feeID) on this request. Fee ids are in get_request's fees.entries.")
        }
        guard fee.kind == .charged || fee.kind == .estimated else {
            throw AssistantToolError.invalid("Only a charged (or estimated) fee can be marked paid; this one is \(fee.kind.displayName.lowercased()).")
        }
        let outstanding = request.feeSettlement.outstanding
        guard fee.kind == .estimated || outstanding > 0 else {
            throw AssistantToolError.invalid("Nothing is outstanding on this request: its charges are already paid or waived.")
        }
        let amount = fee.kind == .charged ? min(fee.amount, outstanding) : fee.amount
        let note = try arguments.string("note") ?? ""
        let paymentNote = ["Payment for \(fee.note.isEmpty ? "\(fee.kind.displayName.lowercased()) fee" : fee.note)", note].filter { !$0.isEmpty }.joined(separator: ". ")
        let preview = [Change(field: "fees", before: "Outstanding \(Formatters.currencyText(outstanding))", after: "Paid \(Formatters.currencyText(amount))")]
        return AssistantPreparedChange(request: request, summary: "Record a payment of \(Formatters.currencyText(amount)) on “\(request.displayTitle)”", preview: preview) { [self] in
            let payment = workflow.addFee(amount: amount, kind: .paid, note: paymentNote, to: request, context: context)
            return (result(request, ["fee_id": .string(payment.assistantID)]), request)
        }
    }

    // MARK: Deadlines

    func prepareGrantExtension(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let until = try arguments.requiredDate("until")
        if let filed = request.submittedAt, deadlineEngine.calendar.startOfDay(for: until) <= deadlineEngine.calendar.startOfDay(for: filed) {
            throw AssistantToolError.invalid("until must be after the day the request was filed (\(AssistantDates.dayString(filed))).")
        }
        let tiers = lawRegistry.law(id: request.lawID)?.extensionTiers ?? []
        let tier = try arguments.string("tier").map { id in
            guard let tier = tiers.first(where: { $0.id == id }) else {
                throw AssistantToolError.invalid("Unknown extension tier “\(id)” for this law. Tiers: \(tiers.map(\.id).joined(separator: ", ")).")
            }
            return tier
        }
        let notice = try arguments.date("notice_date")
        let note = try arguments.string("note") ?? ""
        let preview = [
            Change(field: "due_date", before: day(request.effectiveDueDate).stringValue ?? "", after: AssistantDates.dayString(until)),
            Change(field: "status", before: statusCatalog.name(for: request.statusKey), after: statusCatalog.name(for: BuiltInStatus.extensionGranted.rawValue)),
        ]
        return AssistantPreparedChange(request: request, summary: "Record an extension to \(AssistantDates.dayString(until)) on “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.grantExtension(request, until: until, tier: tier, noticeOn: notice, note: note, context: context)
            return (result(request, ["notice_was_late": .bool(request.extensionNoticeWasLate)]), request)
        }
    }

    func prepareSetFollowUp(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard arguments.has("date") else { throw AssistantToolError.invalid("date is required: YYYY-MM-DD, or null to clear.") }
        let date = try arguments.date("date")
        let beforeDueReason = try arguments.string("before_due_reason")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // The agency has until the end of the due date: a follow-up on or
        // before it would chase a response that isn't late.
        var isBeforeDue = false
        if let date, let due = request.effectiveDueDate, agendaService.assessment(for: request, asOf: now()).phase != .inactive,
           deadlineEngine.calendar.startOfDay(for: date) <= deadlineEngine.calendar.startOfDay(for: due) {
            isBeforeDue = true
            guard !beforeDueReason.isEmpty else {
                let earliest = deadlineEngine.earliestChaseDate(for: request).map(AssistantDates.dayString) ?? ""
                throw AssistantToolError(
                    code: "before_due_date",
                    message: "The response isn't due until the end of \(AssistantDates.dayString(due)), so a follow-up on \(AssistantDates.dayString(date)) would chase the agency early. The earliest day to chase is \(earliest). For a follow-up that isn't a chase, pass before_due_reason.",
                    details: ["due_date": .string(AssistantDates.dayString(due)), "earliest_chase_date": .string(earliest)]
                )
            }
        }
        let preview = [Change(
            field: "follow_up_date",
            before: day(deadlineEngine.followUpDate(for: request, statusCatalog: statusCatalog)).stringValue ?? "",
            after: date.map(AssistantDates.dayString) ?? "computed"
        )]
        return AssistantPreparedChange(request: request, summary: date == nil ? "Clear the follow-up date on “\(request.displayTitle)”" : "Set a follow-up on “\(request.displayTitle)”", preview: preview) { [self] in
            workflow.setFollowUpOverride(request, to: date, context: context)
            if isBeforeDue {
                workflow.addMilestone(title: "Follow-Up Before the Due Date", detail: beforeDueReason, date: now(), to: request, context: context)
            }
            return (result(request), request)
        }
    }

    // MARK: Notes, files and correspondence

    func prepareAddNote(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let text = try arguments.requiredString("text")
        let preview = [Change(field: "notes", before: "", after: text)]
        return AssistantPreparedChange(request: request, summary: "Add a note to “\(request.displayTitle)”", preview: preview) { [self] in
            let note = workflow.addNote(text, to: request, context: context)
            return (result(request, ["note_id": .string(note.assistantID)]), request)
        }
    }

    /// File contents from `content_base64` or `raw_message`, or read from
    /// `path` (the helper turns paths into contents, since the app's
    /// sandbox can't open files the user didn't choose).
    private func fileContents(_ arguments: AssistantArguments, inline: String, isText: Bool) throws -> (data: Data, name: String) {
        if let encoded = try arguments.string(inline) {
            let data: Data?
            if isText {
                data = Data(encoded.utf8)
            } else {
                data = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters)
            }
            guard let data, !data.isEmpty else { throw AssistantToolError.invalid("\(inline) is empty or isn't valid\(isText ? "" : " base64").") }
            return (data, try arguments.string("file_name") ?? "")
        }
        guard let path = try arguments.string("path") else {
            throw AssistantToolError.invalid("Give path, or \(inline)\(isText ? "" : " with file_name").")
        }
        let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
        guard let data = try? Data(contentsOf: url) else {
            throw AssistantToolError.invalid("Couldn't read \(path). Check that the file exists; if it does, send its contents as \(inline) instead.")
        }
        return (data, url.lastPathComponent)
    }

    func prepareAttachFile(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let upload = try finishedUpload(arguments)
        let file: (data: Data, name: String)? = upload == nil ? try fileContents(arguments, inline: "content_base64", isText: false) : nil
        let rawName = upload?.fileName ?? file?.name ?? ""
        let name = (rawName as NSString).lastPathComponent.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name != ".", name != ".." else {
            throw AssistantToolError.invalid("file_name is required with content_base64, including its extension (\"letter.pdf\").")
        }
        let bytes = upload?.bytes ?? Int64(file?.data.count ?? 0)
        guard bytes <= Int64(Self.maximumFileBytes) else {
            throw AssistantToolError.invalid("The file is \(AssistantUploadStore.text(bytes)); assistants can attach files up to \(AssistantUploadStore.text(Int64(Self.maximumFileBytes))).")
        }
        let sha256 = upload?.sha256 ?? file.map { FileHasher.sha256(of: $0.data) } ?? ""
        let isEmail = (name as NSString).pathExtension.lowercased() == "eml"

        // The same bytes already on this request: nothing to do.
        if let existing = request.attachmentList.first(where: { $0.sha256 == sha256 }) {
            if let id = upload?.id { uploads.cancel(id) }
            return .unchanged(request: request, summary: "“\(name)” is already attached to “\(request.displayTitle)”", result: result(request, [
                "already_attached": true, "attachment_id": .string(existing.assistantID),
                "existing_name": untrusted(existing.fileName), "sha256": .string(sha256),
            ]))
        }
        if let existing = request.emailList.first(where: { $0.sha256 == sha256 }) {
            if let id = upload?.id { uploads.cancel(id) }
            return .unchanged(request: request, summary: "“\(name)” is already filed on “\(request.displayTitle)”", result: result(request, [
                "already_attached": true, "email_id": .string(existing.assistantID), "sha256": .string(sha256),
            ]))
        }
        if isEmail, let data = file?.data ?? upload.flatMap({ try? Data(contentsOf: $0.url, options: .mappedIfSafe) }),
           let existing = existingEmail(matching: EMLParser.parse(data: data), on: request) {
            if let id = upload?.id { uploads.cancel(id) }
            return .unchanged(request: request, summary: "That email is already filed on “\(request.displayTitle)”", result: result(request, [
                "already_attached": true, "email_id": .string(existing.assistantID), "matched_by": "message_id",
            ]))
        }

        let preview = [Change(field: "attachments", before: "", after: "\(name) (\(AssistantUploadStore.text(bytes)))")]
        return AssistantPreparedChange(request: request, summary: "Attach “\(name)” to “\(request.displayTitle)”", preview: preview) { [self] in
            let stored: (any PersistentModel)?
            if let upload {
                let taken = try uploads.take(upload.id)
                stored = await workflow.attachStagedFile(at: taken.url, fileName: name, sha256: taken.sha256, to: request, context: context)
                try? FileManager.default.removeItem(at: taken.url)
            } else if let file {
                let before = Set(request.attachmentList.map(\.persistentModelID)).union(request.emailList.map(\.persistentModelID))
                await workflow.attachData(file.data, fileName: name, to: request, context: context)
                stored = request.attachmentList.first { !before.contains($0.persistentModelID) }
                    ?? request.emailList.first { !before.contains($0.persistentModelID) }
            } else {
                stored = nil
            }
            guard let stored else {
                throw AssistantToolError(code: "failed", message: "Custodian couldn't store the file; the request's timeline says why.")
            }
            let id = (stored as? Attachment)?.assistantID ?? (stored as? EmailMessage)?.assistantID
            return (result(request, [
                "attachment_id": .optional(id),
                "sha256": .string(sha256),
                "bytes": .number(Double(bytes)),
                "stored_as": "a copy inside Custodian (to link a file in place instead, the user drags it onto the request)",
            ]), request)
        }
    }

    /// An email on `request` with the same Message-ID as `parsed`.
    func existingEmail(matching parsed: ParsedEmail, on request: RecordsRequest) -> EmailMessage? {
        guard !parsed.messageID.isEmpty else { return nil }
        return request.emailList.first { $0.messageID.caseInsensitiveCompare(parsed.messageID) == .orderedSame }
    }

    func prepareFileCorrespondence(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let upload = try finishedUpload(arguments)
        let file: (data: Data, name: String)
        if let upload {
            guard let data = try? Data(contentsOf: upload.url, options: .mappedIfSafe) else {
                throw AssistantToolError(code: "failed", message: "Custodian couldn't read the upload.")
            }
            file = (data, upload.fileName)
        } else {
            file = try fileContents(arguments, inline: "raw_message", isText: true)
        }
        guard file.data.count <= Self.maximumFileBytes else {
            throw AssistantToolError.invalid("The message is too large to file.")
        }
        let parsed = EMLParser.parse(data: file.data)
        guard !parsed.from.isEmpty || !parsed.subject.isEmpty || parsed.date != nil else {
            throw AssistantToolError.invalid("That doesn't look like an email: there are no From, Subject or Date headers.")
        }
        let sha256 = upload?.sha256 ?? FileHasher.sha256(of: file.data)
        if let existing = existingEmail(matching: parsed, on: request) ?? request.emailList.first(where: { $0.sha256 == sha256 }) {
            if let id = upload?.id { uploads.cancel(id) }
            return .unchanged(request: request, summary: "That email is already filed on “\(request.displayTitle)”", result: result(request, [
                "already_attached": true, "email_id": .string(existing.assistantID),
                "matched_by": .string(parsed.messageID.isEmpty ? "sha256" : "message_id"),
            ]))
        }
        let fileName: String = {
            if file.name.lowercased().hasSuffix(".eml") { return file.name }
            let base = parsed.subject.isEmpty ? "Message" : parsed.subject
            let safe = String(base.map { "/:\\".contains($0) ? "-" : $0 }.prefix(80))
            return safe + ".eml"
        }()

        // Recording it as a reply, and the agency's number from it.
        let replyKind = try arguments.choice("reply_kind", from: Dictionary(uniqueKeysWithValues: InterimReplyKind.allCases.map { ($0.rawValue, $0) }))
        let confirmation = try arguments.string("confirmation_number")?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let confirmation, confirmation.isEmpty { throw AssistantToolError.invalid("confirmation_number can't be blank; leave it out to keep the one on the request.") }
        let replySummary = try arguments.string("summary") ?? ""
        if replyKind == nil, !replySummary.isEmpty { throw AssistantToolError.invalid("summary goes with reply_kind.") }
        let allowMismatch = try arguments.bool("allow_mismatch") ?? false
        let isOutgoing = !settings.requesterEmail.isEmpty && parsed.from.localizedCaseInsensitiveContains(settings.requesterEmail)
        if isOutgoing, replyKind != nil {
            throw AssistantToolError.invalid("This is a message you sent, not a reply from the agency; file it without reply_kind.")
        }
        if replyKind != nil, request.submittedAt == nil {
            throw AssistantToolError.invalid("The request isn't filed yet, so it has no replies; use set_status submitted with date first.")
        }

        // Does it belong here?
        let text = EMLParser.searchableText(data: file.data)
        let warnings = correspondenceWarnings(parsed: parsed, text: text, isOutgoing: isOutgoing, on: request, scope: scope)
        if !warnings.isEmpty, !allowMismatch, replyKind != nil || confirmation != nil {
            throw AssistantToolError(
                code: "possible_misfile",
                message: "This email may not belong on “\(request.displayTitle)” (see warnings), so its reply and confirmation number weren't recorded and nothing was filed. Check which request it answers. To file and record it here anyway, call again with allow_mismatch: true.",
                details: ["warnings": .array(warnings)]
            )
        }
        let belongs = warnings.isEmpty || allowMismatch

        var preview = [Change(field: "emails", before: "", after: "\(parsed.subject.isEmpty ? "(No Subject)" : parsed.subject) from \(parsed.from)")]
        if let replyKind {
            preview.append(Change(field: "reply", before: "", after: replyKind.displayName))
            if replyKind == .acknowledgement, request.statusKey == BuiltInStatus.submitted.rawValue {
                preview.append(Change(field: "status", before: statusCatalog.name(for: request.statusKey), after: statusCatalog.name(for: BuiltInStatus.acknowledged.rawValue)))
            }
        }
        if let confirmation, confirmation != request.confirmationNumber {
            preview.append(Change(field: "confirmation_number", before: request.confirmationNumber, after: confirmation))
        }
        return AssistantPreparedChange(request: request, summary: "File the email “\(parsed.subject)” on “\(request.displayTitle)”", preview: preview) { [self] in
            guard let message = await workflow.linkEmail(data: file.data, fileName: fileName, to: request, countsAsReply: belongs, context: context) else {
                throw AssistantToolError(code: "failed", message: "Custodian couldn't store the message; the request's timeline says why.")
            }
            if let id = upload?.id { uploads.cancel(id) }
            if let replyKind {
                let sent = parsed.date.map { min($0, now()) } ?? now()
                workflow.recordReply(request, kind: replyKind, on: sent, summary: replySummary, confirmationNumber: confirmation ?? "", context: context)
            } else if let confirmation, confirmation != request.confirmationNumber {
                let previous = request.confirmationNumber
                workflow.editDetails(of: request, context: context) { $0.confirmationNumber = confirmation }
                workflow.addMilestone(
                    title: "Confirmation Number Recorded",
                    detail: "\(confirmation)" + (previous.isEmpty ? "" : " (was \(previous))") + ", from “\(parsed.subject.isEmpty ? fileName : parsed.subject)”.",
                    date: now(), to: request, context: context
                )
            }
            // The message's file was stored: like any file step, the undo history ends.
            context.clearUndoHistory()
            var extra: [String: JSONValue] = [
                "email_id": .string(message.assistantID),
                "direction": .string(message.directionRaw),
                "last_reply_date": day(request.lastReplyAt),
                "counted_as_reply": .bool(belongs && message.direction == .incoming),
            ]
            if !warnings.isEmpty { extra["warnings"] = .array(warnings) }
            return (result(request, extra), request)
        }
    }

    /// Reasons an email may not belong on `request`: its sender (or, for
    /// mail the requester sent, its recipient) matches nothing the request
    /// knows, or it names the confirmation number of another request and
    /// not this one's. Empty when it looks right or there is nothing to
    /// compare with.
    func correspondenceWarnings(parsed: ParsedEmail, text: String, isOutgoing: Bool, on request: RecordsRequest, scope: AssistantScope) -> [JSONValue] {
        var warnings: [JSONValue] = []
        let agency = request.agency
        var agencyText = [request.recipient, request.referenceURLString]
        if let agency {
            agencyText += [agency.email, agency.website, agency.portalURL, agency.appealOfficeContact]
            agencyText += (agency.contacts ?? []).map(\.email)
        }
        let facts = CorrespondenceMatch.RequestFacts(
            agencyText: agencyText,
            threadParticipants: request.emailList.flatMap { [$0.sender, $0.recipients] },
            threadMessageIDs: request.emailList.map(\.messageID),
            confirmationNumber: request.confirmationNumber,
            referenceNumber: request.registerID,
            requesterEmail: settings.requesterEmail
        )
        let message = CorrespondenceMatch.Message(
            from: parsed.from, to: parsed.to, isOutgoing: isOutgoing,
            inReplyTo: parsed.inReplyTo, references: parsed.references, text: text
        )
        if case .mismatch(let counterparty, let known) = CorrespondenceMatch.verdict(for: message, on: facts) {
            // Requests whose agency or thread the counterparty does match.
            let candidates = scope.requests(allRequests()).filter { other in
                guard other.uid != request.uid, let otherAgency = other.agency else { return false }
                let otherFacts = CorrespondenceMatch.RequestFacts(
                    agencyText: [other.recipient, otherAgency.email, otherAgency.website, otherAgency.portalURL],
                    requesterEmail: settings.requesterEmail
                )
                if case .matches = CorrespondenceMatch.verdict(for: message, on: otherFacts) { return true }
                return false
            }
            warnings.append([
                "code": "agency_mismatch",
                "message": .string("\(isOutgoing ? "It was sent to" : "It is from") \(counterparty), which matches neither \(agency?.displayName ?? "the request's agency") nor anyone on the mail already filed on this request. Check that it belongs here."),
                "counterparty": .string(counterparty),
                "known": .array(known.map(JSONValue.string)),
                "requests_that_match": .array(candidates.prefix(10).map(requestSummary)),
            ])
        }
        // Another request's number, and not this one's.
        let ownNumbers = [request.confirmationNumber, request.registerID]
        if !ownNumbers.contains(where: { CorrespondenceMatch.mentions($0, in: text) }) {
            let named = scope.requests(allRequests()).filter { other in
                other.uid != request.uid && other.confirmationNumber != request.confirmationNumber
                    && CorrespondenceMatch.mentions(other.confirmationNumber, in: text)
            }
            if !named.isEmpty {
                warnings.append([
                    "code": "other_request_number",
                    "message": .string("It names \(named.map(\.confirmationNumber).joined(separator: ", ")), the confirmation number of \(named.count == 1 ? "another request" : "other requests"), and not this request's. Check that it belongs here."),
                    "requests_named": .array(named.prefix(10).map(requestSummary)),
                ])
            }
        }
        return warnings
    }

    // MARK: Workspace and archive

    func prepareMove(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        guard arguments.has("workspace") else { throw AssistantToolError.invalid("workspace is required (a workspace id or name, or null for none).") }
        let workspace = try arguments.string("workspace").map { try resolveWorkspace($0, scope) }
        if workspace == nil, !scope.allowsNoWorkspace {
            throw AssistantToolError.outOfScope("Assistants may only use the workspaces the user allowed; moving the request out of them isn't allowed.")
        }
        guard workspace?.persistentModelID != request.workspace?.persistentModelID else {
            throw AssistantToolError.invalid("The request is already in \(workspace?.displayName ?? "no workspace").")
        }
        let preview = [Change(field: "workspace", before: request.workspace?.displayName ?? "No Workspace", after: workspace?.displayName ?? "No Workspace")]
        return AssistantPreparedChange(request: request, summary: "Move “\(request.displayTitle)” to \(workspace?.displayName ?? "No Workspace")", preview: preview) { [self] in
            workflow.move(request, to: workspace, context: context)
            return (result(request), request)
        }
    }

    func prepareArchive(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let request = try requiredRequest(arguments, scope)
        let unarchive = try arguments.bool("unarchive") ?? false
        guard request.isArchived == unarchive else {
            throw AssistantToolError.invalid(unarchive ? "The request isn't archived." : "The request is already archived.")
        }
        let preview = [Change(field: "archived", before: unarchive ? "yes" : "no", after: unarchive ? "no" : "yes")]
        return AssistantPreparedChange(request: request, summary: "\(unarchive ? "Unarchive" : "Archive") “\(request.displayTitle)”", preview: preview) { [self] in
            if unarchive {
                workflow.unarchive([request], context: context)
            } else {
                workflow.archive([request], on: now(), context: context)
            }
            return (result(request), request)
        }
    }
}
