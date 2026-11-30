//
//  CustodianAppDelegate.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Files dropped on the Dock icon (or opened with Custodian from Finder)
//  start an import. They can arrive before the window exists, so they
//  wait here until it does.
//

import AppKit

@MainActor
final class CustodianAppDelegate: NSObject, NSApplicationDelegate {
    private weak var appState: AppState?
    private var waiting: [URL] = []

    func application(_ application: NSApplication, open urls: [URL]) {
        waiting += urls.filter(\.isFileURL)
        if let appState { deliverOpenedFiles(to: appState) }
    }

    func deliverOpenedFiles(to appState: AppState) {
        self.appState = appState
        guard !waiting.isEmpty else { return }
        appState.startImport(waiting)
        waiting = []
    }
}
