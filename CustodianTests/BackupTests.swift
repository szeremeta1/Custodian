//
//  BackupTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Backup zips round-trip byte-for-byte, hand-made container copies
//  restore just as well as app exports, and a staged restore swaps the
//  store safely (keeping the replaced data) before the container opens.
//

import Foundation
import SQLite3
import SwiftData
import Testing
@testable import Custodian

@Suite("Backup & restore")
struct BackupTests {
    private let fileManager = FileManager.default

    /// A scratch "Application Support" with a fake store and two attachments.
    private func makeLibrary(storeText: String) throws -> URL {
        let root = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        try Data(storeText.utf8).write(to: root.appending(path: "default.store"))
        try Data("shm".utf8).write(to: root.appending(path: "default.store-shm"))
        try Data("wal".utf8).write(to: root.appending(path: "default.store-wal"))
        let attachments = root.appending(path: "Custodian/Attachments", directoryHint: .isDirectory)
        for name in ["letter.pdf", "scan.png"] {
            let folder = attachments.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data("content-\(name)".utf8).write(to: folder.appending(path: name))
        }
        return root
    }

    /// Replaces the fake store with a real SQLite database in WAL mode,
    /// like the one SwiftData keeps, holding one row with `marker`. The
    /// returned connection stays open with automatic checkpoints off, so
    /// the row lives only in default.store-wal until the caller closes it
    /// — the state of a library while Custodian is running.
    private func makeLiveStore(in root: URL, marker: String) throws -> OpaquePointer {
        for name in ["default.store", "default.store-shm", "default.store-wal"] {
            try? fileManager.removeItem(at: root.appending(path: name))
        }
        var db: OpaquePointer?
        let path = root.appending(path: "default.store").path
        try #require(sqlite3_open(path, &db) == SQLITE_OK)
        let connection = try #require(db)
        for sql in [
            "PRAGMA journal_mode=WAL;",
            "PRAGMA wal_autocheckpoint=0;",
            "CREATE TABLE marker (value TEXT);",
            "INSERT INTO marker (value) VALUES ('\(marker)');",
        ] {
            try #require(sqlite3_exec(connection, sql, nil, nil, nil) == SQLITE_OK)
        }
        return connection
    }

    /// The marker row read from a store file, or nil when it isn't there.
    private func marker(inStoreAt url: URL) -> String? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT value FROM marker", -1, &statement, nil) == SQLITE_OK else { return nil }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: text)
    }

    @Test("A backup taken while the library is open is one self-contained database file")
    func backupSnapshotsTheLiveStore() async throws {
        let source = try makeLibrary(storeText: "")
        defer { try? fileManager.removeItem(at: source) }
        let live = try makeLiveStore(in: source, marker: "WRITTEN-WHILE-OPEN")
        defer { sqlite3_close(live) }

        let zipURL = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: zipURL) }
        let service = BackupService()
        _ = try await service.createBackup(
            storeURL: source.appending(path: "default.store"),
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            settings: nil,
            to: zipURL
        )

        let contents = try await service.inspect(backupAt: zipURL)
        defer { Task { await service.discard(contents) } }
        let database = contents.payloadRoot.appending(path: "Database", directoryHint: .isDirectory)
        let files = try fileManager.contentsOfDirectory(atPath: database.path)
        // No sidecars: copying a live WAL file is how torn backups happen.
        #expect(files == ["default.store"])

        // The store alone holds every committed row, including the ones
        // that were still only in the live WAL.
        let isolated = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: isolated) }
        try fileManager.createDirectory(at: isolated, withIntermediateDirectories: true)
        try fileManager.copyItem(
            at: database.appending(path: "default.store"),
            to: isolated.appending(path: "default.store")
        )
        #expect(marker(inStoreAt: isolated.appending(path: "default.store")) == "WRITTEN-WHILE-OPEN")
    }

    @Test("Every preference that isn't tied to this Mac round-trips through a backup")
    func settingsSnapshotCarriesEveryPreference() throws {
        let sourceDefaults = try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)"))
        let source = AppSettings(store: sourceDefaults)
        source.requesterName = "A. Requester"
        source.requesterAddress = "1 Main St"
        source.requesterEmail = "requester@example.org"
        source.requesterPhone = "555-0100"
        source.appearanceRaw = AppearanceOption.dark.rawValue
        source.attachmentStorageModeRaw = AttachmentStorageMode.referenced.rawValue
        source.notificationsEnabled = false
        source.notifyDueSoon = false
        source.dueSoonLeadDays = 5
        source.notifyDueToday = false
        source.notifyOverdue = false
        source.appLockEnabled = true
        source.preferredEmailClientRaw = PreferredEmailClient.outlook.rawValue
        source.feeContactThreshold = "40.00"
        source.requestSortKeyRaw = RequestSortKey.allCases.last { $0 != RequestSorter.default.key }?.rawValue ?? ""
        source.requestSortAscending = !RequestSorter.default.ascending

        let encoded = try JSONEncoder().encode(SettingsSnapshot.capture(from: source))
        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: encoded)
        let target = AppSettings(store: try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")))
        snapshot.apply(to: target)

        #expect(target.requesterName == source.requesterName)
        #expect(target.requesterAddress == source.requesterAddress)
        #expect(target.requesterEmail == source.requesterEmail)
        #expect(target.requesterPhone == source.requesterPhone)
        #expect(target.appearanceRaw == source.appearanceRaw)
        #expect(target.attachmentStorageModeRaw == source.attachmentStorageModeRaw)
        #expect(target.notificationsEnabled == source.notificationsEnabled)
        #expect(target.notifyDueSoon == source.notifyDueSoon)
        #expect(target.dueSoonLeadDays == source.dueSoonLeadDays)
        #expect(target.notifyDueToday == source.notifyDueToday)
        #expect(target.notifyOverdue == source.notifyOverdue)
        #expect(target.appLockEnabled == source.appLockEnabled)
        #expect(target.preferredEmailClientRaw == source.preferredEmailClientRaw)
        #expect(target.feeContactThreshold == source.feeContactThreshold)
        #expect(target.requestSortKeyRaw == source.requestSortKeyRaw)
        #expect(target.requestSortAscending == source.requestSortAscending)
    }

    @Test("Restoring a backup made with the app lock off never switches the lock off")
    @MainActor
    func restoreNeverTurnsTheLockOff() throws {
        var unlocked = SettingsSnapshot()
        unlocked.appLockEnabled = false
        let locked = AppSettings(store: try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")))
        locked.appLockEnabled = true
        unlocked.apply(to: locked)
        #expect(locked.appLockEnabled)

        var lockedSnapshot = SettingsSnapshot()
        lockedSnapshot.appLockEnabled = true
        let open = AppSettings(store: try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")))
        lockedSnapshot.apply(to: open)
        #expect(open.appLockEnabled)
    }

    @Test("Restoring a backup never switches backup encryption off, and can switch it on")
    @MainActor
    func restoreNeverTurnsBackupEncryptionOff() throws {
        var plain = SettingsSnapshot()
        plain.encryptBackups = false
        let encrypting = AppSettings(store: try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")))
        encrypting.encryptBackups = true
        plain.apply(to: encrypting)
        #expect(encrypting.encryptBackups)

        let fresh = AppSettings(store: try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")))
        #expect(!fresh.encryptBackups)
        SettingsSnapshot.capture(from: encrypting).apply(to: fresh)
        #expect(fresh.encryptBackups)
    }

    @Test("An encrypted backup is not named like a zip, and a backup is named for the day where you are")
    func backupFileName() throws {
        // 9 PM on December 2 in New Jersey is already December 3 in GMT.
        let evening = try #require(Calendar(identifier: .gregorian).date(from: DateComponents(
            timeZone: .gmt, year: 2026, month: 12, day: 3, hour: 2
        )))
        let newJersey = try #require(TimeZone(identifier: "America/New_York"))
        #expect(BackupService.suggestedFileName(encrypted: false, now: evening, timeZone: newJersey)
            == "Custodian-Backup-2026-12-02.zip")
        #expect(BackupService.suggestedFileName(encrypted: true, now: evening, timeZone: newJersey)
            == "Custodian-Backup-2026-12-02.custodianbackup")
    }

    @Test("Settings from a backup made by an older build, with the retired register keys, still restore")
    @MainActor
    func olderSettingsSnapshotStillRestores() throws {
        let json = #"{"requesterName":"Pat Example","requestSortKey":"register-number","requestSortAscending":true,"registerAutoSync":false}"#
        let snapshot = try JSONDecoder().decode(SettingsSnapshot.self, from: Data(json.utf8))
        let target = AppSettings(store: try #require(UserDefaults(suiteName: "BackupTests-\(UUID().uuidString)")))
        snapshot.apply(to: target)
        #expect(target.requesterName == "Pat Example")
        #expect(target.requestSorter == RequestSorter(key: .referenceNumber, ascending: true))
    }

    @Test("Backup → inspect → stage → apply round-trips database, attachments, and settings")
    func roundTrip() async throws {
        let source = try makeLibrary(storeText: "")
        defer { try? fileManager.removeItem(at: source) }
        sqlite3_close(try makeLiveStore(in: source, marker: "ORIGINAL-STORE"))

        let service = BackupService()
        let zipURL = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: zipURL) }

        var snapshot = SettingsSnapshot()
        snapshot.requesterName = "Jordan Rivera"
        snapshot.dueSoonLeadDays = 3

        let manifest = try await service.createBackup(
            storeURL: source.appending(path: "default.store"),
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            settings: snapshot,
            to: zipURL
        )
        #expect(fileManager.fileExists(atPath: zipURL.path))
        #expect(manifest.attachmentFileCount == 2)
        #expect(manifest.databaseByteCount > 0)

        let contents = try await service.inspect(backupAt: zipURL)
        #expect(contents.manifest?.attachmentFileCount == 2)
        #expect(contents.attachmentFileCount == 2)
        #expect(contents.settings?.requesterName == "Jordan Rivera")
        #expect(contents.settings?.dueSoonLeadDays == 3)

        // Restore into a different library holding data that must survive
        // in the safety folder.
        let target = try makeLibrary(storeText: "CURRENT-STORE")
        defer { try? fileManager.removeItem(at: target) }

        try await service.stageRestore(contents, applicationSupport: target)
        #expect(BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))

        #expect(marker(inStoreAt: target.appending(path: "default.store")) == "ORIGINAL-STORE")

        let restoredAttachments = target.appending(path: "Custodian/Attachments", directoryHint: .isDirectory)
        let restoredFiles = try fileManager
            .subpathsOfDirectory(atPath: restoredAttachments.path)
            .filter { $0.hasSuffix(".pdf") || $0.hasSuffix(".png") }
        #expect(restoredFiles.count == 2)

        // The replaced data survives in PreRestore-<timestamp>.
        let safetyFolders = try fileManager.contentsOfDirectory(atPath: target.path)
            .filter { $0.hasPrefix("PreRestore-") }
        #expect(safetyFolders.count == 1)
        if let safety = safetyFolders.first {
            let saved = try String(
                contentsOf: target.appending(path: "\(safety)/Database/default.store"),
                encoding: .utf8
            )
            #expect(saved == "CURRENT-STORE")
        }

        // Staging is consumed: a second launch must not re-apply.
        #expect(!BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))
    }

    @Test("An archived request comes back archived from a backup")
    @MainActor
    func archivedRequestRoundTrips() async throws {
        let source = try makeLibrary(storeText: "")
        defer { try? fileManager.removeItem(at: source) }
        for name in ["default.store", "default.store-shm", "default.store-wal"] {
            try? fileManager.removeItem(at: source.appending(path: name))
        }
        let storeURL = source.appending(path: "default.store")
        let archivedOn = Date(timeIntervalSince1970: 1_764_000_000)
        let archivedUID = UUID()
        let visibleUID = UUID()
        do {
            let schema = Schema(versionedSchema: CurrentSchema.self)
            let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let archived = RecordsRequest(title: "601 days over")
            archived.uid = archivedUID
            archived.statusKey = BuiltInStatus.submitted.rawValue
            archived.archivedAt = archivedOn
            let visible = RecordsRequest(title: "Weeks late")
            visible.uid = visibleUID
            container.mainContext.insert(archived)
            container.mainContext.insert(visible)
            try container.mainContext.save()
        }

        let service = BackupService()
        let zipURL = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: zipURL) }
        _ = try await service.createBackup(
            storeURL: storeURL,
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            settings: SettingsSnapshot(),
            to: zipURL
        )
        let target = try makeLibrary(storeText: "CURRENT-STORE")
        defer { try? fileManager.removeItem(at: target) }
        try await service.stageRestore(try await service.inspect(backupAt: zipURL), applicationSupport: target)
        #expect(BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(
            schema: schema,
            url: target.appending(path: "default.store"),
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let restored = try container.mainContext.fetch(FetchDescriptor<RecordsRequest>())
        #expect(restored.count == 2)
        let archived = try #require(restored.first { $0.uid == archivedUID })
        #expect(archived.archivedAt == archivedOn)
        #expect(archived.statusKey == BuiltInStatus.submitted.rawValue)
        #expect(restored.first { $0.uid == visibleUID }?.archivedAt == nil)
    }

    @Test("A batch comes back from a backup with its requests still grouped")
    @MainActor
    func batchRoundTrips() async throws {
        let source = try makeLibrary(storeText: "")
        defer { try? fileManager.removeItem(at: source) }
        for name in ["default.store", "default.store-shm", "default.store-wal"] {
            try? fileManager.removeItem(at: source.appending(path: name))
        }
        let storeURL = source.appending(path: "default.store")
        let batchUID = UUID()
        let memberUIDs = [UUID(), UUID()]
        let aloneUID = UUID()
        do {
            let schema = Schema(versionedSchema: CurrentSchema.self)
            let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let batch = RequestBatch(name: "Overtime, every town", requestText: "Overtime records.", note: "First wave")
            batch.uid = batchUID
            container.mainContext.insert(batch)
            for uid in memberUIDs {
                let request = RecordsRequest(title: "Overtime, every town")
                request.uid = uid
                container.mainContext.insert(request)
                request.batch = batch
            }
            let alone = RecordsRequest(title: "On its own")
            alone.uid = aloneUID
            container.mainContext.insert(alone)
            try container.mainContext.save()
        }

        let service = BackupService()
        let zipURL = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: zipURL) }
        _ = try await service.createBackup(
            storeURL: storeURL,
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            settings: SettingsSnapshot(),
            to: zipURL
        )
        let target = try makeLibrary(storeText: "CURRENT-STORE")
        defer { try? fileManager.removeItem(at: target) }
        try await service.stageRestore(try await service.inspect(backupAt: zipURL), applicationSupport: target)
        #expect(BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))

        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(
            schema: schema,
            url: target.appending(path: "default.store"),
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(
            for: schema,
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration]
        )
        let batches = try container.mainContext.fetch(FetchDescriptor<RequestBatch>())
        #expect(batches.count == 1)
        let restored = try #require(batches.first)
        #expect(restored.uid == batchUID)
        #expect(restored.name == "Overtime, every town")
        #expect(restored.requestText == "Overtime records.")
        #expect(restored.note == "First wave")
        #expect(Set(restored.requestList.map(\.uid)) == Set(memberUIDs))
        let requests = try container.mainContext.fetch(FetchDescriptor<RecordsRequest>())
        #expect(requests.count == 3)
        #expect(requests.first { $0.uid == aloneUID }?.batch == nil)
    }

    @Test("A hand-made container copy (no manifest) restores")
    func manualLayoutRestores() async throws {
        // Same shape as a Desktop backup made by hand: a wrapper folder
        // holding Database/ and Attachments/Attachments/, zipped with ditto.
        let work = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: work) }
        let folder = work.appending(path: "Custodian-Backup-2026-07-08", directoryHint: .isDirectory)
        let database = folder.appending(path: "Database", directoryHint: .isDirectory)
        let attachments = folder.appending(path: "Attachments/Attachments/ABC-123", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: database, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: attachments, withIntermediateDirectories: true)
        try Data("MANUAL-STORE".utf8).write(to: database.appending(path: "default.store"))
        try Data("wal".utf8).write(to: database.appending(path: "default.store-wal"))
        try Data("photo".utf8).write(to: attachments.appending(path: "photo.jpeg"))

        let zipURL = work.appending(path: "manual.zip")
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--keepParent", folder.path, zipURL.path]
        try ditto.run()
        ditto.waitUntilExit()
        #expect(ditto.terminationStatus == 0)

        let service = BackupService()
        let contents = try await service.inspect(backupAt: zipURL)
        #expect(contents.manifest == nil)
        #expect(contents.attachmentFileCount == 1)
        #expect(contents.databaseByteCount > 0)

        let target = try makeLibrary(storeText: "CURRENT-STORE")
        defer { try? fileManager.removeItem(at: target) }
        try await service.stageRestore(contents, applicationSupport: target)
        #expect(BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))
        let restored = try String(
            contentsOf: target.appending(path: "default.store"), encoding: .utf8
        )
        #expect(restored == "MANUAL-STORE")
        // The manual backup had no -shm sidecar; the old one must not linger.
        #expect(!fileManager.fileExists(atPath: target.appending(path: "default.store-shm").path))
    }

    @Test("A zip without a database is rejected and nothing is staged")
    func rejectsNonBackupZip() async throws {
        let work = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: work) }
        let folder = work.appending(path: "NotABackup", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: folder.appending(path: "readme.txt"))

        let zipURL = work.appending(path: "bogus.zip")
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--keepParent", folder.path, zipURL.path]
        try ditto.run()
        ditto.waitUntilExit()

        let service = BackupService()
        await #expect(throws: BackupError.self) {
            _ = try await service.inspect(backupAt: zipURL)
        }
    }

    @Test("An invalid PendingRestore folder is cleared without touching the store")
    func invalidPendingRestoreIsCleared() throws {
        let target = try makeLibrary(storeText: "CURRENT-STORE")
        defer { try? fileManager.removeItem(at: target) }
        let pending = target.appending(
            path: BackupService.pendingRestoreDirectoryName, directoryHint: .isDirectory
        )
        try fileManager.createDirectory(at: pending, withIntermediateDirectories: true)
        try Data("junk".utf8).write(to: pending.appending(path: "junk.txt"))

        #expect(!BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))
        #expect(!fileManager.fileExists(atPath: pending.path))
        let store = try String(contentsOf: target.appending(path: "default.store"), encoding: .utf8)
        #expect(store == "CURRENT-STORE")
    }

    // MARK: Linked files

    @Test("Linked files are copied into the backup and staged for relinking on restore")
    func linkedFilesRoundTrip() async throws {
        let source = try makeLibrary(storeText: "")
        defer { try? fileManager.removeItem(at: source) }
        sqlite3_close(try makeLiveStore(in: source, marker: "LINKED"))

        // An original outside the container, and one that has gone missing.
        let outside = fileManager.temporaryDirectory
            .appending(path: "BackupTests-Linked-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: outside) }
        let original = outside.appending(path: "Response Letter.pdf")
        try Data("linked-original".utf8).write(to: original)
        let presentKey = BackupService.linkedFileKey(bookmarkData: Data("bookmark-present".utf8))
        let missingKey = BackupService.linkedFileKey(bookmarkData: Data("bookmark-missing".utf8))
        #expect(presentKey != missingKey)

        let service = BackupService()
        let zipURL = fileManager.temporaryDirectory
            .appending(path: "BackupTests-\(UUID().uuidString).zip")
        defer { try? fileManager.removeItem(at: zipURL) }
        let manifest = try await service.createBackup(
            storeURL: source.appending(path: "default.store"),
            attachmentsURL: source.appending(path: "Custodian/Attachments", directoryHint: .isDirectory),
            linkedFiles: [
                LinkedFileSource(key: presentKey, url: original),
                LinkedFileSource(key: missingKey, url: nil),
            ],
            settings: nil,
            to: zipURL
        )
        #expect(manifest.linkedFileCount == 1)
        #expect(manifest.missingLinkedFileCount == 1)
        #expect(manifest.attachmentFileCount == 2)

        let contents = try await service.inspect(backupAt: zipURL)
        #expect(contents.linkedFileCount == 1)
        #expect(contents.manifest?.linkedFileCount == 1)

        let target = try makeLibrary(storeText: "CURRENT-STORE")
        defer { try? fileManager.removeItem(at: target) }
        try await service.stageRestore(contents, applicationSupport: target)
        #expect(BackupService.applyPendingRestoreIfNeeded(applicationSupport: target))

        let restoredCopy = target.appending(
            path: "\(BackupService.restoredLinkedFilesPath)/\(presentKey)/Response Letter.pdf"
        )
        #expect(try String(contentsOf: restoredCopy, encoding: .utf8) == "linked-original")
        // Linked copies never leak into the stored-attachment library.
        let restoredAttachments = try fileManager.subpathsOfDirectory(
            atPath: target.appending(path: "Custodian/Attachments", directoryHint: .isDirectory).path
        )
        #expect(!restoredAttachments.contains { $0.hasSuffix("Response Letter.pdf") })
    }

    /// A scratch Application Support holding one restored linked copy
    /// for `bookmark`, plus an empty attachment library.
    private func makeRestoredLinkedFile(bookmark: Data, name: String) throws -> (support: URL, attachments: URL) {
        let support = fileManager.temporaryDirectory
            .appending(path: "BackupTests-Relink-\(UUID().uuidString)", directoryHint: .isDirectory)
        let folder = support.appending(
            path: "\(BackupService.restoredLinkedFilesPath)/\(BackupService.linkedFileKey(bookmarkData: bookmark))",
            directoryHint: .isDirectory
        )
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("restored-copy".utf8).write(to: folder.appending(path: name))
        let attachments = support.appending(path: "Custodian/Attachments", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: attachments, withIntermediateDirectories: true)
        return (support, attachments)
    }

    @Test("A restored link whose original isn't on this Mac becomes a stored attachment")
    @MainActor
    func unreachableLinkBecomesStored() throws {
        let bookmark = Data("bookmark-elsewhere".utf8)
        let (support, attachments) = try makeRestoredLinkedFile(bookmark: bookmark, name: "Denial.pdf")
        defer { try? fileManager.removeItem(at: support) }

        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let attachment = Attachment(fileName: "Denial.pdf")
        attachment.storageMode = .referenced
        attachment.bookmarkData = bookmark
        let untouched = Attachment(fileName: "Other.pdf")
        untouched.storageMode = .referenced
        untouched.bookmarkData = Data("bookmark-without-copy".utf8)
        context.insert(attachment)
        context.insert(untouched)
        try context.save()

        let relinked = BackupService.relinkRestoredFiles(
            context: context,
            attachmentsBaseURL: attachments,
            applicationSupport: support,
            originalIsReachable: { _ in false }
        )

        #expect(relinked == 1)
        #expect(attachment.storageMode == .copied)
        #expect(attachment.bookmarkData == nil)
        #expect(!attachment.relativePath.isEmpty)
        let stored = attachments.appending(path: attachment.relativePath)
        #expect(try String(contentsOf: stored, encoding: .utf8) == "restored-copy")
        // A link with no backed-up copy keeps its bookmark.
        #expect(untouched.storageMode == .referenced)
        #expect(untouched.bookmarkData != nil)
        #expect(!fileManager.fileExists(
            atPath: support.appending(path: BackupService.restoredLinkedFilesPath).path
        ))
        // Nothing is left to do on the next launch.
        #expect(BackupService.relinkRestoredFiles(
            context: context, attachmentsBaseURL: attachments, applicationSupport: support,
            originalIsReachable: { _ in false }
        ) == 0)
    }

    @Test("A restored link whose original still opens stays linked")
    @MainActor
    func reachableLinkStaysLinked() throws {
        let bookmark = Data("bookmark-here".utf8)
        let (support, attachments) = try makeRestoredLinkedFile(bookmark: bookmark, name: "Records.pdf")
        defer { try? fileManager.removeItem(at: support) }

        let container = PersistenceController.makeInMemoryContainer()
        let context = container.mainContext
        let attachment = Attachment(fileName: "Records.pdf")
        attachment.storageMode = .referenced
        attachment.bookmarkData = bookmark
        context.insert(attachment)
        try context.save()

        let relinked = BackupService.relinkRestoredFiles(
            context: context,
            attachmentsBaseURL: attachments,
            applicationSupport: support,
            originalIsReachable: { _ in true }
        )

        #expect(relinked == 0)
        #expect(attachment.storageMode == .referenced)
        #expect(attachment.bookmarkData == bookmark)
        #expect(try fileManager.contentsOfDirectory(atPath: attachments.path).isEmpty)
        #expect(!fileManager.fileExists(
            atPath: support.appending(path: BackupService.restoredLinkedFilesPath).path
        ))
    }
}
