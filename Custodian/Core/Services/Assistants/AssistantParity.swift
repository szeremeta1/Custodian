//
//  AssistantParity.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The promise: anything a person can do in Custodian, an assistant can
//  do through its tools, except what is deliberately the person's alone
//  (and then this says why). This is the list both sides are checked
//  against: every menu item, button, toggle and context-menu command in
//  the app's sources, and every RequestWorkflowService step the app's
//  screens call, must be listed here with the tools that do the same, or
//  with the reason it isn't offered. `AssistantParityTests` reads the
//  sources and fails when something new appears without an entry, and
//  Docs/MCP-PARITY.md is this list for people.
//

import Foundation

nonisolated struct AssistantParityEntry: Sendable {
    /// Where it is in the app, for people.
    var place: String
    /// What it does, for people.
    var action: String
    /// The button, menu item or toggle titles in the sources (the literal
    /// text up to any interpolation).
    var labels: [String]
    /// The tools that do the same.
    var tools: [String]
    /// Why assistants can't do it, when they can't.
    var userOnly: String?

    init(_ place: String, _ action: String, labels: [String] = [], tools: [String] = [], userOnly: String? = nil) {
        self.place = place
        self.action = action
        self.labels = labels
        self.tools = tools
        self.userOnly = userOnly
    }
}

nonisolated enum AssistantParity {
    /// Titles that only dismiss, confirm or step through a sheet whose
    /// real action is listed under its own entry.
    static let dialogLabels: Set<String> = [
        "", "OK", "Cancel", "Done", "Back", "Continue", "Continue Anyway", "Not Now", "Set", "Apply", "Record",
        "Add", "Add ", "Review", "Review ", "Stop", "Request", "Go", "Actions", "Other…",
    ]

    static let entries: [AssistantParityEntry] = [
        // Requests
        .init("File menu", "New request", labels: ["New Request", "Create Request"], tools: ["create_request"]),
        .init("Request editor", "Commercial use and expedited processing", labels: ["Commercial use", "Request expedited processing", "Expedited processing requested"], tools: ["create_request", "update_request"]),
        .init("Request inspector", "Edit title, text, agency, law, venue, custodian, confirmation number, reference number, dates, tags", labels: ["Remove Tag"], tools: ["update_request"]),
        .init("Request inspector", "Agency received date, filed date correction, last reply",
              labels: ["Correct Filed Date…", "Clear Received Date"], tools: ["update_request"]),
        .init("Request inspector", "Set or clear a manual deadline", labels: ["Set Manual Override…", "Clear Override"], tools: ["update_request"]),
        .init("Request inspector", "Stop and restart the statutory clock", labels: ["Stop Clock…", "Restart Clock…"], tools: ["pause_clock", "resume_clock"]),
        .init("Request inspector", "Record an interim reply", labels: ["Record Reply…"], tools: ["record_reply"]),
        .init("Request menu", "Mark submitted", labels: ["Mark Submitted…"], tools: ["set_status"]),
        .init("Request menu", "Record the agency's response", labels: ["Record Response…"], tools: ["record_response"]),
        .init("Request menu", "Record an extension", labels: ["Grant Extension…"], tools: ["grant_extension"]),
        .init("Request menu", "Record FOIA tolling", labels: ["Record Tolling…"], tools: ["record_tolling"]),
        .init("Request menu", "Add a fee", labels: ["Add Fee…"], tools: ["add_fee", "mark_fee_paid"]),
        .init("Request menu", "Link a request to the one it builds on", labels: ["Link to Request…", "Link Request", "Remove Link"],
              tools: ["link_requests", "unlink_requests", "get_request"]),
        .init("Request window", "Open a linked request", labels: ["Open Request"], tools: ["get_request"]),
        // Batches
        .init("File menu", "New batch: one request drafted for many agencies", labels: ["New Batch…", "Create Batch"],
              tools: ["create_request", "add_to_batch"]),
        .init("Batch page", "Read a batch's grid and export its progress", labels: ["Export Progress…"], tools: ["list_batches", "get_batch"]),
        .init("Batch page", "Send the batch's request to more agencies", labels: ["Add Agencies…"], tools: ["create_request", "add_to_batch"]),
        .init("Batch page", "Mark every unfiled request in a batch submitted", tools: ["get_batch", "set_status"]),
        .init("Batch page", "Save a letter for every agency in a batch", labels: ["Save Letters…"], tools: ["get_batch", "generate_letter"]),
        .init("Request list", "Add requests to a batch, or take them out", labels: ["Add to Batch", "Remove from Batch"],
              tools: ["add_to_batch", "remove_from_batch"]),
        .init("Batch page and sidebar", "Rename a batch or change its note", labels: ["Edit Batch…"],
              userOnly: "A batch's name and note are the user's own label for the group. Assistants read them with get_batch and name a new batch with add_to_batch."),
        .init("Batch page and sidebar", "Remove a batch", labels: ["Remove Batch…", "Remove Batch"],
              userOnly: "Removing a batch ungroups every request in it at once. Assistants take requests out one at a time with remove_from_batch, each with its own Undo."),
        .init("Request menu", "Release ledger: pages released in full, in part and withheld",
              labels: ["Record Release…", "Edit Release…", "Delete Release…", "Delete Release"], tools: ["record_release", "update_release", "remove_release"]),
        .init("Request menu", "Log a call, portal message or conversation", labels: ["Log Contact…", "Log Contact"], tools: ["log_contact"]),
        .init("Request menu", "Log a follow-up sent and when to follow up next", labels: ["Log Follow-Up…", "Log Follow-Up"], tools: ["log_follow_up", "file_correspondence"]),
        .init("Request menu", "Start an appeal", labels: ["Start Appeal…"], tools: ["add_appeal"]),
        .init("Request menu", "Generate a letter", labels: ["Generate Letter", "Revert to Template"], tools: ["generate_letter", "list_templates"]),
        .init("Request menu", "Draft a follow-up", labels: ["Draft Follow-Up…"], tools: ["generate_letter"]),
        .init("Request menu", "Email the custodian", labels: ["Email Custodian"],
              userOnly: "Custodian never sends anything: the user sends email from their own mail app. Assistants can draft the text with generate_letter."),
        .init("Request menu", "Filing helper: form answers, FOIA.gov form and portal", labels: ["Filing Helper…", "Copy All Answers"], tools: ["get_request", "generate_letter"]),
        .init("Request menu", "Duplicate", labels: ["Duplicate"], tools: ["duplicate_request", "create_template"]),
        .init("Request menu", "Archive and unarchive", labels: ["Archive", "Unarchive"], tools: ["archive_request"]),
        .init("Request list", "Set status of selected requests", labels: ["Set Status"], tools: ["set_status"]),
        .init("Request list", "Move to a workspace", labels: ["Move to Workspace", "No Workspace"], tools: ["move_to_workspace"]),
        .init("Request detail", "Delete a request", labels: ["Delete…"],
              userOnly: "Deleting a request removes its history and files for good; assistants archive (archive_request) instead."),
        .init("Request detail", "Delete a note, fee, email, exemption or timeline entry",
              labels: ["Delete Note", "Delete Note…", "Delete Fee", "Delete Fee…", "Delete Email", "Delete Exemption", "Delete Exemption…", "Delete Event", "Delete Event…"],
              tools: ["remove_note", "remove_fee", "remove_email", "remove_exemption", "remove_timeline_event"]),
        .init("Request detail", "Add a note, milestone or exemption", tools: ["add_note", "add_milestone", "add_exemption", "update_exemption"]),
        .init("Request detail", "Follow-up date", labels: ["Set Follow-Up Date…", "Use Computed Date"], tools: ["set_follow_up"]),
        .init("Request menu, request list, menu bar item", "Snooze a follow-up", labels: ["Snooze Follow-Up"], tools: ["set_follow_up"]),
        .init("Request detail", "Appeals: withdraw, delete, record a decision", labels: ["Withdraw Appeal", "Delete Appeal", "Delete Appeal…"], tools: ["update_appeal", "remove_appeal"]),
        .init("Request detail", "Open an email's original", labels: ["Open Original"], userOnly: "Opens a file in another app on the user's screen; assistants read its text with get_attachment."),

        // Documents and attachments
        .init("Request detail", "Attach files and emails", tools: ["attach_file", "file_correspondence", "begin_upload", "upload_chunk", "finish_upload"]),
        .init("Attachments", "Remove an attachment", labels: ["Remove Attachment", "Remove Attachment…", "Remove from Custodian", "Remove from Custodian…"], tools: ["remove_attachment"]),
        .init("Attachments", "Re-run text recognition", labels: ["Re-run Text Recognition"], tools: ["rerun_text_recognition"]),
        .init("Request window", "Read an agency's reply for what it would change, and apply what is right",
              labels: ["Review…", "Read for Updates…"],
              tools: ["get_attachment", "record_reply", "grant_extension", "update_request", "add_fee", "add_exemption", "record_release", "record_response"]),
        .init("Request window", "Set a reply's suggestions aside", labels: ["Dismiss"],
              userOnly: "The suggestions are the app's own prompt to the person at the window. An assistant reads the reply itself with get_attachment and has nothing to set aside."),
        .init("Attachments", "Check a PDF's redactions for hidden text", labels: ["Check Redactions Again", "Check Again"], tools: ["check_redactions"]),
        .init("Attachments", "Open, Quick Look, Show in Finder", labels: ["Open", "Quick Look", "Show in Finder", "Show Original Portfolio in Finder", "Show Attachment Library in Finder"],
              userOnly: "Shows a file on the user's screen; assistants read documents with get_attachment."),
        .init("Documents", "File, confirm or move to the Inbox", labels: ["Confirm Request", "File", "Move to Inbox", "Inbox", "Don’t Import"], tools: ["file_document", "move_attachment", "list_documents"]),
        .init("Documents", "New request from a document", labels: ["New Request from Document"], tools: ["create_request", "file_document"]),
        .init("Documents", "Unpack PDF portfolios", labels: ["Unpack", "Unpack…"], tools: ["unpack_portfolio"]),
        .init("Documents", "Go to a document's request", labels: ["Go to Request", "Open Request"], tools: ["get_request"]),
        .init("Attachments", "Rename a document", tools: ["rename_attachment"]),

        // Import and export
        .init("File menu", "Import requests or documents", labels: ["Import…", "Read scanned pages and photos", "Finish Import"], tools: ["plan_import", "import_requests", "bulk_attach"]),
        .init("File menu", "Import history: revert an import", labels: ["Import History", "Revert Import", "Revert…"],
              userOnly: "Reverting an import removes requests and documents in bulk; the user does it from Import History (an assistant's own import can be undone there or in Assistant Activity)."),
        .init("File menu", "Export requests", labels: ["Export Requests…", "Export…", "Include archived requests", "Open requests only"], tools: ["export_requests"]),
        .init("Reports", "Statistics: headline figures and charts", labels: ["Open Report"], tools: ["get_statistics", "get_dashboard"]),
        .init("Reports", "Run a library or saved report, change its columns, grouping, figures, filters, order and chart",
              labels: ["Edit Report", "Reset Filters", "Add Column", "Add Figure", "Remove", "Any", "Only overdue requests", "Only missed deadlines",
                       "Only follow-ups due", "Only requests with fees", "Only appealed requests", "Revert"],
              tools: ["list_reports", "run_report"]),
        .init("Reports", "Export or print a report as CSV or PDF", labels: ["Export", "CSV…", "PDF…", "Print…"],
              tools: ["run_report"]),
        .init("Reports", "Save, duplicate and change My Reports", labels: ["New Report", "Save", "Save Changes", "Save As New Report…", "Save as My Report…",
                                                                         "Save Report", "Duplicate Report", "Revert to Saved"],
              tools: ["save_report"]),
        .init("Reports", "Delete a saved report", labels: ["Delete Report", "Delete Report…"], tools: ["remove_report"]),
        .init("Dashboard", "Overdue and due requests", labels: ["Show All", "Show All Overdue Requests"], tools: ["get_dashboard", "list_deadlines", "search_requests"]),
        .init("Menu bar item", "Overdue, due this week and follow-ups due at a glance", labels: ["Open Custodian", "Open Request"],
              tools: ["get_dashboard", "list_deadlines", "search_requests"]),
        .init("Search", "Search everything", labels: ["Search Everything…"], tools: ["search_requests"]),
        .init("Request list", "Filter by status, agency, law, tag, place, date filed, fees and records received", labels: ["Clear Filters"],
              tools: ["search_requests", "run_report"]),
        .init("Request list", "Save, rename and delete smart lists", labels: ["Save Smart List", "Rename Smart List…", "Rename", "Delete Smart List…", "Delete Smart List"],
              userOnly: "A smart list is a saved view in the user's own sidebar. Assistants filter with search_requests and keep a reusable list of requests as a saved report (save_report)."),

        // Library
        .init("Agencies", "New agency, federal agencies", labels: ["New Agency", "Add Federal Agencies…"], tools: ["create_agency"]),
        .init("Agencies", "Edit an agency, including the days its offices are closed", tools: ["update_agency", "get_agency", "list_agencies"]),
        .init("Agencies", "Delete an agency", labels: ["Delete Agency", "Delete Agency…"], tools: ["remove_agency"]),
        .init("Agencies", "New, edit, delete contacts", labels: ["Delete Contact", "Delete Contact…"], tools: ["create_contact", "update_contact", "remove_contact", "list_contacts"]),
        .init("Workspaces", "New and edit workspaces", labels: ["New Workspace", "Edit Workspace…"], tools: ["create_workspace", "update_workspace", "list_workspaces"]),
        .init("Workspaces", "Delete a workspace and its requests", labels: ["Delete Workspace…", "Delete Workspace and "],
              userOnly: "Deletes every request in it for good; only the user can."),
        .init("Letters", "Templates: new, edit, duplicate, delete", labels: ["Delete Template"], tools: ["create_template", "update_template", "remove_template", "list_templates"]),
        .init("Agencies", "Blank forms on an agency's page: add, rename, move to another agency, delete",
              labels: ["Add Form…", "Form Details…", "Delete Form", "Delete Form…"], tools: ["add_form", "update_form", "remove_form", "list_forms"]),
        .init("Agencies", "Preview or open a blank form", labels: ["Quick Look", "Open Form"],
              userOnly: "Opening a file on screen is the user's. Assistants see which forms an agency has with list_forms."),

        // Printing
        .init("File menu, Request menu, request toolbar", "Print a request's case file, document index or fax or certified-mail cover sheet, or save it as a PDF",
              labels: ["Print Case File…", "Print Document Index…", "Print Fax or Mail Cover Sheet…", "Case File…", "Document Index…",
                       "Fax or Mail Cover Sheet…", "Save Case File as PDF…", "Save as PDF…", "Mark urgent"],
              tools: ["get_request"],
              userOnly: "Printing sends pages to the user's printer or saves a PDF where the user chooses. An assistant reads the same record with get_request."),
        .init("Documents", "Print a filed document with page stamps and page IDs", labels: ["Print with Page Stamps…"],
              userOnly: "Stamping prints a copy on the user's printer or saves it where the user chooses; the filed original is never changed."),
        .init("Settings → Printing", "Letterhead, logo, sender block, header and footer, page numbers, date stamp, confidentiality banner, watermark, page IDs, paper, margins, font, case-file contents and private-note redaction",
              labels: ["Print a letterhead on letters and reports", "Small logo in every page header", "Use my Requester details", "Leave the number off one-page printouts",
                       "Watermark", "Presets", "Stamp page IDs", "Next printout continues the numbering", "Summary", "Deadlines", "Timeline", "Correspondence list",
                       "Text of each email", "Documents on file", "Fees", "Exemptions and appeals", "My notes", "Withhold the text of private notes",
                       "Tags, workspace and assignee", "Reset Printing to Defaults"],
              userOnly: "How the user's printouts look, and what of their notes and tags may leave the Mac on paper, is the user's own choice."),
        .init("Print dialog", "Change confidentiality, watermark, page IDs, sections and paper for one print", labels: ["Page IDs (Bates)", "Letterhead", "Include correspondence text", "Include my notes", "Include tags and assignee"],
              userOnly: "The print dialog is the user's own, on their Mac."),

        // Settings
        .init("Settings → General, Requester, Requests, Notifications, Storage", "Everyday settings",
              labels: ["Enable deadline notifications", "A response is due soon", "A response is due today", "A response is overdue",
                       "A follow-up is due", "Show Custodian in the menu bar", "Link to files where they are instead of copying"],
              tools: ["get_settings", "update_settings"]),
        .init("Settings → Requester", "Other addresses that are mine, and rechecking saved mail as sent or received",
              labels: ["Recheck Saved Mail…", "Recheck "], tools: ["update_settings", "recompute_email_direction"]),
        .init("Settings → Requests", "Add, edit, delete statuses", labels: ["Edit Statuses…", "Counts as open", "Delete Status"], tools: ["list_statuses", "create_status", "update_status", "remove_status"]),
        .init("Settings → Notifications", "Reschedule notifications", labels: ["Reschedule All Notifications"], tools: ["update_settings"],
              userOnly: "Maintenance with no data in it; every assistant change already reschedules reminders."),
        .init("Settings → Notifications", "Let macOS show notifications", labels: ["Allow Notifications…", "Open Notification Settings…"],
              userOnly: "macOS asks the user, and only the user can answer."),
        .init("Request menu", "Verify files against their fingerprints and the timeline against its seals", labels: ["Verify Integrity…", "Verify Library Integrity…", "Copy Timeline Seal"], tools: ["verify_integrity"]),
        .init("Request menu", "Evidence packages", labels: ["Export Evidence Package…", "Open Encrypted Package…", "Encrypt with a passphrase", "Export…"],
              userOnly: "The package is written where the user chooses, and its passphrase is the user's."),
        .init("Request menu", "Appeal packets", labels: ["Export Appeal Packet…"],
              userOnly: "The packet is a PDF written where the user chooses. Assistants read the same record with get_request and run_report."),
        .init("Documents", "Clean copies and fingerprints", labels: ["Save a Copy Without Metadata…", "Copy SHA-256 Fingerprint"],
              userOnly: "The clean copy is written where the user chooses, and the fingerprint goes to the user's clipboard."),
        .init("Settings → Backup", "Back up and restore", labels: ["Back Up Now…", "Restore from Backup…", "Restore and Quit", "Encrypt backups with a passphrase", "Open Backup"],
              userOnly: "Backups are written where the user chooses, and restoring replaces the whole library."),
        .init("Settings → Agencies", "Refresh the federal directory from FOIA.gov", labels: ["Use Bundled Directory", "Save Key", "Remove Key"],
              userOnly: "Going online and storing an API key in the Keychain are the user's decisions."),
        .init("Settings → Privacy & Security", "App lock", labels: ["Require Touch ID or password to open Custodian", "Lock when the Mac sleeps or the screen locks", "Lock Now"], userOnly: "Security settings are the user's alone."),
        .init("Settings → Assistants", "Assistant access", userOnly: "Assistants can never change their own access."),
        .init("Custodian menu", "Updates", labels: ["Check for Updates…", "Check Now", "Check for updates automatically", "Download and install updates automatically"],
              userOnly: "Installing software is the user's decision."),
        .init("Help menu", "Setup Assistant", labels: ["Setup Assistant…"], tools: ["update_settings", "import_requests", "bulk_attach", "create_workspace"]),
        .init("App", "Quit, and the launch prompt to finish an interrupted import", labels: ["Quit Custodian"], userOnly: "Controls the app itself."),
    ]

    /// Every RequestWorkflowService step the app's screens call, with the
    /// tool that makes the same call (or why none does).
    static let workflowSteps: [String: String] = [
        "addFee": "add_fee", "addMilestone": "add_milestone", "addNote": "add_note",
        "archive": "archive_request", "unarchive": "archive_request",
        "attachFiles": "attach_file", "attachData": "attach_file", "linkEmail": "file_correspondence", "linkEmailFile": "file_correspondence",
        "changeStatus": "set_status", "markSubmitted": "set_status", "createRequest": "create_request", "duplicate": "duplicate_request",
        "delete": "user only: deleting requests and workspaces",
        "deleteAppeal": "remove_appeal", "deleteEvent": "remove_timeline_event", "deleteFee": "remove_fee", "deleteNote": "remove_note",
        "grantExtension": "grant_extension", "makeAttachment": "attach_file", "markAppealFiled": "update_appeal", "startAppeal": "add_appeal",
        "recordAppealDecision": "update_appeal", "withdrawAppeal": "update_appeal", "move": "move_to_workspace",
        "overrideDeadline": "update_request", "recordExemption": "add_exemption", "setExemptionOutcome": "update_exemption",
        "removeExemption": "remove_exemption", "recordResponse": "record_response", "removeAttachment": "remove_attachment",
        "removeEmail": "remove_email", "rescheduleNotifications": "(internal: every change reschedules)",
        "setFollowUpOverride": "set_follow_up", "snoozeFollowUp": "set_follow_up", "editDetails": "update_request",
        "setReferenceNumber": "update_request", "nextReferenceNumber": "create_request", "requestUsing": "(internal: reference numbers are unique)", "setAgencyReceivedDate": "update_request", "correctFiledDate": "update_request",
        "setLastReplyDate": "update_request", "changeAgency": "update_request", "changeLaw": "update_request",
        "correctLaw": "update_request", "recomputeDeadlines": "update_agency",
        "emailDirectionCorrections": "recompute_email_direction", "recomputeEmailDirections": "recompute_email_direction",
        "recordReply": "record_reply", "recordTolling": "record_tolling", "pauseClock": "pause_clock", "resumeClock": "resume_clock",
        "renameAttachment": "rename_attachment", "moveFiled": "move_attachment",
        "removeAttachmentKeepingFile": "remove_attachment", "removeEmailKeepingFile": "remove_email",
        "linkRequests": "link_requests", "removeLink": "unlink_requests", "recordRelease": "record_release",
        "updateRelease": "update_release", "deleteRelease": "remove_release", "logContact": "log_contact", "logFollowUp": "log_follow_up",
        "createBatch": "add_to_batch", "addAgencies": "add_to_batch", "addRequests": "add_to_batch", "groupIntoNewBatch": "add_to_batch",
        "removeFromBatch": "remove_from_batch", "markBatchSubmitted": "set_status", "unfiledRequests": "get_batch",
        "updateBatch": "user only: a batch's name and note", "deleteBatch": "user only: removing a batch",
    ]

    /// Every tool any entry names.
    static var coveredTools: Set<String> {
        Set(entries.flatMap(\.tools)).union(workflowSteps.values.filter { !$0.hasPrefix("user only") && !$0.hasPrefix("(") })
    }
}
