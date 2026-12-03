//
//  SidebarDestinationTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The sidebar's six fixed destinations, and the Go menu's ⌘1–⌘6 shortcuts
//  that follow the sidebar's own order and reach every one of them.
//

import Foundation
import Testing
@testable import Custodian

@MainActor
@Suite("Sidebar destinations")
struct SidebarDestinationTests {
    @Test("The sidebar has six fixed destinations, each listed once")
    func sixDestinations() {
        #expect(SidebarItem.fixedDestinations == [.dashboard, .allRequests, .documents, .reports, .agencies, .letters])
        #expect(Set(SidebarItem.fixedDestinations).count == SidebarItem.fixedDestinations.count)
        #expect(SidebarItem.fixedDestinations.map(\.title) == ["Dashboard", "All Requests", "Documents", "Reports", "Agencies", "Letters"])
        #expect(Set(SidebarItem.fixedDestinations.map(\.systemImage)).count == 6, "Every destination has its own symbol")
    }

    @Test("⌘1–⌘6 count down the sidebar from Dashboard")
    func shortcutsFollowSidebarOrder() {
        let digits = SidebarItem.fixedDestinations.compactMap(\.goShortcutDigit)
        #expect(digits == Array("123456"), "Every fixed destination has a shortcut")
        #expect(SidebarItem.dashboard.goShortcutDigit == "1")
        #expect(SidebarItem.allRequests.goShortcutDigit == "2")
        #expect(SidebarItem.documents.goShortcutDigit == "3")
        #expect(SidebarItem.reports.goShortcutDigit == "4")
        #expect(SidebarItem.agencies.goShortcutDigit == "5")
        #expect(SidebarItem.letters.goShortcutDigit == "6")
        #expect(SidebarItem.archive.goShortcutDigit == nil)
    }

    @Test("Workspaces are not fixed destinations and have no shortcut")
    func workspacesAreNotFixed() {
        let workspace = SidebarItem.workspace(Workspace(name: "Police"))
        #expect(!SidebarItem.fixedDestinations.contains(workspace))
        #expect(workspace.goShortcutDigit == nil)
        #expect(workspace.title == "Police")
    }
}
