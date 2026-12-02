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
import OSLog
import Quartz
import SwiftUI

@MainActor
final class LockCurtain {
    private let environment: AppEnvironment
    private var covers: [ObjectIdentifier: NSView] = [:]
    private var windowObserver: (any NSObjectProtocol)?
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "AppLock")

    init(environment: AppEnvironment) {
        self.environment = environment
    }

    /// Follows the lock from now on. Called once by the app.
    func start() {
        guard windowObserver == nil else { return }
        logger.notice("curtain started")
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
        let windows = NSApplication.shared.windows
        logger.notice("curtain locked=\(self.environment.appLock.isLocked) windows=\(windows.count) sheets=\(windows.filter { $0.sheetParent != nil }.count) attached=\(windows.filter { $0.attachedSheet != nil }.count)")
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
        logger.notice("curtain cover window=\(String(describing: type(of: window)), privacy: .public) content=\(String(describing: window.contentView.map { type(of: $0) }), privacy: .public)")
        guard covers[id] == nil, let content = window.contentView else { return }
        let cover = NSHostingView(rootView: LockScreenView().environment(environment))
        cover.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(cover, positioned: .above, relativeTo: nil)
        NSLayoutConstraint.activate([
            cover.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            cover.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            cover.topAnchor.constraint(equalTo: content.topAnchor),
            cover.bottomAnchor.constraint(equalTo: content.bottomAnchor),
        ])
        // Keystrokes go to the cover, not to the fields underneath.
        window.makeFirstResponder(cover)
        covers[id] = cover
    }
}
