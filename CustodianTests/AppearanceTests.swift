//
//  AppearanceTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Settings → Appearance maps to an app-wide NSAppearance, and System
//  clears the override instead of leaving the last forced look in place.
//

import AppKit
import Testing
@testable import Custodian

@MainActor
@Suite("Appearance")
struct AppearanceTests {
    @Test("Light and Dark force aqua and darkAqua; System follows the Mac")
    func appearanceNames() {
        #expect(AppearanceOption.system.appearanceName == nil)
        #expect(AppearanceOption.light.appearanceName == .aqua)
        #expect(AppearanceOption.dark.appearanceName == .darkAqua)
    }

    @Test("Choosing System after Dark removes the app-wide override")
    func systemClearsOverride() {
        let application = NSApplication.shared
        let original = application.appearance
        defer { application.appearance = original }

        AppearanceOption.dark.apply(to: application)
        #expect(application.appearance?.name == .darkAqua)
        AppearanceOption.system.apply(to: application)
        #expect(application.appearance == nil)
    }
}
