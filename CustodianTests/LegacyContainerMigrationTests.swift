//
//  LegacyContainerMigrationTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The one-time copy from the aszeremeta.Custodian container: the library,
//  its attachments and settings arrive intact (including rows still in the
//  WAL), the old container is never changed, an existing library is never
//  overwritten, and a deferred or failed copy retries safely.
//

import Foundation
import SQLite3
import Testing
@testable import Custodian

@Suite("Legacy container migration")
struct LegacyContainerMigrationTests {
    private let fileManager = FileManager.default

    /// Scratch old and new containers under one temp folder.
    private struct Sandbox {
        let root: URL
        let locations: LegacyContainerMigration.Locations
        let defaults: UserDefaults

        var legacyStore: URL { locations.legacyApplicationSupport.appending(path: "default.store") }
        var store: URL { locations.applicationSupport.appending(path: "default.store") }
        var attachments: URL { locations.applicationSupport.appending(path: "Custodian/Attachments", directoryHint: .isDirectory) }
    }

    private func makeSandbox() throws -> Sandbox {
        let root = fileManager.temporaryDirectory
            .appending(path: "LegacyMigrationTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let legacyLibrary = root.appending(path: "Containers/aszeremeta.Custodian/Data/Library", directoryHint: .isDirectory)
        let locations = LegacyContainerMigration.Locations(
            legacyApplicationSupport: legacyLibrary.appending(path: "Application Support", directoryHint: .isDirectory),
            legacyPreferences: legacyLibrary.appending(path: "Preferences/aszeremeta.Custodian.plist"),
            applicationSupport: root.appending(path: "Containers/aszeremeta.CustodianApp/Data/Library/Application Support", directoryHint: .isDirectory)
        )
        let defaults = try #require(UserDefaults(suiteName: "LegacyMigrationTests-\(UUID().uuidString)"))
        return Sandbox(root: root, locations: locations, defaults: defaults)
    }

    /// An old library: a WAL-mode store whose `marker` row lives only in
    /// default.store-wal (copied while the writer still had it open, as an
    /// app that quit without a final checkpoint leaves it), one attachment,
    /// and a preferences plist.
    private func makeLegacyLibrary(in sandbox: Sandbox, marker: String) throws {
        let support = sandbox.locations.legacyApplicationSupport
        try fileManager.createDirectory(at: support, withIntermediateDirectories: true)
        let scratch = sandbox.root.appending(path: "writer", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: scratch, withIntermediateDirectories: true)

        var db: OpaquePointer?
        try #require(sqlite3_open(scratch.appending(path: "default.store").path, &db) == SQLITE_OK)
        let connection = try #require(db)
        for sql in [
            "PRAGMA journal_mode=WAL;",
            "PRAGMA wal_autocheckpoint=0;",
            "CREATE TABLE marker (value TEXT);",
            "INSERT INTO marker (value) VALUES ('\(marker)');",
        ] {
            try #require(sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK)
        }
        for name in ["default.store", "default.store-wal", "default.store-shm"] {
            try fileManager.copyItem(at: scratch.appending(path: name), to: support.appending(path: name))
        }
        sqlite3_close(connection)

        let attachment = support.appending(path: "Custodian/Attachments/\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: attachment, withIntermediateDirectories: true)
        try Data("letter".utf8).write(to: attachment.appending(path: "letter.pdf"))

        let preferences: [String: Any] = [
            "requesterName": "Pat Example",
            "dueSoonLeadDays": 5,
            "NSWindow Frame main": "0 0 100 100",
            "AppleLanguages": ["en"],
        ]
        try fileManager.createDirectory(
            at: sandbox.locations.legacyPreferences.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        try PropertyListSerialization.data(fromPropertyList: preferences, format: .binary, options: 0)
            .write(to: sandbox.locations.legacyPreferences)
    }

    /// A stand-in for a library the new app already made.
    private func makeCurrentLibrary(in sandbox: Sandbox, text: String) throws {
        try fileManager.createDirectory(at: sandbox.attachments, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: sandbox.store)
        try Data(text.utf8).write(to: sandbox.attachments.appending(path: "current.txt"))
    }

    private func marker(in store: URL) throws -> String? {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        try #require(sqlite3_open_v2(store.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK)
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        try #require(sqlite3_prepare_v2(db, "SELECT value FROM marker;", -1, &statement, nil) == SQLITE_OK)
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }

    /// Every file under `url`, by relative path, with its bytes.
    private func snapshot(of url: URL) -> [String: Data] {
        var files: [String: Data] = [:]
        let enumerator = fileManager.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey])
        while let file = enumerator?.nextObject() as? URL {
            guard (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            files[String(file.path.dropFirst(url.path.count))] = try? Data(contentsOf: file)
        }
        return files
    }

    private func migrate(_ sandbox: Sandbox, running: Bool = false) -> LegacyContainerMigration.Outcome {
        LegacyContainerMigration.migrateIfNeeded(
            locations: sandbox.locations,
            defaults: sandbox.defaults,
            legacyAppIsRunning: { running },
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    @Test("First launch copies the store, attachments and settings, and leaves the old container untouched")
    func copiesLibrary() throws {
        let sandbox = try makeSandbox()
        defer { try? fileManager.removeItem(at: sandbox.root) }
        try makeLegacyLibrary(in: sandbox, marker: "kept-from-wal")
        let legacyBefore = snapshot(of: sandbox.locations.legacyApplicationSupport.deletingLastPathComponent())

        #expect(migrate(sandbox) == .migrated(settingsCopied: 2))

        #expect(try marker(in: sandbox.store) == "kept-from-wal")
        let attachments = try fileManager.subpathsOfDirectory(atPath: sandbox.attachments.path)
        #expect(attachments.contains { $0.hasSuffix("letter.pdf") })
        #expect(sandbox.defaults.string(forKey: "requesterName") == "Pat Example")
        #expect(sandbox.defaults.integer(forKey: "dueSoonLeadDays") == 5)
        #expect(sandbox.defaults.object(forKey: "NSWindow Frame main") == nil)
        #expect(sandbox.defaults.string(forKey: LegacyContainerMigration.stateKey) == "done")
        let support = sandbox.locations.applicationSupport.path
        #expect(!fileManager.fileExists(atPath: support + "/" + LegacyContainerMigration.stagingDirectoryName))
        #expect(snapshot(of: sandbox.locations.legacyApplicationSupport.deletingLastPathComponent()) == legacyBefore)

        // Once done, never again, even if the new library goes away.
        try fileManager.removeItem(at: sandbox.store)
        #expect(migrate(sandbox) == .notNeeded)
        #expect(!fileManager.fileExists(atPath: sandbox.store.path))
    }

    @Test("An existing library in the new container is never replaced")
    func keepsExistingLibrary() throws {
        let sandbox = try makeSandbox()
        defer { try? fileManager.removeItem(at: sandbox.root) }
        try makeLegacyLibrary(in: sandbox, marker: "old")
        try makeCurrentLibrary(in: sandbox, text: "current")

        #expect(migrate(sandbox) == .notNeeded)
        #expect(try Data(contentsOf: sandbox.store) == Data("current".utf8))
        #expect(sandbox.defaults.object(forKey: "requesterName") == nil)
    }

    @Test("Nothing happens on a Mac that never had the old app")
    func noLegacyLibrary() throws {
        let sandbox = try makeSandbox()
        defer { try? fileManager.removeItem(at: sandbox.root) }
        #expect(migrate(sandbox) == .notNeeded)
        #expect(!fileManager.fileExists(atPath: sandbox.store.path))
        #expect(LegacyContainerMigration.migrateIfNeeded(
            locations: nil, defaults: sandbox.defaults, legacyAppIsRunning: { false }
        ) == .notNeeded)
    }

    @Test("While the old app runs the copy waits, then sets aside the library made meanwhile")
    func defersWhileLegacyAppRuns() throws {
        let sandbox = try makeSandbox()
        defer { try? fileManager.removeItem(at: sandbox.root) }
        try makeLegacyLibrary(in: sandbox, marker: "old")

        #expect(migrate(sandbox, running: true) == .deferredLegacyAppRunning)
        #expect(!fileManager.fileExists(atPath: sandbox.store.path))
        #expect(sandbox.defaults.string(forKey: LegacyContainerMigration.stateKey) == "retry")

        // That launch then made an empty library of its own.
        try makeCurrentLibrary(in: sandbox, text: "made-meanwhile")
        #expect(migrate(sandbox) == .migrated(settingsCopied: 2))
        #expect(try marker(in: sandbox.store) == "old")

        let kept = try fileManager.contentsOfDirectory(atPath: sandbox.locations.applicationSupport.path)
            .filter { $0.hasPrefix(LegacyContainerMigration.safetyDirectoryPrefix) }
        #expect(kept.count == 1)
        let keptFolder = try #require(kept.first)
        let keptStore = sandbox.locations.applicationSupport.appending(path: "\(keptFolder)/default.store")
        #expect(try Data(contentsOf: keptStore) == Data("made-meanwhile".utf8))
        #expect(fileManager.fileExists(
            atPath: sandbox.locations.applicationSupport.appending(path: "\(keptFolder)/Custodian/Attachments/current.txt").path
        ))
    }

    @Test("A damaged old store changes nothing, and the copy gives up after a few tries")
    func damagedStoreFailsSafely() throws {
        let sandbox = try makeSandbox()
        defer { try? fileManager.removeItem(at: sandbox.root) }
        try fileManager.createDirectory(at: sandbox.locations.legacyApplicationSupport, withIntermediateDirectories: true)
        try Data(repeating: 0x5A, count: 8_192).write(to: sandbox.legacyStore)

        for attempt in 1...LegacyContainerMigration.maximumAttempts {
            guard case .failed = migrate(sandbox) else {
                Issue.record("attempt \(attempt) should fail")
                return
            }
        }
        #expect(!fileManager.fileExists(atPath: sandbox.store.path))
        #expect(sandbox.defaults.string(forKey: LegacyContainerMigration.stateKey) == "done")
        #expect(migrate(sandbox) == .notNeeded)
        #expect(try Data(contentsOf: sandbox.legacyStore) == Data(repeating: 0x5A, count: 8_192))
    }
}
