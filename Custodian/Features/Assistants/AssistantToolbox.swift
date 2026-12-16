//
//  AssistantToolbox.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What AI assistants can do in Custodian: the tools behind Settings →
//  Assistants. Like a screen, it only reads the library and calls the
//  services (`RequestWorkflowService` for every change, the deadline
//  agenda and dashboard metrics for every figure), so an assistant sees
//  the same numbers as the Dashboard and its changes leave the same
//  timeline entries as the user's own. `AssistantHub` decides whether a
//  call may run at all; this decides what it means.
//

import Foundation
import SwiftData

@MainActor
final class CustodianAssistantToolbox: AssistantToolbox {
    let context: ModelContext
    let workflow: RequestWorkflowService
    let agendaService: DeadlineAgendaService
    let statusCatalog: StatusCatalog
    let lawRegistry: LawRegistry
    let deadlineEngine: DeadlineEngine
    let settings: AppSettings
    let importEngine: ImportEngine
    let generator: RequestGeneratorService
    let reporting: ReportingService
    let redactions: RedactionCheckService
    let integrity: IntegrityService
    let batches: RequestBatchService
    /// The moment "now" is; fixed in tests.
    var now: () -> Date = { .now }

    /// Files assistants hand over in pieces (begin_upload …).
    let uploads: AssistantUploadStore

    /// The most bytes a file handed over by an assistant may have: 200 MB.
    /// (The app itself takes files of any size.)
    static let maximumFileBytes = Int(AssistantUploadStore.maximumFileBytes)

    init(environment: AppEnvironment) {
        context = environment.modelContainer.mainContext
        workflow = environment.workflow
        agendaService = environment.agenda
        statusCatalog = environment.statusCatalog
        lawRegistry = environment.lawRegistry
        deadlineEngine = environment.deadlineEngine
        settings = environment.settings
        importEngine = environment.importEngine
        generator = environment.generator
        reporting = environment.reporting
        redactions = environment.redactions
        integrity = environment.integrity
        batches = environment.batches
        uploads = AssistantUploadStore()
    }

    // MARK: Dispatch

    func kind(ofTool name: String) -> AssistantToolKind? {
        AssistantToolCatalog.tool(named: name)?.kind
    }

    var toolDefinitions: [JSONValue] {
        AssistantToolCatalog.tools.map(\.definition)
    }

    func read(_ name: String, arguments json: JSONValue, policy: AssistantAccessPolicy) async throws -> AssistantReadOutcome {
        let arguments = try checkedArguments(name, json)
        let scope = AssistantScope(policy: policy)
        switch name {
        case "list_workspaces": return listWorkspaces(scope)
        case "search_requests": return try searchRequests(arguments, scope)
        case "get_request": return try getRequest(arguments, scope)
        case "get_dashboard": return getDashboard(arguments, scope)
        case "list_deadlines": return try listDeadlines(arguments, scope)
        case "list_agencies": return try listAgencies(arguments, scope)
        case "get_agency": return try getAgency(arguments, scope)
        case "list_contacts": return try listContacts(arguments, scope)
        case "get_attachment": return try getAttachment(arguments, scope)
        case "find_duplicates": return try findDuplicates(arguments, scope)
        case "plan_import": return try await planImport(arguments, scope)
        case "get_settings": return getSettings()
        case "list_statuses": return listStatuses()
        case "list_templates": return try listTemplates(arguments)
        case "generate_letter": return try generateLetter(arguments, scope)
        case "list_forms": return listForms()
        case "list_batches": return listBatches(scope)
        case "get_batch": return try getBatch(arguments, scope)
        case "list_documents": return try listDocuments(arguments, scope)
        case "check_redactions": return try await checkRedactions(arguments, scope)
        case "verify_integrity": return try await verifyIntegrity(arguments, scope)
        case "export_requests": return try exportRequests(arguments, scope)
        case "list_reports": return listReports()
        case "run_report": return try runReport(arguments, scope)
        case "get_statistics": return try getStatistics(arguments, scope)
        default: throw AssistantToolError.notFound("No read tool named \(name).")
        }
    }

    func prepareChange(_ name: String, arguments json: JSONValue, policy: AssistantAccessPolicy) throws -> AssistantPreparedChange {
        let arguments = try checkedArguments(name, json)
        let scope = AssistantScope(policy: policy)
        switch name {
        case "create_request": return try prepareCreateRequest(arguments, scope)
        case "update_request": return try prepareUpdateRequest(arguments, scope)
        case "set_status": return try prepareSetStatus(arguments, scope)
        case "record_response": return try prepareRecordResponse(arguments, scope)
        case "add_milestone": return try prepareAddMilestone(arguments, scope)
        case "add_fee": return try prepareAddFee(arguments, scope)
        case "mark_fee_paid": return try prepareMarkFeePaid(arguments, scope)
        case "grant_extension": return try prepareGrantExtension(arguments, scope)
        case "set_follow_up": return try prepareSetFollowUp(arguments, scope)
        case "add_note": return try prepareAddNote(arguments, scope)
        case "attach_file": return try prepareAttachFile(arguments, scope)
        case "file_correspondence": return try prepareFileCorrespondence(arguments, scope)
        case "move_to_workspace": return try prepareMove(arguments, scope)
        case "archive_request": return try prepareArchive(arguments, scope)
        case "import_requests": return try prepareImportRequests(arguments, scope)
        case "bulk_attach": return try prepareBulkAttach(arguments, scope)
        case "update_settings": return try prepareUpdateSettings(arguments, scope)
        case "recompute_email_direction": return try prepareRecomputeEmailDirection(arguments, scope)
        case "save_report": return try prepareSaveReport(arguments, scope)
        case "remove_report": return try prepareRemoveReport(arguments, scope)
        case "remove_attachment": return try prepareRemoveAttachment(arguments, scope)
        case "remove_email": return try prepareRemoveEmail(arguments, scope)
        case "remove_note": return try prepareRemoveNote(arguments, scope)
        case "remove_fee": return try prepareRemoveFee(arguments, scope)
        case "remove_timeline_event": return try prepareRemoveEvent(arguments, scope)
        case "rename_attachment": return try prepareRenameAttachment(arguments, scope)
        case "move_attachment": return try prepareMoveAttachment(arguments, scope)
        case "record_reply": return try prepareRecordReply(arguments, scope)
        case "record_tolling": return try prepareRecordTolling(arguments, scope)
        case "pause_clock": return try preparePauseClock(arguments, scope)
        case "resume_clock": return try prepareResumeClock(arguments, scope)
        case "add_appeal": return try prepareAddAppeal(arguments, scope)
        case "update_appeal": return try prepareUpdateAppeal(arguments, scope)
        case "remove_appeal": return try prepareRemoveAppeal(arguments, scope)
        case "add_exemption": return try prepareAddExemption(arguments, scope)
        case "update_exemption": return try prepareUpdateExemption(arguments, scope)
        case "remove_exemption": return try prepareRemoveExemption(arguments, scope)
        case "duplicate_request": return try prepareDuplicateRequest(arguments, scope)
        case "create_agency": return try prepareCreateAgency(arguments, scope)
        case "update_agency": return try prepareUpdateAgency(arguments, scope)
        case "remove_agency": return try prepareRemoveAgency(arguments, scope)
        case "create_contact": return try prepareCreateContact(arguments, scope)
        case "update_contact": return try prepareUpdateContact(arguments, scope)
        case "remove_contact": return try prepareRemoveContact(arguments, scope)
        case "create_workspace": return try prepareCreateWorkspace(arguments, scope)
        case "update_workspace": return try prepareUpdateWorkspace(arguments, scope)
        case "create_status": return try prepareCreateStatus(arguments, scope)
        case "update_status": return try prepareUpdateStatus(arguments, scope)
        case "remove_status": return try prepareRemoveStatus(arguments, scope)
        case "create_template": return try prepareCreateTemplate(arguments, scope)
        case "update_template": return try prepareUpdateTemplate(arguments, scope)
        case "remove_template": return try prepareRemoveTemplate(arguments, scope)
        case "link_requests": return try prepareLinkRequests(arguments, scope)
        case "unlink_requests": return try prepareUnlinkRequests(arguments, scope)
        case "record_release": return try prepareRecordRelease(arguments, scope)
        case "update_release": return try prepareUpdateRelease(arguments, scope)
        case "remove_release": return try prepareRemoveRelease(arguments, scope)
        case "log_contact": return try prepareLogContact(arguments, scope)
        case "log_follow_up": return try prepareLogFollowUp(arguments, scope)
        case "add_to_batch": return try prepareAddToBatch(arguments, scope)
        case "remove_from_batch": return try prepareRemoveFromBatch(arguments, scope)
        case "add_form": return try prepareAddForm(arguments, scope)
        case "update_form": return try prepareUpdateForm(arguments, scope)
        case "remove_form": return try prepareRemoveForm(arguments, scope)
        case "file_document": return try prepareFileDocument(arguments, scope)
        case "rerun_text_recognition": return try prepareRerunTextRecognition(arguments, scope)
        case "unpack_portfolio": return try prepareUnpackPortfolio(arguments, scope)
        default: throw AssistantToolError.notFound("No change tool named \(name).")
        }
    }

    /// The tool's arguments, refusing any it doesn't define.
    private func checkedArguments(_ name: String, _ json: JSONValue) throws -> AssistantArguments {
        guard json.objectValue != nil else { throw AssistantToolError.invalid("Arguments must be an object.") }
        let arguments = AssistantArguments(json)
        if let tool = AssistantToolCatalog.tool(named: name) {
            try arguments.rejectUnknown(allowed: tool.argumentNames)
        }
        return arguments
    }

    // MARK: Lookups

    func allRequests() -> [RecordsRequest] {
        (try? context.fetch(FetchDescriptor<RecordsRequest>())) ?? []
    }

    func request(withID id: UUID) -> RecordsRequest? {
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.uid == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    /// Finds a request by its id, reference number ("R-042") or confirmation
    /// number, within the assistant's scope.
    func resolveRequest(_ reference: String, _ scope: AssistantScope) throws -> RecordsRequest {
        let reference = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reference.isEmpty else { throw AssistantToolError.invalid("request is required: an id, an reference number or a confirmation number.") }
        var found: RecordsRequest?
        if let uid = UUID(uuidString: reference) {
            found = request(withID: uid)
        }
        if found == nil {
            let requests = allRequests()
            found = requests.first { $0.registerID.caseInsensitiveCompare(reference) == .orderedSame }
            if found == nil {
                let matches = requests.filter { !$0.confirmationNumber.isEmpty && $0.confirmationNumber.caseInsensitiveCompare(reference) == .orderedSame }
                if matches.count > 1 {
                    throw AssistantToolError.invalid("\(matches.count) requests share confirmation number \(reference); use the request id instead.",
                                                     details: .array(matches.map { .string($0.uid.uuidString) }))
                }
                found = matches.first
            }
        }
        guard let request = found, scope.allows(request) else {
            throw AssistantToolError.notFound("No request matches “\(reference)” (or it's in a workspace assistants can't use). Use search_requests to find it.")
        }
        return request
    }

    func requiredRequest(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> RecordsRequest {
        try resolveRequest(try arguments.requiredString("request"), scope)
    }

    func workspaces() -> [Workspace] {
        (try? context.fetch(FetchDescriptor<Workspace>(sortBy: [SortDescriptor(\.sortOrder), SortDescriptor(\.name)]))) ?? []
    }

    /// A workspace by id or exact name (ignoring case), within scope.
    func resolveWorkspace(_ reference: String, _ scope: AssistantScope) throws -> Workspace {
        let all = workspaces()
        let match = all.first { $0.assistantID == reference }
            ?? all.first { $0.name.caseInsensitiveCompare(reference) == .orderedSame }
        guard let workspace = match else {
            throw AssistantToolError.notFound("No workspace “\(reference)”. Workspaces: \(all.filter { scope.allows($0) }.map(\.displayName).joined(separator: ", ")).")
        }
        guard scope.allows(workspace) else {
            throw AssistantToolError.outOfScope("Assistants aren't allowed to use the workspace “\(workspace.displayName)”.")
        }
        return workspace
    }

    func agencies() -> [Agency] {
        (try? context.fetch(FetchDescriptor<Agency>(sortBy: [SortDescriptor(\.name)]))) ?? []
    }

    func resolveAgency(_ reference: String) throws -> Agency {
        let all = agencies()
        if let match = all.first(where: { $0.assistantID == reference })
            ?? all.first(where: { $0.name.caseInsensitiveCompare(reference) == .orderedSame }) {
            return match
        }
        let near = all.filter { $0.name.localizedCaseInsensitiveContains(reference) }.prefix(5).map(\.displayName)
        throw AssistantToolError.notFound(
            "No agency “\(reference)”." + (near.isEmpty ? " Use list_agencies to find it." : " Did you mean: \(near.joined(separator: "; "))?")
        )
    }

    func statusKey(for reference: String) throws -> String {
        let trimmed = reference.trimmingCharacters(in: .whitespaces)
        if statusCatalog.definition(for: trimmed) != nil || BuiltInStatus(rawValue: trimmed) != nil {
            return trimmed
        }
        if let byName = statusCatalog.definitions.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return byName.key
        }
        let keys = statusCatalog.definitions.map(\.key)
        throw AssistantToolError.invalid("Unknown status “\(reference)”. Statuses: \((keys.isEmpty ? BuiltInStatus.allCases.map(\.rawValue) : keys).joined(separator: ", ")).")
    }

    func lawID(for reference: String) throws -> String {
        if lawRegistry.law(id: reference) != nil { return reference }
        // No statute: an enquiry to an archive, a company, a foreign body.
        let lowered = reference.trimmingCharacters(in: .whitespaces).lowercased()
        if [LawRegistry.otherLawID, "none", "no statute", LawRegistry.otherLawName.lowercased()].contains(lowered) {
            return LawRegistry.otherLawID
        }
        if let law = lawRegistry.all.first(where: { $0.displayName.caseInsensitiveCompare(reference) == .orderedSame }) {
            return law.id
        }
        throw AssistantToolError.invalid("Unknown law “\(reference)”. Laws: \(lawRegistry.all.map(\.id).joined(separator: ", ")), or other for a request no statute governs.")
    }
}

/// Which workspaces an assistant may see and change.
struct AssistantScope {
    let policy: AssistantAccessPolicy

    func allows(_ request: RecordsRequest) -> Bool {
        policy.allowsWorkspace(id: request.workspace?.assistantID)
    }

    func allows(_ workspace: Workspace) -> Bool {
        policy.allowsWorkspace(id: workspace.assistantID)
    }

    /// Whether requests with no workspace are in scope.
    var allowsNoWorkspace: Bool { policy.allowsWorkspace(id: nil) }

    func requests(_ requests: [RecordsRequest]) -> [RecordsRequest] {
        guard policy.allowedWorkspaceIDs != nil else { return requests }
        return requests.filter(allows)
    }
}

// MARK: - Settings (undo support)

extension CustodianAssistantToolbox {
    func settingValue(_ name: String) -> String? {
        if name == AssistantToolCatalog.savedReportsSetting { return settings.savedReportsJSON }
        return AssistantSettingField.field(named: name)?.read(settings)
    }

    func restoreSetting(_ name: String, to value: String) throws {
        if name == AssistantToolCatalog.savedReportsSetting {
            settings.savedReportsJSON = value
            return
        }
        guard let field = AssistantSettingField.field(named: name) else {
            throw AssistantToolError.notFound("No setting named \(name).")
        }
        try field.write(settings, value)
    }
}
