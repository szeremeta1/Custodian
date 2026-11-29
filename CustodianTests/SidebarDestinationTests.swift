//
//  SidebarDestinationTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The Go menu's ⌘1–⌘9 shortcuts follow the sidebar's own order and reach
//  every fixed destination.
//

import Foundation
import Testing
@testable import Custodian

@MainActor
@Suite("Sidebar destinations")
struct SidebarDestinationTests {
    @Test("Sections list every fixed destination once, in sidebar order")
    func sectionsCoverEveryDestination() {
        let bySection = SidebarSection.allCases.flatMap { SidebarItem.destinations(in: $0) }
        #expect(bySection == SidebarItem.fixedDestinations)
        #expect(Set(SidebarItem.fixedDestinations).count == SidebarItem.fixedDestinations.count)
    }

    @Test("⌘1–⌘9 count down the sidebar from Dashboard")
    func shortcutsFollowSidebarOrder() {
        let digits = SidebarItem.fixedDestinations.compactMap(\.goShortcutDigit)
        #expect(digits == Array("123456789"))
        #expect(SidebarItem.dashboard.goShortcutDigit == "1")
        #expect(SidebarItem.allRequests.goShortcutDigit == "2")
        #expect(SidebarItem.search.goShortcutDigit == "4")
        #expect(SidebarItem.contacts.goShortcutDigit == "7")
        #expect(SidebarItem.templates.goShortcutDigit == "9")
        #expect(SidebarItem.forms.goShortcutDigit == nil)
    }

    @Test("Workspaces have no section and no shortcut")
    func workspacesAreNotFixed() {
        let workspace = SidebarItem.workspace(Workspace(name: "Police"))
        #expect(workspace.section == nil)
        #expect(workspace.goShortcutDigit == nil)
        #expect(workspace.title == "Police")
    }
}
