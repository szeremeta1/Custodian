//
//  AssistantLibraryTools.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The library beyond single requests: agencies, contacts, workspaces,
//  statuses, letter templates, blank forms, the Documents inbox and
//  exports. These are what the Agencies, Contacts, Templates, Forms and
//  Documents sections and the status editor in Settings let a person do.
//  Changes here touch the whole library, so they need access to every
//  workspace, and each is undoable from the Activity log.
//

import Foundation
import SwiftData
import UniformTypeIdentifiers

extension AssistantToolCatalog {
    static let agencyFields: [(name: String, schema: JSONValue)] = [
        ("name", string("The agency's name.")),
        ("municipality", string("Its municipality.")),
        ("county", string("Its county.")),
        ("parent_organization", string("The government it belongs to.")),
        ("custodian_name", string("The records custodian or FOIA officer.")),
        ("email", string("Where requests go by email.")),
        ("phone", string("Phone.")),
        ("fax", string("Fax.")),
        ("website", string("Website.")),
        ("portal_url", string("The request portal's address.")),
        ("mailing_address", string("Mailing address.")),
        ("appeal_office_contact", string("Who handles appeals.")),
        ("default_law", string("The law its requests use (us-nj-opra, us-federal-foia, …).")),
        ("preferred_submission_method", enumeration(submissionMethods, "How it prefers requests.")),
        ("notes", string("Notes.")),
        ("closed_days", string("Days this agency's offices are closed beyond its law's holiday calendar, one per line: YYYY-MM-DD, then an optional name (\"2026-11-27 Day after Thanksgiving\"). The complete list; \"\" for none. They are left out of the business days of its requests, and the statutory due date of each open request is worked out again.")),
    ]

    static let contactFields: [(name: String, schema: JSONValue)] = [
        ("name", string("The person's name.")),
        ("role", string("Their role (records custodian, clerk, attorney…).")),
        ("organization", string("Where they work.")),
        ("email", string("Email.")),
        ("phone", string("Phone.")),
        ("notes", string("Notes.")),
        ("agency", stringOrNull("The agency they're at (id or name), or null.")),
        ("workspace", stringOrNull("A workspace they belong to (id or name), or null.")),
    ]

    static let libraryTools: [AssistantTool] = [
        AssistantTool(name: "create_agency", title: "Add an agency",
                      description: "Adds an agency, as New Agency (or Add Federal Agencies) in Agencies does. Refused when one with the same name exists.",
                      kind: .write, properties: agencyFields, required: ["name"]),
        AssistantTool(name: "update_agency", title: "Edit an agency",
                      description: "Changes an agency's details: only the fields you pass. Requests already filed keep the venue details they were filed with.",
                      kind: .write, properties: [("agency", string("The agency's id or exact name."))] + agencyFields, required: ["agency"]),
        AssistantTool(name: "remove_agency", title: "Remove an agency",
                      description: "Removes an agency with no requests (move or remove its requests first). Undo brings it back.",
                      kind: .write, properties: [("agency", string("The agency's id or exact name."))], required: ["agency"], destructive: true),
        AssistantTool(name: "create_contact", title: "Add a contact",
                      description: "Adds a contact, as Contacts → New Contact does.",
                      kind: .write, properties: contactFields, required: ["name"]),
        AssistantTool(name: "update_contact", title: "Edit a contact",
                      description: "Changes a contact's details: only the fields you pass.",
                      kind: .write, properties: [("contact", string("The contact's id from list_contacts."))] + contactFields, required: ["contact"]),
        AssistantTool(name: "remove_contact", title: "Remove a contact",
                      description: "Removes a contact. Undo brings it back.",
                      kind: .write, properties: [("contact", string("The contact's id from list_contacts."))], required: ["contact"], destructive: true),
        AssistantTool(name: "create_workspace", title: "Add a workspace",
                      description: "Adds a workspace (a case or project that groups requests), as File → New Workspace does.",
                      kind: .write,
                      properties: [("name", string("Its name.")), ("summary", string("What it's for.")),
                                   ("default_law", string("The law its new requests use.")), ("icon", string("An SF Symbol name, e.g. folder.")),
                                   ("color", string("A color as #RRGGBB."))],
                      required: ["name"]),
        AssistantTool(name: "update_workspace", title: "Edit a workspace",
                      description: "Changes a workspace's name, summary, default law, icon or color, or archives it (archived: true) or brings it back. Deleting a workspace (and its requests) is the user's alone.",
                      kind: .write,
                      properties: [("workspace", string("The workspace's id or name.")), ("name", string("Its name.")), ("summary", string("What it's for.")),
                                   ("default_law", string("The law its new requests use.")), ("icon", string("An SF Symbol name.")),
                                   ("color", string("A color as #RRGGBB.")), ("archived", ["type": "boolean", "description": "Archive or unarchive it."])],
                      required: ["workspace"]),
        AssistantTool(name: "list_statuses", title: "List statuses",
                      description: "Every status a request can have (built in and the user's own), with key, name, whether it counts as open and whether a response deadline runs in it.",
                      kind: .read, properties: [], required: []),
        AssistantTool(name: "create_status", title: "Add a status",
                      description: "Adds a status of the user's own, as Settings → Requests → Edit Statuses… → Add does.",
                      kind: .write,
                      properties: [("name", string("Its name.")),
                                   ("open", ["type": "boolean", "description": "Whether requests in it count as open (default true)."]),
                                   ("deadline_applies", ["type": "boolean", "description": "Whether the response deadline runs in it (default false)."])],
                      required: ["name"]),
        AssistantTool(name: "update_status", title: "Edit a status",
                      description: "Renames a status or changes whether it counts as open or runs the deadline. Built-in statuses can only be renamed.",
                      kind: .write,
                      properties: [("status", string("The status key.")), ("name", string("Its new name.")),
                                   ("open", ["type": "boolean", "description": "Counts as open."]),
                                   ("deadline_applies", ["type": "boolean", "description": "The response deadline runs in it."])],
                      required: ["status"]),
        AssistantTool(name: "remove_status", title: "Remove a status",
                      description: "Removes a status of the user's own that no request uses (set those requests' status first). Built-in statuses stay. Undo brings it back.",
                      kind: .write, properties: [("status", string("The status key."))], required: ["status"], destructive: true),
        AssistantTool(name: "list_templates", title: "List letter templates",
                      description: "The letter templates (request letters, follow-ups, appeals, certifications) with ids, kind, law and, with include_body, their text and {{placeholders}}.",
                      kind: .read, properties: [("include_body", ["type": "boolean", "description": "Include each template's text."])], required: []),
        AssistantTool(name: "create_template", title: "Add a letter template",
                      description: "Adds a letter template. Placeholders like {{agency_name}} and {{request_text}} are filled in by generate_letter (list_templates shows the built-in ones).",
                      kind: .write,
                      properties: [("name", string("Its name.")), ("summary", string("What it's for.")),
                                   ("kind", enumeration(TemplateKind.allCases.map(\.rawValue), "What kind of letter.")),
                                   ("body", string("The letter, with {{placeholders}}.")), ("law", string("The law it's for, or any-law for a letter that works under every law.")),
                                   ("agency", stringOrNull("An agency it's tailored to, or null."))],
                      required: ["name", "body"]),
        AssistantTool(name: "update_template", title: "Edit a letter template",
                      description: "Changes a letter template's name, summary, kind, text, law or agency. A built-in template can be edited like any other.",
                      kind: .write,
                      properties: [("template", string("The template's id from list_templates.")), ("name", string("Its name.")), ("summary", string("What it's for.")),
                                   ("kind", enumeration(TemplateKind.allCases.map(\.rawValue), "What kind of letter.")),
                                   ("body", string("The letter, with {{placeholders}}.")), ("law", string("The law it's for, or any-law for a letter that works under every law.")),
                                   ("agency", stringOrNull("An agency it's tailored to, or null."))],
                      required: ["template"]),
        AssistantTool(name: "remove_template", title: "Remove a letter template",
                      description: "Removes a letter template of the user's own. Undo brings it back.",
                      kind: .write, properties: [("template", string("The template's id."))], required: ["template"], destructive: true),
        AssistantTool(name: "generate_letter", title: "Generate a letter",
                      description: "Fills a letter template in for a request, as Generate Letter does: the text, ready to send, with any placeholders it couldn't fill. Nothing is saved or sent.",
                      kind: .read,
                      properties: [requestArgument, ("template", string("The template's id (default: the request letter for the request's law).")),
                                   ("values", ["type": "object", "additionalProperties": ["type": "string"], "description": "Placeholder values to use instead, e.g. {\"expedited_justification\": \"…\"}."])],
                      required: ["request"]),
        AssistantTool(name: "list_forms", title: "List blank forms",
                      description: "The blank forms kept on agencies' pages (official request forms, certifications), with ids and the agency each belongs to. A form with no agency is waiting in Agencies to be given one.",
                      kind: .read, properties: [], required: []),
        AssistantTool(name: "add_form", title: "Add a blank form",
                      description: "Adds a blank form to an agency's page from a finished upload (begin_upload … finish_upload). Pass agency: a form without one waits in Agencies until the user gives it one.",
                      kind: .write,
                      properties: [("upload_id", string("The finished upload of the form.")), ("name", string("Its name (default: the file's).")),
                                   ("summary", string("What it's for.")), ("agency", stringOrNull("The agency it's for, or null."))],
                      required: ["upload_id"]),
        AssistantTool(name: "update_form", title: "Edit a blank form",
                      description: "Renames a blank form, changes its summary, or moves it to another agency's page (null leaves it with no agency).",
                      kind: .write,
                      properties: [("form", string("The form's id from list_forms.")), ("name", string("Its name.")), ("summary", string("What it's for.")),
                                   ("agency", stringOrNull("The agency it belongs to, or null."))],
                      required: ["form"]),
        AssistantTool(name: "remove_form", title: "Remove a blank form",
                      description: "Removes a blank form; its file is kept aside so Undo brings it back.",
                      kind: .write, properties: [("form", string("The form's id from list_forms."))], required: ["form"], destructive: true),
        AssistantTool(name: "list_documents", title: "List documents to review",
                      description: "Documents in the Inbox (imported but not filed on any request) and those marked Needs Review, with ids, why Custodian placed them where it did, and their SHA-256." + untrustedNote,
                      kind: .read,
                      properties: [("filter", enumeration(["inbox", "needs-review", "all"], "Which documents (default all)."))],
                      required: []),
        AssistantTool(name: "file_document", title: "File a document",
                      description: "Files a document from the Inbox or review tray on a request, moves it back to the Inbox (request null), or, with confirm: true, confirms where an import put it, as the Documents section does. An .eml file filed on a request becomes correspondence.",
                      kind: .write,
                      properties: [("attachment", string("The document's id from list_documents or get_request.")),
                                   ("request", stringOrNull("The request to file it on (id, reference number or confirmation number), or null for the Inbox.")),
                                   ("confirm", ["type": "boolean", "description": "true: keep it where it is and clear Needs Review."])],
                      required: ["attachment"]),
        AssistantTool(name: "rerun_text_recognition", title: "Re-run text recognition",
                      description: "Reads a document's text again (OCR or its text layer), as Re-run Text Recognition does. The text appears in get_attachment when it's done.",
                      kind: .write, properties: [("attachment", string("The document's id."))], required: ["attachment"]),
        AssistantTool(name: "check_redactions", title: "Check a PDF's redactions",
                      description: "Whether a PDF's redactions left the text in the file (a box or highlight drawn over words that can still be selected and copied), as the Hidden Text flag in Documents shows. Returns pages and counts, never the covered text, and never changes the file. Text hidden under pasted images or irregular shapes isn't detected, so \"clean\" means nothing was found, not that the PDF is proven safe.",
                      kind: .read,
                      properties: [("attachment", string("The PDF's id from list_documents or get_request.")),
                                   ("again", ["type": "boolean", "description": "true: look again even if it was already checked."])],
                      required: ["attachment"]),
        AssistantTool(name: "verify_integrity", title: "Verify a request's files and timeline",
                      description: "Compares every document and saved message on a request with the SHA-256 fingerprint taken when it was filed, and every timeline entry with its seal, as Request → Verify Integrity does. Says which files changed or are missing, which timeline entries were altered or removed, and gives the timeline's newest seal. Never changes, repairs or removes anything.",
                      kind: .read,
                      properties: [("request", string("The request (id, reference number or confirmation number)."))],
                      required: ["request"]),
        AssistantTool(name: "unpack_portfolio", title: "Unpack a PDF portfolio",
                      description: "Turns an Acrobat PDF portfolio into a PDF of the documents inside, as Documents → Unpack does. The original portfolio is kept beside it. This rewrites a file, so it can't be undone from the Activity log.",
                      kind: .write, properties: [("attachment", string("The portfolio's id."))], required: ["attachment"]),
        AssistantTool(name: "export_requests", title: "Export requests",
                      description: "The requests as File → Export Requests… writes them: CSV or JSON text, returned here rather than saved." + untrustedNote,
                      kind: .read,
                      properties: [("format", enumeration(ExportFormat.allCases.map(\.rawValue), "csv or json (default csv).")),
                                   ("workspace", string("Only this workspace (id or name).")),
                                   ("open_only", ["type": "boolean", "description": "Only open requests."]),
                                   ("include_archived", ["type": "boolean", "description": "Include archived requests."])],
                      required: []),
    ]
}

extension CustodianAssistantToolbox {
    private typealias Change = AssistantChange

    private func requireLibrary(_ scope: AssistantScope, _ what: String) throws {
        guard scope.policy.allowedWorkspaceIDs == nil else {
            throw AssistantToolError.outOfScope("\(what) needs access to every workspace, because it applies to the whole library. Ask the user to allow all workspaces in Settings → Assistants.")
        }
    }

    private func fetchAll<Model: PersistentModel>(_ type: Model.Type) -> [Model] {
        (try? context.fetch(FetchDescriptor<Model>())) ?? []
    }

    /// Text fields from `arguments`, for records edited by name.
    private func edits<Model>(_ arguments: AssistantArguments, _ fields: [(String, ReferenceWritableKeyPath<Model, String>)], on model: Model?) throws
        -> [(path: ReferenceWritableKeyPath<Model, String>, name: String, value: String)] {
        var found: [(path: ReferenceWritableKeyPath<Model, String>, name: String, value: String)] = []
        for (name, path) in fields where arguments.has(name) {
            let value = try arguments.string(name) ?? ""
            if let model, model[keyPath: path] == value { continue }
            found.append((path: path, name: name, value: value))
        }
        return found
    }

    // MARK: Agencies

    private static let agencyText: [(String, ReferenceWritableKeyPath<Agency, String>)] = [
        ("name", \.name), ("municipality", \.municipality), ("county", \.county), ("parent_organization", \.parentOrganization),
        ("custodian_name", \.custodianName), ("email", \.email), ("phone", \.phone), ("fax", \.fax), ("website", \.website),
        ("portal_url", \.portalURL), ("mailing_address", \.mailingAddress), ("appeal_office_contact", \.appealOfficeContact),
        ("default_law", \.defaultLawID), ("preferred_submission_method", \.preferredSubmissionMethodRaw), ("notes", \.notes),
        ("closed_days", \.closedDays),
    ]

    private func checkAgencyValues(_ arguments: AssistantArguments) throws {
        if let law = try arguments.string("default_law"), !law.isEmpty { _ = try lawID(for: law) }
        _ = try arguments.choice("preferred_submission_method", from: Dictionary(uniqueKeysWithValues: SubmissionMethod.allCases.map { ($0.rawValue, $0) }))
        if let closed = try arguments.string("closed_days") {
            let unreadable = AgencyClosures.unreadableLines(in: closed)
            guard unreadable.isEmpty else {
                throw AssistantToolError.invalid("closed_days has \(unreadable.count == 1 ? "a line" : "lines") that isn't a date: \(unreadable.map { "“\($0)”" }.joined(separator: ", ")). Write each day as YYYY-MM-DD, with an optional name after it.")
            }
        }
    }

    /// `closed_days` as Custodian stores it: in date order, each day once.
    private func normalizedAgencyValues(
        _ values: [(path: ReferenceWritableKeyPath<Agency, String>, name: String, value: String)],
        on agency: Agency?
    ) -> [(path: ReferenceWritableKeyPath<Agency, String>, name: String, value: String)] {
        values.compactMap { edit in
            guard edit.name == "closed_days" else { return edit }
            let text = AgencyClosures(text: edit.value).text
            if let agency, agency.closedDays == text { return nil }
            return (path: edit.path, name: edit.name, value: text)
        }
    }

    func prepareCreateAgency(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Adding an agency")
        let name = try arguments.requiredString("name").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw AssistantToolError.invalid("name can't be blank.") }
        if let existing = agencies().first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            throw AssistantToolError(code: "already_exists", message: "There's already an agency called “\(existing.displayName)”.", details: ["agency_id": .string(existing.assistantID)])
        }
        try checkAgencyValues(arguments)
        let values = normalizedAgencyValues(try edits(arguments, Self.agencyText, on: nil), on: nil)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Add the agency “\(name)”",
                                             preview: values.map { Change(field: $0.name, before: "", after: $0.value) }) { [self] in
            let agency = Agency(name: name)
            context.insert(agency)
            for edit in values { agency[keyPath: edit.path] = edit.value }
            try context.save()
            recorder.created(agency)
            return (["agency": agencySummary(agency, scope: AssistantScope(policy: settings.assistantAccessPolicy))], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareUpdateAgency(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Editing an agency")
        let agency = try resolveAgency(try arguments.requiredString("agency"))
        try checkAgencyValues(arguments)
        let values = normalizedAgencyValues(try edits(arguments, Self.agencyText, on: agency), on: agency)
        if let name = values.first(where: { $0.name == "name" })?.value {
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { throw AssistantToolError.invalid("name can't be blank.") }
        }
        guard !values.isEmpty else { throw AssistantToolError.invalid("Nothing to change: pass at least one field with a new value.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Edit the agency “\(agency.displayName)”",
                                             preview: values.map { Change(field: $0.name, before: agency[keyPath: $0.path], after: $0.value) }) { [self] in
            recorder.watch(agency)
            let closedDaysChange = values.contains { $0.name == "closed_days" }
            for edit in values { agency[keyPath: edit.path] = edit.value }
            agency.updatedAt = .now
            try context.save()
            var answer: [String: JSONValue] = ["agency": agencySummary(agency, scope: AssistantScope(policy: settings.assistantAccessPolicy))]
            if closedDaysChange {
                // The closed days count for every open request to it.
                let moved = workflow.recomputeDeadlines(for: agency, context: context)
                answer["due_dates_recounted"] = .array(moved.map(requestSummary))
            }
            return (.object(answer), nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveAgency(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Removing an agency")
        let agency = try resolveAgency(try arguments.requiredString("agency"))
        guard agency.requestList.isEmpty else {
            throw AssistantToolError.invalid("“\(agency.displayName)” has \(agency.requestList.count) request\(agency.requestList.count == 1 ? "" : "s"); give them another agency (update_request agency) first.")
        }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Remove the agency “\(agency.displayName)”",
                                             preview: [Change(field: "agency", before: agency.displayName, after: "removed")]) { [self] in
            for contact in agency.contacts ?? [] { recorder.watch(contact) }
            recorder.removed(agency)
            context.delete(agency)
            try context.save()
            return (["removed": .string(agency.assistantID)], nil)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Contacts

    private static let contactText: [(String, ReferenceWritableKeyPath<Contact, String>)] = [
        ("name", \.name), ("role", \.role), ("organization", \.organization), ("email", \.email), ("phone", \.phone), ("notes", \.notes),
    ]

    func contact(_ id: String) throws -> Contact {
        guard let contact = fetchAll(Contact.self).first(where: { $0.assistantID == id }) else {
            throw AssistantToolError.notFound("No contact \(id). Use list_contacts to find it.")
        }
        return contact
    }

    /// The agency and workspace links `arguments` sets: nil when not
    /// passed, .some(nil) to clear.
    private func contactLinks(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> (agency: Agency??, workspace: Workspace??) {
        let agency: Agency?? = arguments.has("agency") ? .some(try arguments.string("agency").map(resolveAgency)) : nil
        let workspace: Workspace?? = arguments.has("workspace") ? .some(try arguments.string("workspace").map { try resolveWorkspace($0, scope) }) : nil
        return (agency, workspace)
    }

    func prepareCreateContact(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Adding a contact")
        let name = try arguments.requiredString("name")
        let values = try edits(arguments, Self.contactText, on: nil)
        let links = try contactLinks(arguments, scope)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Add the contact “\(name)”",
                                             preview: values.map { Change(field: $0.name, before: "", after: $0.value) }) { [self] in
            let contact = Contact(name: name)
            context.insert(contact)
            for edit in values { contact[keyPath: edit.path] = edit.value }
            if let agency = links.agency { contact.agency = agency }
            if let workspace = links.workspace { contact.workspace = workspace }
            try context.save()
            recorder.created(contact)
            return (["contact": contactJSON(contact)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareUpdateContact(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Editing a contact")
        let contact = try contact(try arguments.requiredString("contact"))
        let values = try edits(arguments, Self.contactText, on: contact)
        let links = try contactLinks(arguments, scope)
        var preview = values.map { Change(field: $0.name, before: contact[keyPath: $0.path], after: $0.value) }
        if let agency = links.agency { preview.append(Change(field: "agency", before: contact.agency?.displayName ?? "", after: agency?.displayName ?? "")) }
        if let workspace = links.workspace { preview.append(Change(field: "workspace", before: contact.workspace?.displayName ?? "", after: workspace?.displayName ?? "")) }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change: pass at least one field with a new value.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Edit the contact “\(contact.displayName)”", preview: preview) { [self] in
            recorder.watch(contact)
            for edit in values { contact[keyPath: edit.path] = edit.value }
            if let agency = links.agency { contact.agency = agency }
            if let workspace = links.workspace { contact.workspace = workspace }
            contact.updatedAt = .now
            try context.save()
            return (["contact": contactJSON(contact)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveContact(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Removing a contact")
        let contact = try contact(try arguments.requiredString("contact"))
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Remove the contact “\(contact.displayName)”",
                                             preview: [Change(field: "contact", before: contact.displayName, after: "removed")]) { [self] in
            let id = contact.assistantID
            recorder.removed(contact)
            context.delete(contact)
            try context.save()
            return (["removed": .string(id)], nil)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Workspaces

    private static let workspaceText: [(String, ReferenceWritableKeyPath<Workspace, String>)] = [
        ("name", \.name), ("summary", \.summary), ("default_law", \.defaultLawID), ("icon", \.iconSystemName), ("color", \.colorHex),
    ]

    private func checkWorkspaceValues(_ arguments: AssistantArguments) throws {
        if let law = try arguments.string("default_law"), !law.isEmpty { _ = try lawID(for: law) }
        if let color = try arguments.string("color") {
            let hex = color.hasPrefix("#") ? String(color.dropFirst()) : color
            guard hex.count == 6, hex.allSatisfy(\.isHexDigit) else { throw AssistantToolError.invalid("color must be #RRGGBB.") }
        }
        if let name = try arguments.string("name"), name.trimmingCharacters(in: .whitespaces).isEmpty {
            throw AssistantToolError.invalid("name can't be blank.")
        }
    }

    func prepareCreateWorkspace(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Adding a workspace")
        try checkWorkspaceValues(arguments)
        let name = try arguments.requiredString("name").trimmingCharacters(in: .whitespacesAndNewlines)
        if workspaces().contains(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            throw AssistantToolError(code: "already_exists", message: "There's already a workspace called “\(name)”.")
        }
        let values = try edits(arguments, Self.workspaceText, on: nil)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Add the workspace “\(name)”",
                                             preview: values.map { Change(field: $0.name, before: "", after: $0.value) }) { [self] in
            let workspace = Workspace(name: name)
            workspace.sortOrder = (workspaces().map(\.sortOrder).max() ?? 0) + 1
            context.insert(workspace)
            for edit in values { workspace[keyPath: edit.path] = edit.value }
            try context.save()
            recorder.created(workspace)
            return (["workspace_id": .string(workspace.assistantID), "name": .string(workspace.displayName)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareUpdateWorkspace(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Editing a workspace")
        let workspace = try resolveWorkspace(try arguments.requiredString("workspace"), scope)
        try checkWorkspaceValues(arguments)
        let values = try edits(arguments, Self.workspaceText, on: workspace)
        let archived = try arguments.bool("archived")
        var preview = values.map { Change(field: $0.name, before: workspace[keyPath: $0.path], after: $0.value) }
        if let archived, archived != workspace.isArchived { preview.append(Change(field: "archived", before: workspace.isArchived ? "yes" : "no", after: archived ? "yes" : "no")) }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change: pass at least one field with a new value.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Edit the workspace “\(workspace.displayName)”", preview: preview) { [self] in
            recorder.watch(workspace)
            for edit in values { workspace[keyPath: edit.path] = edit.value }
            if let archived { workspace.isArchived = archived }
            workspace.updatedAt = .now
            try context.save()
            return (["workspace_id": .string(workspace.assistantID), "name": .string(workspace.displayName)], nil)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Statuses

    private func statusJSON(definition: StatusDefinition) -> JSONValue {
        ["key": .string(definition.key), "name": .string(definition.name), "built_in": .bool(definition.isBuiltIn),
         "open": .bool(definition.isOpen), "deadline_applies": .bool(definition.deadlineApplies)]
    }

    func listStatuses() -> AssistantReadOutcome {
        AssistantReadOutcome(result: ["statuses": .array(statusCatalog.definitions.map { statusJSON(definition: $0) })],
                             summary: "Listed \(statusCatalog.definitions.count) statuses", request: nil)
    }

    private func definition(_ key: String) throws -> StatusDefinition {
        guard let definition = statusCatalog.definition(for: try statusKey(for: key)) else {
            throw AssistantToolError.notFound("No status \(key). Use list_statuses.")
        }
        return definition
    }

    func prepareCreateStatus(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Adding a status")
        let name = try arguments.requiredString("name").trimmingCharacters(in: .whitespacesAndNewlines)
        let key = "custom-" + name.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        guard key != "custom-" else { throw AssistantToolError.invalid("name needs letters or numbers.") }
        guard statusCatalog.definition(for: key) == nil else { throw AssistantToolError(code: "already_exists", message: "There's already a status “\(name)”.") }
        let isOpen = try arguments.bool("open") ?? true
        let deadline = try arguments.bool("deadline_applies") ?? false
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Add the status “\(name)”",
                                             preview: [Change(field: "status", before: "", after: "\(name) (\(isOpen ? "open" : "resolved"))")]) { [self] in
            let all = statusCatalog.definitions
            let definition = StatusDefinition(
                key: key, name: name,
                colorHex: CustodianPalette.hexValues[all.count % CustodianPalette.hexValues.count],
                systemImage: "flag", sortOrder: (all.map(\.sortOrder).max() ?? 0) + 1,
                isBuiltIn: false, isOpen: isOpen, deadlineApplies: deadline
            )
            context.insert(definition)
            try context.save()
            statusCatalog.load(from: context)
            recorder.created(definition)
            return (["status": statusJSON(definition: definition)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareUpdateStatus(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Editing a status")
        let definition = try definition(try arguments.requiredString("status"))
        let name = try arguments.string("name")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let isOpen = try arguments.bool("open")
        let deadline = try arguments.bool("deadline_applies")
        if definition.isBuiltIn, isOpen != nil || deadline != nil {
            throw AssistantToolError.invalid("A built-in status can only be renamed.")
        }
        var preview: [Change] = []
        if let name, !name.isEmpty, name != definition.name { preview.append(Change(field: "name", before: definition.name, after: name)) }
        if let isOpen, isOpen != definition.isOpen { preview.append(Change(field: "open", before: "\(definition.isOpen)", after: "\(isOpen)")) }
        if let deadline, deadline != definition.deadlineApplies { preview.append(Change(field: "deadline_applies", before: "\(definition.deadlineApplies)", after: "\(deadline)")) }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Edit the status “\(definition.name)”", preview: preview) { [self] in
            recorder.watch(definition)
            if let name, !name.isEmpty { definition.name = name }
            if let isOpen { definition.isOpen = isOpen }
            if let deadline { definition.deadlineApplies = deadline }
            try context.save()
            statusCatalog.load(from: context)
            workflow.rescheduleNotifications(context: context)
            return (["status": statusJSON(definition: definition)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveStatus(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Removing a status")
        let definition = try definition(try arguments.requiredString("status"))
        guard !definition.isBuiltIn else { throw AssistantToolError.invalid("Built-in statuses can't be removed.") }
        let users = allRequests().filter { $0.statusKey == definition.key }.count
        guard users == 0 else { throw AssistantToolError.invalid("\(users) request\(users == 1 ? " uses" : "s use") “\(definition.name)”; set their status first.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Remove the status “\(definition.name)”",
                                             preview: [Change(field: "status", before: definition.name, after: "removed")]) { [self] in
            recorder.removed(definition)
            context.delete(definition)
            try context.save()
            statusCatalog.load(from: context)
            return (["removed": .string(definition.key)], nil)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Templates and letters

    func template(_ id: String) throws -> RequestTemplate {
        guard let template = fetchAll(RequestTemplate.self).first(where: { $0.assistantID == id }) else {
            throw AssistantToolError.notFound("No template \(id). Use list_templates.")
        }
        return template
    }

    private func templateJSON(_ template: RequestTemplate, body: Bool) -> JSONValue {
        var object: [String: JSONValue] = [
            "id": .string(template.assistantID), "name": .string(template.displayName), "summary": .string(template.summary),
            "kind": .string(template.kindRaw), "law": .string(template.lawID), "built_in": .bool(template.isBuiltIn),
            "agency": agencyReference(template.agency),
        ]
        if body {
            object["body"] = untrusted(template.bodyText)
            object["placeholders"] = .array(TemplateRenderer.placeholders(in: template.bodyText).map(JSONValue.string))
        }
        return .object(object)
    }

    func listTemplates(_ arguments: AssistantArguments) throws -> AssistantReadOutcome {
        let body = try arguments.bool("include_body") ?? false
        let all = fetchAll(RequestTemplate.self).sorted { $0.name < $1.name }
        return AssistantReadOutcome(result: ["templates": .array(all.map { templateJSON($0, body: body) })],
                                    summary: "Listed \(all.count) letter templates", request: nil)
    }

    private static let templateText: [(String, ReferenceWritableKeyPath<RequestTemplate, String>)] = [
        ("name", \.name), ("summary", \.summary), ("kind", \.kindRaw), ("body", \.bodyText), ("law", \.lawID),
    ]

    private func checkTemplateValues(_ arguments: AssistantArguments) throws -> Agency?? {
        if let law = try arguments.string("law"), law != RequestTemplate.anyLawID { _ = try lawID(for: law) }
        _ = try arguments.choice("kind", from: Dictionary(uniqueKeysWithValues: TemplateKind.allCases.map { ($0.rawValue, $0) }))
        return arguments.has("agency") ? .some(try arguments.string("agency").map(resolveAgency)) : nil
    }

    func prepareCreateTemplate(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Adding a template")
        let agency = try checkTemplateValues(arguments)
        let name = try arguments.requiredString("name")
        _ = try arguments.requiredString("body")
        let values = try edits(arguments, Self.templateText, on: nil)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Add the letter template “\(name)”",
                                             preview: [Change(field: "template", before: "", after: name)]) { [self] in
            let template = RequestTemplate(name: name, lawID: settings.defaultLawID.isEmpty ? NewJerseyOPRA.lawID : settings.defaultLawID)
            context.insert(template)
            for edit in values { template[keyPath: edit.path] = edit.value }
            if let agency { template.agency = agency }
            try context.save()
            recorder.created(template)
            return (["template": templateJSON(template, body: false)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareUpdateTemplate(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Editing a template")
        let template = try template(try arguments.requiredString("template"))
        let agency = try checkTemplateValues(arguments)
        let values = try edits(arguments, Self.templateText, on: template)
        var preview = values.map { Change(field: $0.name, before: $0.name == "body" ? "…" : template[keyPath: $0.path], after: $0.name == "body" ? "new text" : $0.value) }
        if let agency { preview.append(Change(field: "agency", before: template.agency?.displayName ?? "", after: agency?.displayName ?? "")) }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Edit the letter template “\(template.displayName)”", preview: preview) { [self] in
            recorder.watch(template)
            for edit in values { template[keyPath: edit.path] = edit.value }
            if let agency { template.agency = agency }
            template.updatedAt = .now
            try context.save()
            return (["template": templateJSON(template, body: false)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveTemplate(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Removing a template")
        let template = try template(try arguments.requiredString("template"))
        guard !template.isBuiltIn else { throw AssistantToolError.invalid("Built-in templates can be edited but not removed.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Remove the letter template “\(template.displayName)”",
                                             preview: [Change(field: "template", before: template.displayName, after: "removed")]) { [self] in
            let id = template.assistantID
            recorder.removed(template)
            context.delete(template)
            try context.save()
            return (["removed": .string(id)], nil)
        }
        change.recorder = recorder
        return change
    }

    func generateLetter(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let request = try requiredRequest(arguments, scope)
        let template: RequestTemplate
        if let id = try arguments.string("template") {
            template = try self.template(id)
        } else {
            guard let match = RequestGeneratorService.preferredTemplate(kind: .requestLetter, lawID: request.lawID, agency: request.agency,
                                                          from: fetchAll(RequestTemplate.self)) else {
                throw AssistantToolError.notFound("There's no request-letter template. Use list_templates.")
            }
            template = match
        }
        var overrides: [String: String] = [:]
        for (key, value) in arguments.json["values"]?.objectValue ?? [:] {
            guard let text = value.stringValue else { throw AssistantToolError.invalid("values must map placeholder names to text.") }
            overrides[key] = text
        }
        let document = generator.generate(from: template, request: request,
                                          agency: generator.recipientAgency(selected: nil, request: request, template: template),
                                          settings: settings, overrides: overrides)
        return AssistantReadOutcome(
            result: ["title": .string(document.title), "template": .string(template.assistantID), "letter": untrusted(document.body),
                     "unfilled_placeholders": .array(document.unresolvedTokens.map(JSONValue.string)),
                     "note": "Nothing was saved or sent. The user sends letters themselves."],
            summary: "Generated “\(template.displayName)” for “\(request.displayTitle)”",
            request: request
        )
    }

    // MARK: Forms

    func listForms() -> AssistantReadOutcome {
        let all = fetchAll(FormTemplate.self).sorted { $0.name < $1.name }
        return AssistantReadOutcome(result: ["forms": .array(all.map { form in
            ["id": .string(form.assistantID), "name": .string(form.displayName), "summary": .string(form.summary),
             "file_name": .string(form.fileName), "bytes": .int(Int(form.byteCount)), "agency": agencyReference(form.agency)]
        })], summary: "Listed \(all.count) blank forms", request: nil)
    }

    func prepareAddForm(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Adding a form")
        guard let upload = try finishedUpload(arguments) else { throw AssistantToolError.invalid("upload_id is required.") }
        let name = try arguments.string("name") ?? (upload.fileName as NSString).deletingPathExtension
        let summary = try arguments.string("summary") ?? ""
        let agency = try arguments.string("agency").map(resolveAgency)
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Add the blank form “\(name)”",
                                             preview: [Change(field: "forms", before: "", after: "\(name) (\(AssistantUploadStore.text(upload.bytes)))")]) { [self] in
            let taken = try uploads.take(upload.id)
            let stored = try await workflow.attachmentStore.adoptFile(at: taken.url, fileName: taken.fileName,
                                                                     contentType: UTType(filenameExtension: (taken.fileName as NSString).pathExtension))
            let form = FormTemplate(name: name, summary: summary)
            form.fileName = stored.fileName
            form.relativePath = stored.relativePath
            form.contentTypeIdentifier = stored.contentTypeIdentifier
            form.byteCount = stored.byteCount
            form.agency = agency
            context.insert(form)
            try context.save()
            recorder.created(form)
            return (["form_id": .string(form.assistantID)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareUpdateForm(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Editing a form")
        let id = try arguments.requiredString("form")
        guard let form = fetchAll(FormTemplate.self).first(where: { $0.assistantID == id }) else {
            throw AssistantToolError.notFound("No form \(id). Use list_forms.")
        }
        let name = try arguments.string("name")
        let summary = try arguments.string("summary")
        let movesAgency = arguments.has("agency")
        let agency: Agency? = try arguments.isNull("agency") ? nil : arguments.string("agency").map(resolveAgency)
        if let name, name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { throw AssistantToolError.invalid("name can't be blank.") }

        var preview: [Change] = []
        if let name, name != form.name { preview.append(Change(field: "name", before: form.name, after: name)) }
        if let summary, summary != form.summary { preview.append(Change(field: "summary", before: form.summary, after: summary)) }
        if movesAgency, agency !== form.agency {
            preview.append(Change(field: "agency", before: form.agency?.displayName ?? "", after: agency?.displayName ?? ""))
        }
        guard !preview.isEmpty else { throw AssistantToolError.invalid("Nothing to change.") }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Edit the blank form “\(form.displayName)”", preview: preview) { [self] in
            recorder.watch(form)
            if let name { form.name = name }
            if let summary { form.summary = summary }
            if movesAgency { form.agency = agency }
            form.updatedAt = .now
            try context.save()
            return (["form_id": .string(form.assistantID), "agency": agencyReference(form.agency)], nil)
        }
        change.recorder = recorder
        return change
    }

    func prepareRemoveForm(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        try requireLibrary(scope, "Removing a form")
        let id = try arguments.requiredString("form")
        guard let form = fetchAll(FormTemplate.self).first(where: { $0.assistantID == id }) else {
            throw AssistantToolError.notFound("No form \(id). Use list_forms.")
        }
        let recorder = AssistantChangeRecorder()
        var change = AssistantPreparedChange(request: nil, summary: "Remove the blank form “\(form.displayName)”",
                                             preview: [Change(field: "forms", before: form.displayName, after: "removed (kept aside for undo)")]) { [self] in
            let fields = form.rowFields
            let path = form.relativePath
            context.delete(form)
            try context.save()
            let held = await workflow.attachmentStore.setAside(relativePath: path)
            recorder.removedRow(kind: FormTemplate.rowKind, id: id, fields: fields, requestUID: nil, heldPath: held)
            return (["removed": .string(id)], nil)
        }
        change.recorder = recorder
        return change
    }

    // MARK: Documents

    /// A document anywhere in the library: on a request in scope, or in
    /// the Inbox (which needs every workspace).
    func document(_ id: String, _ scope: AssistantScope) throws -> Attachment {
        guard let attachment = fetchAll(Attachment.self).first(where: { $0.assistantID == id }) else {
            throw AssistantToolError.notFound("No document \(id). Ids are in list_documents and get_request.")
        }
        if let request = attachment.request {
            guard scope.allows(request) else { throw AssistantToolError.notFound("No document \(id) on a request assistants may use.") }
        } else {
            try requireLibrary(scope, "Documents in the Inbox")
        }
        return attachment
    }

    func listDocuments(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let filter = try arguments.choice("filter", from: ["inbox": "inbox", "needs-review": "needs-review", "all": "all"]) ?? "all"
        let all = fetchAll(Attachment.self).filter { attachment in
            if let request = attachment.request {
                return filter != "inbox" && attachment.needsReview && scope.allows(request)
            }
            return filter != "needs-review" && scope.policy.allowedWorkspaceIDs == nil
        }.sorted { $0.addedAt > $1.addedAt }
        return AssistantReadOutcome(result: ["documents": .array(all.map { attachment in
            [
                "id": .string(attachment.assistantID), "file_name": untrusted(attachment.fileName),
                "type": .string(attachment.category.rawValue), "bytes": .int(Int(attachment.byteCount)),
                "request": attachment.request.map { .string($0.uid.uuidString) } ?? "inbox",
                "request_title": .optional(attachment.request?.displayTitle),
                "needs_review": .bool(attachment.needsReview), "why": untrusted(attachment.matchNote),
                "added": day(attachment.addedAt), "sha256": .string(attachment.sha256),
            ]
        })], summary: "Listed \(all.count) documents to review", request: nil)
    }

    func prepareFileDocument(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let attachment = try document(try arguments.requiredString("attachment"), scope)
        let confirm = try arguments.bool("confirm") ?? false
        let recorder = AssistantChangeRecorder()
        let source = attachment.request
        if confirm {
            guard attachment.needsReview, source != nil else { throw AssistantToolError.invalid("Only a document filed on a request and marked Needs Review can be confirmed.") }
            var change = AssistantPreparedChange(request: source, summary: "Confirm “\(attachment.fileName)” on “\(source?.displayTitle ?? "")”",
                                                 preview: [Change(field: "needs_review", before: "yes", after: "no")]) { [self] in
                recorder.watch(attachment)
                importEngine.confirmPlacement(of: attachment, context: context)
                return (["attachment_id": .string(attachment.assistantID)], source)
            }
            change.recorder = recorder
            return change
        }
        guard arguments.has("request") else { throw AssistantToolError.invalid("request is required (or null for the Inbox), unless confirm is true.") }
        let target = try arguments.string("request").map { try resolveRequest($0, scope) }
        if target == nil { try requireLibrary(scope, "Moving a document to the Inbox") }
        guard target?.uid != source?.uid else { throw AssistantToolError.invalid("It's already there.") }
        let becomesEmail = target != nil && attachment.contentTypeIdentifier == UTType.emailMessage.identifier
        var change = AssistantPreparedChange(request: source ?? target, summary: "File “\(attachment.fileName)” \(target.map { "on “\($0.displayTitle)”" } ?? "in the Inbox")",
                                             preview: [Change(field: "request", before: source?.displayTitle ?? "Inbox", after: target?.displayTitle ?? "Inbox")]) { [self] in
            if let target { recorder.touch(target.uid.uuidString) }
            let path = attachment.relativePath
            if becomesEmail {
                recorder.removed(attachment)
            } else {
                recorder.watch(attachment)
            }
            await importEngine.file(attachment, on: target, context: context)
            if becomesEmail, let email = target?.emailList.first(where: { $0.storedFileRelativePath == path }) {
                recorder.created(email)
            }
            try? context.save()
            return (["filed_on": target.map { .string($0.uid.uuidString) } ?? "inbox"], source ?? target)
        }
        change.recorder = recorder
        return change
    }

    func checkRedactions(_ arguments: AssistantArguments, _ scope: AssistantScope) async throws -> AssistantReadOutcome {
        let attachment = try document(try arguments.requiredString("attachment"), scope)
        guard attachment.category == .pdf else { throw AssistantToolError.invalid("Only a PDF can be checked for redactions.") }
        let again = try arguments.bool("again") ?? false
        guard let result = await redactions.checkNow(attachment, again: again) else {
            throw AssistantToolError.invalid("“\(attachment.fileName)” couldn't be read.")
        }
        let status = switch result.outcome {
        case .clean: "clean"
        case .flagged: "hidden-text"
        case .unreadable: "unreadable"
        }
        return AssistantReadOutcome(
            result: [
                "attachment_id": .string(attachment.assistantID),
                "status": .string(status),
                "pages": .int(result.pageCount),
                "pages_with_hidden_text": .array(result.affectedPages.map { .int($0) }),
                "covered_areas": .int(result.findingCount),
                "hidden_characters": .int(result.hiddenCharacterCount),
                "found": .array(result.kindLines.map { .string($0) }),
                "note": "Text hidden under pasted images or irregular shapes isn't detected. The file is unchanged.",
            ],
            summary: result.isFlagged
                ? "Checked redactions in “\(attachment.fileName)”: \(result.placeText)"
                : "Checked redactions in “\(attachment.fileName)”",
            request: attachment.request
        )
    }

    func verifyIntegrity(_ arguments: AssistantArguments, _ scope: AssistantScope) async throws -> AssistantReadOutcome {
        let request = try resolveRequest(try arguments.requiredString("request"), scope)
        // A read tool writes nothing, not even a missing fingerprint.
        let report = await integrity.verify(request: request, context: context, recordMissing: false)
        let seals = report.timelines.first?.report ?? TimelineSealReport()
        let problems: [JSONValue] = report.problems.map { finding in
            .object([
                "name": .string(finding.name),
                "kind": .string(finding.kind == .email ? "message" : "document"),
                "status": .string(finding.status.rawValue),
                "linked": .bool(finding.isLinked),
                "sha256_when_filed": .string(finding.recordedSHA256),
                "sha256_now": .string(finding.currentSHA256),
            ])
        }
        return AssistantReadOutcome(
            result: [
                "request_id": .string(request.uid.uuidString),
                "files": .int(report.findings.count),
                "verified": .int(report.count(.verified)),
                "changed": .int(report.count(.changed)),
                "missing": .int(report.count(.missing)),
                "no_fingerprint_on_record": .int(report.count(.recorded)),
                "problems": .array(problems),
                "timeline": .object([
                    "intact": .bool(seals.isIntact),
                    "entries_sealed": .int(seals.sealedCount),
                    "entries_not_sealed_yet": .int(seals.pendingCount),
                    "altered_entry_numbers": .array(Set(seals.altered + seals.brokenLinks).sorted().map { .int($0) }),
                    "removed_entry_numbers": .array(seals.removed.map { .int($0) }),
                    "sealed_after_the_fact": .int(seals.sealedLater),
                    "newest_seal": .string(seals.headSeal),
                ]),
                "note": "A changed file differs from the one Custodian received. Linked files live outside Custodian, where other apps can edit them. An altered timeline entry was changed after Custodian wrote it; a removed one was deleted after it was sealed, which the app lets its user do. Entries sealed after the fact were written before sealing existed. Nothing was changed.",
            ],
            summary: report.isClean
                ? "Verified the files and timeline on “\(request.displayTitle)”"
                : "Verified “\(request.displayTitle)”: \(report.problems.count) file\(report.problems.count == 1 ? "" : "s") changed or missing, timeline \(seals.isIntact ? "intact" : "altered")",
            request: request
        )
    }

    func prepareRerunTextRecognition(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let attachment = try document(try arguments.requiredString("attachment"), scope)
        var change = AssistantPreparedChange(request: attachment.request, summary: "Re-run text recognition on “\(attachment.fileName)”",
                                             preview: [Change(field: "text", before: attachment.ocrState.rawValue, after: "reading again")]) { [self] in
            workflow.ocr.retry(attachment)
            return (["attachment_id": .string(attachment.assistantID), "next": "Read the text with get_attachment once it's done."], attachment.request)
        }
        change.undoable = false
        return change
    }

    func prepareUnpackPortfolio(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantPreparedChange {
        let attachment = try document(try arguments.requiredString("attachment"), scope)
        guard attachment.category == .pdf else { throw AssistantToolError.invalid("Only a PDF can be a portfolio.") }
        var change = AssistantPreparedChange(request: attachment.request, summary: "Unpack the portfolio “\(attachment.fileName)”",
                                             preview: [Change(field: "document", before: "PDF portfolio", after: "PDF of the documents inside (original kept)")]) { [self] in
            let count = await workflow.portfolios.unpack([attachment], context: context)
            guard count > 0 else { throw AssistantToolError.invalid("“\(attachment.fileName)” isn't a PDF portfolio, so there was nothing to unpack.") }
            return (["attachment_id": .string(attachment.assistantID), "unpacked": true], attachment.request)
        }
        change.undoable = false
        return change
    }

    // MARK: Export

    func exportRequests(_ arguments: AssistantArguments, _ scope: AssistantScope) throws -> AssistantReadOutcome {
        let format = try arguments.choice("format", from: Dictionary(uniqueKeysWithValues: ExportFormat.allCases.map { ($0.rawValue, $0) })) ?? .csv
        var requests = scope.requests(allRequests())
        if let reference = try arguments.string("workspace") {
            let workspace = try resolveWorkspace(reference, scope)
            requests = requests.filter { $0.workspace?.persistentModelID == workspace.persistentModelID }
        }
        if !(try arguments.bool("include_archived") ?? false) { requests = requests.filter { !$0.isArchived } }
        if try arguments.bool("open_only") ?? false { requests = requests.filter { statusCatalog.isOpen($0.statusKey) } }
        requests.sort { ($0.submittedAt ?? $0.createdAt) < ($1.submittedAt ?? $1.createdAt) }
        let data = try ExportService.data(for: format, requests: requests, statusCatalog: statusCatalog)
        // The byte-order mark is for spreadsheet apps opening a file.
        var content = String(decoding: data, as: UTF8.self)
        if content.hasPrefix(ExportService.byteOrderMark) { content.removeFirst() }
        return AssistantReadOutcome(
            result: ["format": .string(format.rawValue), "count": .int(requests.count), "content": untrusted(content)],
            summary: "Exported \(requests.count) requests as \(format.displayName)",
            request: nil
        )
    }
}
