//
//  SidebarDestinations.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The fixed sidebar destinations, their titles, symbols and ⌘-digit
//  shortcuts. The sidebar and the Go menu both read this one list, so the
//  shortcuts always count down the sidebar the way Mail and Finder do.
//  Workspaces and smart lists are the user's own rows and sit below them.
//

import Foundation
import SwiftData

extension SidebarItem {
    /// Every fixed destination, in the order the sidebar shows them: one
    /// block at the top, above smart lists and workspaces.
    static let fixedDestinations: [SidebarItem] = [
        .dashboard, .allRequests, .documents, .reports, .agencies, .letters,
    ]

    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .allRequests: "All Requests"
        case .archive: "Archive"
        case .documents: "Documents"
        case .reports: "Reports"
        case .agencies: "Agencies"
        case .letters: "Letters"
        case .workspace(let workspace): workspace.displayName
        // The list's own name lives in the settings; the sidebar and the
        // request list show that.
        case .smartList: "Smart List"
        case .batch(let batch): batch.displayName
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
        case .letters: "doc.text"
        case .workspace(let workspace): workspace.iconSystemName
        case .smartList: Self.smartListSystemImage
        case .batch: Self.batchSystemImage
        }
    }

    /// The symbol every smart list carries, as smart mailboxes do in Mail.
    static let smartListSystemImage = "folder.badge.gearshape"

    /// The symbol every batch carries: a stack of trays, one per agency.
    static let batchSystemImage = "tray.2"

    /// "1"…"9" for the first nine fixed destinations (⌘1–⌘6 in the Go
    /// menu today); nil for the rest and for workspaces.
    var goShortcutDigit: Character? {
        guard let index = Self.fixedDestinations.firstIndex(of: self), index < 9 else { return nil }
        return Character(String(index + 1))
    }
}

// MARK: - Request lists

extension SidebarItem {
    /// Whether the request list for this sidebar item shows `request`:
    /// Archived shows archived requests only; All Requests, workspaces,
    /// batches and smart lists show everything else (a smart list then
    /// narrows it with its filter). Destinations without a request list fall
    /// back to All Requests, as the content column does.
    @MainActor
    func listIncludes(_ request: RecordsRequest) -> Bool {
        switch self {
        case .archive:
            request.isArchived
        case .workspace(let workspace):
            !request.isArchived && request.workspace?.persistentModelID == workspace.persistentModelID
        case .batch(let batch):
            !request.isArchived && request.batch?.persistentModelID == batch.persistentModelID
        default:
            !request.isArchived
        }
    }
}
