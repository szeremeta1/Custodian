//
//  AppState.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Window-level navigation and presentation state. Kept separate from
//  AppEnvironment (services) so future multi-window support means one
//  AppState per window over a shared environment.
//

import Foundation
import SwiftData
import SwiftUI

/// Sidebar destinations. Workspaces are first-class sidebar items.
nonisolated enum SidebarItem: Hashable {
    case dashboard
    case allRequests
    /// Archived requests. Not a fixed destination: the sidebar shows it
    /// only while something is archived, as Notes does Recently Deleted.
    case archive
    case documents
    case reports
    case agencies
    case contacts
    case generator
    case templates
    case forms
    case workspace(Workspace)
    /// A saved filter over every unarchived request (`SmartList.id`).
    case smartList(UUID)
}

@MainActor
@Observable
final class AppState {
    var sidebarSelection: SidebarItem? = .dashboard

    // Per-section selections
    /// Every request selected in the request list (⌘- and ⇧-click).
    var selectedRequests: Set<RecordsRequest> = []

    /// The one selected request, or nil when none or several are selected.
    /// Setting it replaces the whole selection.
    var selectedRequest: RecordsRequest? {
        get { selectedRequests.count == 1 ? selectedRequests.first : nil }
        set { selectedRequests = newValue.map { [$0] } ?? [] }
    }

    var selectedAgency: Agency?
    var selectedContact: Contact?
    var selectedTemplate: RequestTemplate?
    var selectedForm: FormTemplate?

    /// The request the Generator should compose for (set by "Generate" on a
    /// request; cleared when the user picks a different subject).
    var selectedRequestForGeneration: RecordsRequest?

    // List state
    /// What the request list is narrowed to: the filter bar's criteria,
    /// the quick filter and the search field. A smart list loads its own
    /// when selected.
    var requestFilter = RequestFilter()

    // Section models
    let documentLibrary = DocumentLibraryModel()
    var selectedReport: ReportSelection? = .statistics
    /// The report builder inspector beside a report.
    var isReportBuilderPresented = false

    // Presentation
    var isCommandPalettePresented = false
    var isNewRequestPresented = false
    var isImportPresented = false
    /// Files the Import sheet starts with: dropped on the window or the
    /// Dock icon, or handed over by Shortcuts.
    var pendingImportURLs: [URL] = []
    /// An import a quit interrupted, offered to carry on at launch.
    var interruptedImport: ImportBatch?
    /// The interrupted import the Import sheet is carrying on.
    var importToResume: ImportBatch?
    var isSetupAssistantPresented = false
    var isExportPresented = false
    /// Verify Library Integrity, from the File menu.
    var isVerifyingFiles = false
    var workspaceBeingEdited: Workspace?
    var isCreatingWorkspace = false
    var isInspectorPresented = true
    /// The pane the Settings window shows. Set it before opening Settings
    /// to land on a particular pane.
    var settingsPane = SettingsPane.launchDefault

    /// The workspace scoping the current request list, if any.
    var selectedWorkspace: Workspace? {
        if case .workspace(let workspace) = sidebarSelection {
            return workspace
        }
        return nil
    }

    /// The smart list scoping the current request list, if any.
    var selectedSmartListID: UUID? {
        if case .smartList(let id) = sidebarSelection {
            return id
        }
        return nil
    }

    /// Keeps the list filter in step with the sidebar: a smart list brings
    /// its saved filter, and leaving one clears it, so All Requests and
    /// workspaces don't open narrowed to the list just left. Moving among
    /// All Requests, workspaces and the archive keeps the filter in use.
    func sidebarSelectionChanged(from old: SidebarItem?, to new: SidebarItem?, smartList: (UUID) -> SmartList?) {
        if case .smartList(let id) = new {
            if let list = smartList(id) {
                requestFilter = list.filter
            } else {
                // The list was deleted (or never restored): show everything.
                requestFilter = RequestFilter()
                sidebarSelection = .allRequests
            }
        } else if case .smartList = old {
            requestFilter = RequestFilter()
        }
    }

    /// Opens the Import sheet, optionally with files to bring in.
    func startImport(_ urls: [URL] = []) {
        pendingImportURLs = urls
        isImportPresented = true
    }

    func resumeImport(_ batch: ImportBatch) {
        importToResume = batch
        isImportPresented = true
    }

    /// Navigates to a request from anywhere (search, dashboard, palette).
    /// An archived request opens in Archived, the one list that shows it.
    func open(_ request: RecordsRequest) {
        if request.isArchived {
            sidebarSelection = .archive
        } else if let workspace = request.workspace {
            sidebarSelection = .workspace(workspace)
        } else {
            sidebarSelection = .allRequests
        }
        selectedRequest = request
        isCommandPalettePresented = false
    }

    /// Drops requests about to be deleted from every selection, so no view
    /// keeps a reference to a dead model.
    func deselect(where isDoomed: (RecordsRequest) -> Bool) {
        selectedRequests = selectedRequests.filter { !isDoomed($0) }
        if let generating = selectedRequestForGeneration, isDoomed(generating) {
            selectedRequestForGeneration = nil
        }
    }

    /// Clears any selection whose model no longer exists, e.g. after Undo
    /// takes back the request, agency or workspace that was selected.
    func dropDeletedSelections() {
        func gone(_ model: some PersistentModel) -> Bool { model.isDeleted || model.modelContext == nil }
        deselect(where: gone)
        if let agency = selectedAgency, gone(agency) { selectedAgency = nil }
        if let contact = selectedContact, gone(contact) { selectedContact = nil }
        if let template = selectedTemplate, gone(template) { selectedTemplate = nil }
        if let form = selectedForm, gone(form) { selectedForm = nil }
        if let workspace = selectedWorkspace, gone(workspace) { sidebarSelection = .allRequests }
        if let workspace = workspaceBeingEdited, gone(workspace) { workspaceBeingEdited = nil }
    }

    func open(_ agency: Agency) {
        sidebarSelection = .agencies
        selectedAgency = agency
        isCommandPalettePresented = false
    }

    func open(_ contact: Contact) {
        sidebarSelection = .contacts
        selectedContact = contact
        isCommandPalettePresented = false
    }
}
