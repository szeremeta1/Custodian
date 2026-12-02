//
//  SidebarDestinations.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The fixed sidebar destinations, their titles, symbols and ⌘-digit
//  shortcuts. The sidebar and the Go menu both read this one list, so the
//  shortcuts always count down the sidebar the way Mail and Finder do.
//  Workspaces and smart lists are the user's own rows and sit between the
//  fixed sections.
//

import Foundation
import SwiftData

/// The sidebar groups that hold fixed destinations.
nonisolated enum SidebarSection: CaseIterable, Sendable {
    case library
    case directory
    case authoring

    /// Section header, or nil for the untitled top section.
    var title: String? {
        switch self {
        case .library: nil
        case .directory: "Directory"
        case .authoring: "Authoring"
        }
    }
}

extension SidebarItem {
    /// Every fixed destination, in the order the sidebar shows them.
    /// Workspaces sit between Library and Directory and are not listed.
    static let fixedDestinations: [SidebarItem] = [
        .dashboard, .allRequests, .documents, .reports,
        .agencies, .contacts,
        .generator, .templates, .forms,
    ]

    /// The fixed destinations in one sidebar section, in sidebar order.
    static func destinations(in section: SidebarSection) -> [SidebarItem] {
        fixedDestinations.filter { $0.section == section }
    }

    var section: SidebarSection? {
        switch self {
        case .dashboard, .allRequests, .documents, .reports, .archive: .library
        case .agencies, .contacts: .directory
        case .generator, .templates, .forms: .authoring
        case .workspace, .smartList: nil
        }
    }

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .allRequests: "All Requests"
        case .archive: "Archive"
        case .documents: "Documents"
        case .reports: "Reports"
        case .agencies: "Agencies"
        case .contacts: "Contacts"
        case .generator: "Generator"
        case .templates: "Templates"
        case .forms: "Forms"
        case .workspace(let workspace): workspace.displayName
        // The list's own name lives in the settings; the sidebar and the
        // request list show that.
        case .smartList: "Smart List"
        }
    }

    var systemImage: String {
        switch self {
        case .dashboard: "gauge.medium"
        case .allRequests: "tray.full"
        case .archive: "archivebox"
        case .documents: "square.grid.2x2"
        case .reports: "chart.bar.doc.horizontal"
        case .agencies: "building.2"
        case .contacts: "person.2"
        case .generator: "wand.and.stars"
        case .templates: "doc.on.doc"
        case .forms: "doc.badge.gearshape"
        case .workspace(let workspace): workspace.iconSystemName
        case .smartList: Self.smartListSystemImage
        }
    }

    /// The symbol every smart list carries, as smart mailboxes do in Mail.
    static let smartListSystemImage = "folder.badge.gearshape"

    /// "1"…"9" for the first nine fixed destinations (⌘1–⌘9 in the Go
    /// menu); nil for the rest and for workspaces.
    var goShortcutDigit: Character? {
        guard let index = Self.fixedDestinations.firstIndex(of: self), index < 9 else { return nil }
        return Character(String(index + 1))
    }
}

// MARK: - Request lists

extension SidebarItem {
    /// Whether the request list for this sidebar item shows `request`:
    /// Archived shows archived requests only; All Requests, workspaces and
    /// smart lists show everything else (a smart list then narrows it
    /// with its filter). Destinations without a request list fall
    /// back to All Requests, as the content column does.
    @MainActor
    func listIncludes(_ request: RecordsRequest) -> Bool {
        switch self {
        case .archive:
            request.isArchived
        case .workspace(let workspace):
            !request.isArchived && request.workspace?.persistentModelID == workspace.persistentModelID
        default:
            !request.isArchived
        }
    }
}
