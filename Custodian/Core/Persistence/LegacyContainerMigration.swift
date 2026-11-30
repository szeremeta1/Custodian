//
//  LegacyContainerMigration.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  One-time move to the new bundle identifier. Builds up to 1.1 (2) were
//  `aszeremeta.Custodian`; from 1.1 (4) the app is `aszeremeta.CustodianApp`,
//  so macOS gives it a new, empty sandbox container. On first launch, before
//  the ModelContainer opens, this copies the old container's library (the
//  SwiftData store, Custodian/Attachments and the rest of Custodian/) and
//  its settings into the new container.
//
//  The old container is only read (a read-only sandbox exception in
//  Custodian.entitlements), never changed, so the old copy of the library
//  stays as it was. If the old app is still running, or a copy fails, the
//  attempt is retried on the next launch (at most `maximumAttempts` times);
//  whatever the new container held by then is kept in a
//  PreMigration-<timestamp> safety folder rather than overwritten.
//
//  Not carried over: security-scoped bookmarks (linked attachments, the
//  register file) belong to the old app and must be chosen again, and
//  nothing in the old iCloud container moves to the new one.
//

import AppKit
import Foundation
import OSLog
import SQLite3

nonisolated enum LegacyContainerMigration {
    /// The identifier builds up to 1.1 (2) shipped with.
    static let legacyBundleIdentifier = "aszeremeta.Custodian"
    /// UserDefaults key holding the migration's state (`State`).
    static let stateKey = "legacyContainerMigration.state"
    /// UserDefaults key counting attempts that copied nothing.
    static let attemptsKey = "legacyContainerMigration.attempts"
    static let maximumAttempts = 3
    static let stagingDirectoryName = "LegacyMigration-Staging"
    static let safetyDirectoryPrefix = "PreMigration-"

    private static let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Migration")

    enum State: String {
        /// Copied, or given up after `maximumAttempts`: never runs again.
        case done
        /// The last attempt couldn't copy; try again on next launch.
        case retry
    }

    enum Outcome: Equatable, Sendable {
        /// Nothing to do: already migrated, no old library, or the new
        /// container already holds a library of its own.
        case notNeeded
        /// The old library and `settingsCopied` settings are in place.
        case migrated(settingsCopied: Int)
        /// The old app is running, so its store may be mid-write.
        case deferredLegacyAppRunning
        case failed(String)
    }

    /// Where the old and new libraries live.
    struct Locations: Sendable {
        /// The old container's `Library/Application Support`.
        var legacyApplicationSupport: URL
        /// The old container's preferences plist.
        var legacyPreferences: URL
        /// This app's `Library/Application Support`.
        var applicationSupport: URL
    }

    /// The real locations. Inside the sandbox the home directory APIs
    /// return the container, so the old container is found from the
    /// account's home directory.
    static func liveLocations() -> Locations? {
        guard let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir else { return nil }
        let home = URL(filePath: String(cString: directory), directoryHint: .isDirectory)
        let legacyLibrary = home.appending(
            path: "Library/Containers/\(legacyBundleIdentifier)/Data/Library", directoryHint: .isDirectory
        )
        return Locations(
            legacyApplicationSupport: legacyLibrary.appending(path: "Application Support", directoryHint: .isDirectory),
            legacyPreferences: legacyLibrary.appending(path: "Preferences/\(legacyBundleIdentifier).plist"),
            applicationSupport: BackupService.defaultApplicationSupport()
        )
    }

    @MainActor
    static func legacyAppIsRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: legacyBundleIdentifier).isEmpty
    }

    /// Runs the migration if it is due. Synchronous by design: it must
    /// finish before anything opens the store or reads settings.
    @discardableResult
    static func migrateIfNeeded(
        locations: Locations?,
        defaults: UserDefaults,
        legacyAppIsRunning: () -> Bool,
        now: Date = .now
    ) -> Outcome {
        let state = defaults.string(forKey: stateKey).flatMap(State.init(rawValue:))
        guard state != .done, let locations else { return .notNeeded }
        let fileManager = FileManager.default
        let legacyStore = locations.legacyApplicationSupport.appending(path: "default.store")
        guard fileManager.fileExists(atPath: legacyStore.path) else { return .notNeeded }
        let currentStore = locations.applicationSupport.appending(path: "default.store")
        // A library already here belongs to this app, unless an earlier
        // attempt failed and it is the empty one made after that.
        if fileManager.fileExists(atPath: currentStore.path), state != .retry { return .notNeeded }

        if legacyAppIsRunning() {
            logger.notice("The old Custodian is running; copying its library on the next launch")
            return giveUpOrRetry(defaults: defaults, outcome: .deferredLegacyAppRunning)
        }

        do {
            let settingsCopied = try migrate(locations: locations, defaults: defaults, now: now)
            defaults.set(State.done.rawValue, forKey: stateKey)
            defaults.removeObject(forKey: attemptsKey)
            logger.notice("Copied the library from \(legacyBundleIdentifier, privacy: .public) with \(settingsCopied) settings")
            return .migrated(settingsCopied: settingsCopied)
        } catch {
            logger.critical("Copying the old library failed; the old container is untouched: \(error)")
            return giveUpOrRetry(defaults: defaults, outcome: .failed(String(describing: error)))
        }
    }

    // MARK: Steps

    private static func giveUpOrRetry(defaults: UserDefaults, outcome: Outcome) -> Outcome {
        let attempts = defaults.integer(forKey: attemptsKey) + 1
        defaults.set(attempts, forKey: attemptsKey)
        let state: State = attempts >= maximumAttempts ? .done : .retry
        defaults.set(state.rawValue, forKey: stateKey)
        if state == .done {
            logger.critical("Giving up on copying the old library after \(attempts) attempts")
        }
        return outcome
    }

    /// Stages a full copy first, checks it, and only then swaps it in, so
    /// a failed copy leaves the new container as it was.
    private static func migrate(locations: Locations, defaults: UserDefaults, now: Date) throws -> Int {
        let fileManager = FileManager.default
        let support = locations.applicationSupport
        try fileManager.createDirectory(at: support, withIntermediateDirectories: true)
        let staging = support.appending(path: stagingDirectoryName, directoryHint: .isDirectory)
        try? fileManager.removeItem(at: staging)
        defer { try? fileManager.removeItem(at: staging) }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)

        // The old app isn't running, so the store and its sidecars are at
        // rest and a file copy of all three is consistent. The copy is
        // opened read-write here; the old files are only ever read.
        let storeNames = ["default.store", "default.store-wal", "default.store-shm"]
        for name in storeNames {
            let source = locations.legacyApplicationSupport.appending(path: name)
            if fileManager.fileExists(atPath: source.path) {
                try fileManager.copyItem(at: source, to: staging.appending(path: name))
            }
        }
        try checkIntegrity(of: staging.appending(path: "default.store"))

        let legacyFolder = locations.legacyApplicationSupport.appending(path: "Custodian", directoryHint: .isDirectory)
        let stagedFolder = staging.appending(path: "Custodian", directoryHint: .isDirectory)
        if fileManager.fileExists(atPath: legacyFolder.path) {
            try fileManager.copyItem(at: legacyFolder, to: stagedFolder)
        }
        let settings = try legacySettings(at: locations.legacyPreferences)

        // Swap in. Whatever this container already holds is set aside.
        let liveFolder = support.appending(path: "Custodian", directoryHint: .isDirectory)
        let liveNames = storeNames.filter { fileManager.fileExists(atPath: support.appending(path: $0).path) }
        if !liveNames.isEmpty || fileManager.fileExists(atPath: liveFolder.path) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd-HHmmss"
            let safety = support.appending(
                path: safetyDirectoryPrefix + formatter.string(from: now), directoryHint: .isDirectory
            )
            try fileManager.createDirectory(at: safety, withIntermediateDirectories: true)
            for name in liveNames {
                try fileManager.moveItem(at: support.appending(path: name), to: safety.appending(path: name))
            }
            if fileManager.fileExists(atPath: liveFolder.path) {
                try fileManager.moveItem(at: liveFolder, to: safety.appending(path: "Custodian", directoryHint: .isDirectory))
            }
        }
        for name in storeNames {
            let staged = staging.appending(path: name)
            if fileManager.fileExists(atPath: staged.path) {
                try fileManager.moveItem(at: staged, to: support.appending(path: name))
            }
        }
        if fileManager.fileExists(atPath: stagedFolder.path) {
            try fileManager.moveItem(at: stagedFolder, to: liveFolder)
        }

        // The old library's settings come with it, including the seed and
        // fix-up flags that describe that store.
        for (key, value) in settings {
            defaults.set(value, forKey: key)
        }
        return settings.count
    }

    /// The old app's own settings; system and window state stay behind.
    static func legacySettings(at url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [:] }
        let data = try Data(contentsOf: url)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            return [:]
        }
        return plist.filter { key, _ in
            !key.hasPrefix("NS") && !key.hasPrefix("Apple") && !key.hasPrefix("com.apple.")
                && key != stateKey && key != attemptsKey
        }
    }

    enum MigrationError: Error, CustomStringConvertible {
        case damagedStore(String)

        var description: String {
            switch self {
            case .damagedStore(let detail): "The copied library failed its integrity check: \(detail)"
            }
        }
    }

    /// Opens the copied store (folding in its WAL) and runs SQLite's
    /// quick check, so a damaged copy never replaces anything.
    private static func checkIntegrity(of store: URL) throws {
        var db: OpaquePointer?
        defer { sqlite3_close_v2(db) }
        guard sqlite3_open_v2(store.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            throw MigrationError.damagedStore(db.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "can't open")
        }
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(db, "PRAGMA quick_check;", -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW,
              let text = sqlite3_column_text(statement, 0) else {
            throw MigrationError.damagedStore(db.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "no result")
        }
        let result = String(cString: text)
        guard result == "ok" else { throw MigrationError.damagedStore(result) }
    }
}
