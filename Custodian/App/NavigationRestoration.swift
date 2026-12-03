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
    private static let smartListPrefix = "smart-list:"

    /// Keys of sections since merged into another, and where each one's
    /// content went, so a window last left on one reopens there instead
    /// of on the Dashboard.
    private static let mergedSections: [String: SidebarItem] = [
        "contacts": .agencies,
        "generator": .letters,
        "templates": .letters,
    ]

    // MARK: Sidebar

    /// A stable string for a sidebar selection.
    static func key(for item: SidebarItem) -> String {
        switch item {
        case .dashboard: "dashboard"
        case .allRequests: "all-requests"
        case .archive: "archive"
        case .documents: "documents"
        case .reports: "reports"
        case .agencies: "agencies"
        case .letters: "letters"
        case .workspace(let workspace):
            if let data = try? JSONEncoder().encode(workspace.persistentModelID) {
                workspacePrefix + data.base64EncodedString()
            } else {
                "all-requests"
            }
        case .smartList(let id):
            smartListPrefix + id.uuidString
        }
    }

    /// The sidebar selection a stored key names, or nil when it names
    /// nothing: an unknown key (such as a section a later version
    /// removed), or a workspace or smart list since deleted. A section
    /// merged into another restores to the one that took it in.
    static func sidebarItem(forKey key: String, context: ModelContext, smartLists: [SmartList] = []) -> SidebarItem? {
        if key.hasPrefix(smartListPrefix) {
            guard let id = UUID(uuidString: String(key.dropFirst(smartListPrefix.count))),
                  smartLists.contains(where: { $0.id == id }) else { return nil }
            return .smartList(id)
        }
        if key.hasPrefix(workspacePrefix) {
            guard let data = Data(base64Encoded: String(key.dropFirst(workspacePrefix.count))),
                  let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
            let descriptor = FetchDescriptor<Workspace>(predicate: #Predicate { $0.persistentModelID == id })
            return (try? context.fetch(descriptor).first).map(SidebarItem.workspace)
        }
        if let successor = mergedSections[key] {
            return successor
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
