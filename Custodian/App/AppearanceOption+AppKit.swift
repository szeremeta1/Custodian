//
//  AppearanceOption+AppKit.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Applies Settings → Appearance to the whole app. It sets
//  `NSApp.appearance` rather than `.preferredColorScheme` on one window's
//  root view: that reaches the Settings window, sheets, alerts and open
//  panels too, and choosing System again really returns to the system look
//  (a nil `preferredColorScheme` leaves the last forced scheme in place).
//

import AppKit

extension AppearanceOption {
    /// The app-wide appearance to force, or nil to follow the system.
    var appearanceName: NSAppearance.Name? {
        switch self {
        case .system: nil
        case .light: .aqua
        case .dark: .darkAqua
        }
    }

    /// Makes this option the appearance of every window in the app.
    func apply(to application: NSApplication) {
        application.appearance = appearanceName.flatMap(NSAppearance.init(named:))
    }
}
