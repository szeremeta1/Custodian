//
//  LockCurtain.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  What the per-window lock gate can't reach. A sheet is a window of its
//  own, attached above the window it belongs to, so a sheet that is open
//  when the app locks (the idle timer firing over a half-written request)
//  would sit in front of the lock screen showing everything in it. While
//  the app is locked the curtain covers every sheet with the lock screen
//  and closes the Quick Look panel; unlocking lifts it and the sheet is
//  exactly as it was left.
//

import AppKit
import Quartz
import SwiftUI

@MainActor
final class LockCurtain {
    private let environment: AppEnvironment
    private var covers: [ObjectIdentifier: NSView] = [:]
    private var windowObserver: (any NSObjectProtocol)?

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    /// Follows the lock from now on. Called once by the app.
    func start() {
        guard windowObserver == nil else { return }
        // A sheet can also appear while the app is already locked (a
        // window restored at launch): cover it when it shows up.
        windowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.update() }
        }
        track()
    }

    /// Re-arms after every change to the lock.
    private func track() {
        withObservationTracking {
            _ = environment.appLock.isLocked
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.update()
                self?.track()
            }
        }
        update()
    }

    private func update() {
        if environment.appLock.isLocked {
            for window in NSApplication.shared.windows where window.sheetParent != nil {
                cover(window)
            }
            if QLPreviewPanel.sharedPreviewPanelExists(), QLPreviewPanel.shared().isVisible {
                QLPreviewPanel.shared().orderOut(nil)
            }
        } else {
            for cover in covers.values {
                cover.removeFromSuperview()
            }
            covers.removeAll()
        }
    }

    private func cover(_ window: NSWindow) {
        let id = ObjectIdentifier(window)
        // The sheet's own content view is SwiftUI's hosting view, which
        // lays out and draws over anything added inside it. The frame view
        // around it takes a plain subview and clips it to the sheet's
        // rounded corners.
        guard covers[id] == nil, let frame = window.contentView?.superview else { return }
        let cover = NSHostingView(rootView: LockScreenView().environment(environment))
        // The cover takes the sheet's size; it never asks for its own.
        cover.sizingOptions = []
        cover.frame = frame.bounds
        cover.autoresizingMask = [.width, .height]
        frame.addSubview(cover, positioned: .above, relativeTo: nil)
        // Keystrokes go to the cover, not to the fields underneath.
        window.makeFirstResponder(cover)
        covers[id] = cover
    }
}
