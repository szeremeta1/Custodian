//
//  NavigationRestorationTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The sidebar section, workspace and selected request survive a relaunch,
//  and anything deleted in between restores to nothing.
//

import Foundation
import SwiftData
import Testing
@testable import Custodian

@MainActor
@Suite("Navigation restoration")
struct NavigationRestorationTests {
    private let container = PersistenceController.makeInMemoryContainer()
    private var context: ModelContext { container.mainContext }

    @Test("Every fixed destination round-trips through its key")
    func fixedDestinations() {
        for item in SidebarItem.fixedDestinations {
            let key = NavigationRestoration.key(for: item)
            #expect(NavigationRestoration.sidebarItem(forKey: key, context: context) == item)
        }
    }

    @Test("A workspace round-trips; a deleted one restores to nothing")
    func workspace() throws {
        let workspace = Workspace(name: "Police")
        context.insert(workspace)
        try context.save()

        let key = NavigationRestoration.key(for: .workspace(workspace))
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: context) == .workspace(workspace))

        context.delete(workspace)
        try context.save()
        #expect(NavigationRestoration.sidebarItem(forKey: key, context: context) == nil)
    }

    @Test("A window left on a merged section reopens where its content went")
    func mergedSections() {
        #expect(NavigationRestoration.sidebarItem(forKey: "contacts", context: context) == .agencies)
        #expect(NavigationRestoration.sidebarItem(forKey: "generator", context: context) == .letters)
        #expect(NavigationRestoration.sidebarItem(forKey: "templates", context: context) == .letters)
        #expect(NavigationRestoration.key(for: .letters) == "letters")
    }

    @Test("Unknown keys restore to nothing")
    func unknownKey() {
        #expect(NavigationRestoration.sidebarItem(forKey: "inbox", context: context) == nil)
        #expect(NavigationRestoration.sidebarItem(forKey: "workspace:not-base64", context: context) == nil)
    }

    @Test("A request is found by its identity, not its store row")
    func request() throws {
        let request = RecordsRequest(title: "Body-camera policy")
        context.insert(request)
        try context.save()

        #expect(NavigationRestoration.request(uid: request.uid.uuidString, context: context) == request)
        #expect(NavigationRestoration.request(uid: UUID().uuidString, context: context) == nil)
        #expect(NavigationRestoration.request(uid: "garbage", context: context) == nil)
    }
}
