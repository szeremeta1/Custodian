//
//  NavigationRestoration.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns the window's place in the app (sidebar section or workspace, and
//  the selected request) into strings the window can keep in scene
//  storage, and back again on relaunch. Anything that no longer exists
//  restores to nothing rather than to a dead model.
//

import Foundation
import SwiftData

enum NavigationRestoration {
    private static let workspacePrefix = "workspace:"

    // MARK: Sidebar

    /// A stable string for a sidebar selection.
    static func key(for item: SidebarItem) -> String {
        switch item {
        case .dashboard: "dashboard"
        case .allRequests: "all-requests"
        case .archive: "archive"
        case .documents: "documents"
        case .search: "search"
        case .reports: "reports"
        case .agencies: "agencies"
        case .contacts: "contacts"
        case .generator: "generator"
        case .templates: "templates"
        case .forms: "forms"
        case .workspace(let workspace):
            if let data = try? JSONEncoder().encode(workspace.persistentModelID) {
                workspacePrefix + data.base64EncodedString()
            } else {
                "all-requests"
            }
        }
    }

    /// The sidebar selection a stored key names, or nil when it names
    /// nothing (an unknown key, or a workspace since deleted).
    static func sidebarItem(forKey key: String, context: ModelContext) -> SidebarItem? {
        if key.hasPrefix(workspacePrefix) {
            guard let data = Data(base64Encoded: String(key.dropFirst(workspacePrefix.count))),
                  let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
            let descriptor = FetchDescriptor<Workspace>(predicate: #Predicate { $0.persistentModelID == id })
            return (try? context.fetch(descriptor).first).map(SidebarItem.workspace)
        }
        return (SidebarItem.fixedDestinations + [.archive]).first { self.key(for: $0) == key }
    }

    // MARK: Request

    /// The request with this identity, or nil when it no longer exists.
    static func request(uid: String, context: ModelContext) -> RecordsRequest? {
        guard let uid = UUID(uuidString: uid) else { return nil }
        var descriptor = FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }
}
