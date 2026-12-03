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
    private static let batchPrefix = "batch:"

    /// Where the content of a section since merged into another went, so
    /// a window last left on one reopens there instead of on the
    /// Dashboard. Nil for every other key.
    private static func successor(ofMergedSection key: String) -> SidebarItem? {
        switch key {
        case "contacts": .agencies
        case "generator", "templates": .letters
        default: nil
        }
    }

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
        case .batch(let batch):
            batchPrefix + batch.uid.uuidString
        }
    }

    /// The sidebar selection a stored key names, or nil when it names
    /// nothing: an unknown key (such as a section a later version
    /// removed), or a workspace, smart list or batch since deleted. A section
    /// merged into another restores to the one that took it in.
    static func sidebarItem(forKey key: String, context: ModelContext, smartLists: [SmartList] = []) -> SidebarItem? {
        if key.hasPrefix(smartListPrefix) {
            guard let id = UUID(uuidString: String(key.dropFirst(smartListPrefix.count))),
                  smartLists.contains(where: { $0.id == id }) else { return nil }
            return .smartList(id)
        }
        if key.hasPrefix(batchPrefix) {
            guard let uid = UUID(uuidString: String(key.dropFirst(batchPrefix.count))) else { return nil }
            return context.batch(withUID: uid).map(SidebarItem.batch)
        }
        if key.hasPrefix(workspacePrefix) {
            guard let data = Data(base64Encoded: String(key.dropFirst(workspacePrefix.count))),
                  let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
            let descriptor = FetchDescriptor<Workspace>(predicate: #Predicate { $0.persistentModelID == id })
            return (try? context.fetch(descriptor).first).map(SidebarItem.workspace)
        }
        if let successor = successor(ofMergedSection: key) {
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
