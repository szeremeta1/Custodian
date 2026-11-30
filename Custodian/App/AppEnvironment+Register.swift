//
//  AppEnvironment+Register.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Where the records register and the Hub live on this Mac. Both are
//  chosen once by the user (the sandbox only grants what an open panel
//  hands over) and remembered as security-scoped bookmarks, so the
//  register can be re-synced on every launch and Hub files opened from a
//  request without asking again.
//

import AppKit
import Foundation
import OSLog
import SwiftData

nonisolated enum RecordsRegisterSyncError: Error, LocalizedError {
    case noRegisterChosen
    case registerUnavailable

    var errorDescription: String? {
        switch self {
        case .noRegisterChosen:
            "Choose the records register (REGISTER.csv) in Settings → Register first."
        case .registerUnavailable:
            "The records register can't be opened. It may have moved — choose it again in Settings → Register."
        }
    }
}

/// A user-chosen file or folder whose security scope is open: the
/// bookmark it was resolved from and the URL it resolved to.
struct SecurityScopedLocation {
    var bookmark: Data
    var url: URL
}

extension AppEnvironment {
    private static let registerLogger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Register")

    // MARK: Bookmarks

    static func securityScopedBookmark(for url: URL) throws -> Data {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return try url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    /// Resolves a stored bookmark and opens access for the app's lifetime,
    /// once per chosen location. Every start of a security scope must be
    /// balanced by a stop or the sandbox leaks a kernel resource, and these
    /// properties are read on every Settings redraw and every Hub lookup,
    /// so the open scope is kept and reused. Choosing a different location
    /// closes the old scope. A stale bookmark is refreshed in place.
    private func resolveBookmark(_ data: Data?, role: String, refresh: (Data) -> Void) -> URL? {
        guard let data else {
            closeSecurityScope(role: role)
            return nil
        }
        if let open = openSecurityScopes[role], open.bookmark == data {
            return open.url
        }
        closeSecurityScope(role: role)
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        guard url.startAccessingSecurityScopedResource() else { return url }
        var bookmark = data
        if stale, let fresh = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
            bookmark = fresh
            refresh(fresh)
        }
        openSecurityScopes[role] = SecurityScopedLocation(bookmark: bookmark, url: url)
        return url
    }

    private func closeSecurityScope(role: String) {
        openSecurityScopes.removeValue(forKey: role)?.url.stopAccessingSecurityScopedResource()
    }

    var registerFileURL: URL? {
        resolveBookmark(settings.registerFileBookmark, role: "register") { settings.registerFileBookmark = $0 }
    }

    var hubFolderURL: URL? {
        resolveBookmark(settings.hubFolderBookmark, role: "hub") { settings.hubFolderBookmark = $0 }
    }

    // MARK: Sync

    /// Reads the chosen register and syncs it into the library.
    @discardableResult
    func syncRecordsRegister(now: Date = .now) throws -> RegisterSyncReport {
        guard settings.registerFileBookmark != nil else { throw RecordsRegisterSyncError.noRegisterChosen }
        guard let url = registerFileURL, let data = try? Data(contentsOf: url) else {
            throw RecordsRegisterSyncError.registerUnavailable
        }
        let entries = try RecordsRegister.parse(csv: String(decoding: data, as: UTF8.self))
        let context = modelContainer.mainContext
        let report = RegisterSyncService(deadlineEngine: deadlineEngine, statusCatalog: statusCatalog)
            .sync(entries, context: context, now: now)
        workflow.rescheduleNotifications(context: context)

        var summary = report.summary
        if !report.unregisteredTitles.isEmpty {
            summary += "; \(report.unregisteredTitles.count) request(s) in Custodian are not in the register"
        }
        settings.lastRegisterSyncDate = now
        settings.lastRegisterSyncSummary = summary
        Self.registerLogger.info("Register sync: \(summary, privacy: .public)")
        return report
    }

    /// Launch-time sync, when the user has chosen a register and left
    /// automatic sync on. Failures are logged, never surfaced at launch.
    func autoSyncRecordsRegisterIfNeeded() {
        guard settings.registerAutoSync, settings.registerFileBookmark != nil else { return }
        do {
            try syncRecordsRegister()
        } catch {
            Self.registerLogger.error("Automatic register sync failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Hub files

    /// A Hub-relative path ("Investigations/…/") as a URL under the chosen
    /// Hub folder, or nil when no Hub folder is set.
    func hubURL(forRelativePath path: String) -> URL? {
        guard let root = hubFolderURL else { return nil }
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        return root.appending(path: trimmed, directoryHint: path.hasSuffix("/") ? .isDirectory : .inferFromPath)
    }

    /// Opens a Hub file or folder in Finder. Returns false when it can't be found.
    @discardableResult
    func revealHubPath(_ path: String) -> Bool {
        guard let url = hubURL(forRelativePath: path),
              FileManager.default.fileExists(atPath: url.path) else { return false }
        var isDirectory: ObjCBool = false
        FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory)
        if isDirectory.boolValue {
            NSWorkspace.shared.open(url)
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
        return true
    }
}
