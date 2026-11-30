//
//  LibraryStore.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Where the library's database lives, and the launch steps that keep it
//  safe before SwiftData opens it. One answer for every caller: the
//  ModelContainer, backup, restore and the copy from an older container
//  all ask `LibraryLocation`, so none of them can disagree about which
//  file is the library.
//
//  Since 1.2 the app carries an App Group (for the assistant port), and
//  SwiftData's default configuration quietly puts `default.store` in the
//  group container once an app has one. The location is now explicit:
//  the group container's Application Support when the build has its
//  group, the app container's otherwise. Attachments, preferences and
//  restore staging stay in the app container.
//
//  Launch order (AppEnvironment.live): legacy-container copy, staged
//  restore, `adoptContainerStoreIfNeeded`, `takeSafetyCopy`, then open.
//  Nothing here deletes or overwrites a store that exists.
//

import Foundation
import OSLog
import SQLite3

/// Where the library's files are.
nonisolated struct LibraryLocation: Sendable, Equatable {
    static let storeFileName = "default.store"
    static let safetyCopiesDirectoryName = "Safety Copies"

    /// The SwiftData store the app opens.
    var storeURL: URL
    /// The app container's Application Support: attachments, restore
    /// staging and, before the App Group, the store.
    var applicationSupport: URL

    var storeDirectory: URL { storeURL.deletingLastPathComponent() }
    /// Rolling copies of the database taken at launch.
    var safetyCopiesDirectory: URL {
        storeDirectory.appending(path: Self.safetyCopiesDirectoryName, directoryHint: .isDirectory)
    }
    /// Where a store from before the App Group would be.
    var containerStoreURL: URL { applicationSupport.appending(path: Self.storeFileName) }

    /// The real location. `groupContainer` is the App Group's container
    /// when the build carries the group (it names it in Info.plist).
    static func live(bundle: Bundle = .main) -> LibraryLocation {
        resolve(
            applicationSupport: BackupService.defaultApplicationSupport(),
            groupContainer: appGroupIdentifier(bundle: bundle).flatMap {
                FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
            }
        )
    }

    static func resolve(applicationSupport: URL, groupContainer: URL?) -> LibraryLocation {
        let directory = groupContainer?.appending(path: "Library/Application Support", directoryHint: .isDirectory)
            ?? applicationSupport
        return LibraryLocation(
            storeURL: directory.appending(path: storeFileName),
            applicationSupport: applicationSupport
        )
    }

    /// The App Group named in Info.plist, as the build expanded it.
    static func appGroupIdentifier(bundle: Bundle) -> String? {
        guard let group = bundle.object(forInfoDictionaryKey: AssistantWire.appGroupInfoKey) as? String,
              !group.isEmpty, !group.hasPrefix("$(") else { return nil }
        return group
    }
}

/// Launch-time protection for the database file.
nonisolated enum LibrarySafety {
    /// How many launch copies are kept.
    static let safetyCopyLimit = 7
    static let unopenedPrefix = "Unopened-"
    private static let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Persistence")

    enum AdoptionOutcome: Equatable, Sendable {
        /// The store is already where it belongs, or there's nothing to bring.
        case notNeeded
        /// The container's store was copied into the store directory; the
        /// original stays where it was.
        case adopted(requests: Int)
        case failed(String)
    }

    enum SafetyError: Error, CustomStringConvertible {
        case unreadable(String)

        var description: String {
            switch self {
            case .unreadable(let detail): "The library database couldn't be read: \(detail)"
            }
        }
    }

    // MARK: Adoption

    /// A library from before the App Group sits in the app container while
    /// the store directory is empty; opening there would show an empty
    /// library. Copies it across (a consistent SQLite copy, checked before
    /// it is put in place). Never touches a store that already exists in
    /// the store directory, and never removes the original.
    @discardableResult
    static func adoptContainerStoreIfNeeded(location: LibraryLocation) -> AdoptionOutcome {
        let fileManager = FileManager.default
        let source = location.containerStoreURL
        guard source.standardizedFileURL != location.storeURL.standardizedFileURL,
              !fileManager.fileExists(atPath: location.storeURL.path),
              fileManager.fileExists(atPath: source.path) else { return .notNeeded }
        let staging = location.storeDirectory.appending(
            path: "Adopting-\(UUID().uuidString)", directoryHint: .isDirectory
        )
        defer { try? fileManager.removeItem(at: staging) }
        do {
            try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
            let staged = staging.appending(path: LibraryLocation.storeFileName)
            try BackupService.snapshotDatabase(at: source, to: staged)
            try checkIntegrity(of: staged)
            let requests = try requestCount(in: staged)
            // Re-check: nothing may have appeared meanwhile.
            guard !fileManager.fileExists(atPath: location.storeURL.path) else { return .notNeeded }
            try fileManager.moveItem(at: staged, to: location.storeURL)
            logger.notice("Brought the library over from the app container: \(requests) requests")
            return .adopted(requests: requests)
        } catch {
            logger.critical("Couldn't bring the library over from the app container; it is untouched: \(String(describing: error), privacy: .public)")
            return .failed(String(describing: error))
        }
    }

    // MARK: Safety copies

    /// Copies the database (WAL included) into Safety Copies before it is
    /// opened. An empty library is not copied, so a run of launches on an
    /// empty library can never push the last good copy out. Keeps the
    /// newest `safetyCopyLimit`; only files this method made are removed.
    @discardableResult
    static func takeSafetyCopy(location: LibraryLocation, now: Date = .now) -> URL? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: location.storeURL.path) else { return nil }
        do {
            let requests = try requestCount(in: location.storeURL)
            guard requests > 0 else { return nil }
            let folder = location.safetyCopiesDirectory
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            let copy = folder.appending(path: "default-\(stamp(now))-\(requests)req.store")
            try? fileManager.removeItem(at: copy)
            try BackupService.snapshotDatabase(at: location.storeURL, to: copy)
            pruneSafetyCopies(in: folder)
            logger.notice("Safety copy taken before opening: \(copy.lastPathComponent, privacy: .public)")
            return copy
        } catch {
            logger.error("Safety copy failed; opening anyway: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    static func safetyCopies(in folder: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names
            .filter { $0.hasPrefix("default-") && $0.hasSuffix(".store") }
            .sorted()
            .map { folder.appending(path: $0) }
    }

    private static func pruneSafetyCopies(in folder: URL) {
        let copies = safetyCopies(in: folder)
        guard copies.count > safetyCopyLimit else { return }
        for old in copies.prefix(copies.count - safetyCopyLimit) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    // MARK: Open failure

    /// When the store won't open, a copy of its files goes beside it in an
    /// Unopened-<timestamp> folder before anything else happens, so
    /// whatever comes next (a newer build, a restore) starts from a kept
    /// original. Returns the folder.
    @discardableResult
    static func preserveUnopenedStore(location: LibraryLocation, now: Date = .now) -> URL? {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: location.storeURL.path) else { return nil }
        let folder = location.storeDirectory.appending(
            path: unopenedPrefix + stamp(now), directoryHint: .isDirectory
        )
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            for suffix in ["", "-wal", "-shm"] {
                let file = URL(filePath: location.storeURL.path + suffix)
                if fileManager.fileExists(atPath: file.path) {
                    try fileManager.copyItem(at: file, to: folder.appending(path: file.lastPathComponent))
                }
            }
            return folder
        } catch {
            logger.critical("Couldn't copy the unopened library aside: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    // MARK: SQLite

    /// Rows in the requests table, read straight from SQLite. Zero for a
    /// store that has no requests table yet.
    static func requestCount(in store: URL) throws -> Int {
        try withDatabase(store) { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "SELECT count(*) FROM ZRECORDSREQUEST;", -1, &statement, nil) == SQLITE_OK else {
                return 0
            }
            guard sqlite3_step(statement) == SQLITE_ROW else { throw SafetyError.unreadable(message(db)) }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    static func checkIntegrity(of store: URL) throws {
        try withDatabase(store) { db in
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "PRAGMA quick_check;", -1, &statement, nil) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_ROW,
                  let text = sqlite3_column_text(statement, 0) else {
                throw SafetyError.unreadable(message(db))
            }
            let result = String(cString: text)
            guard result == "ok" else { throw SafetyError.unreadable(result) }
        }
    }

    private static func withDatabase<T>(_ store: URL, _ body: (OpaquePointer?) throws -> T) throws -> T {
        var db: OpaquePointer?
        defer { sqlite3_close_v2(db) }
        guard sqlite3_open_v2(store.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            throw SafetyError.unreadable(message(db))
        }
        sqlite3_busy_timeout(db, 5_000)
        return try body(db)
    }

    private static func message(_ db: OpaquePointer?) -> String {
        db.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "unknown error"
    }

    private static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return formatter.string(from: date)
    }
}
