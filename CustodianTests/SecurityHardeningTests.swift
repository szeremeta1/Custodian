//
//  SecurityHardeningTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Hostile input is refused, not trusted: attachment paths that climb out
//  of the store, archives with impossible sizes, backups built from links,
//  report cells that would run as formulas, a directory refresh pointed at
//  another host, and files an assistant has no business reading. Every
//  name and number here is made up.
//

import Foundation
import Testing
@testable import Custodian

@Suite("Attachment store containment")
struct AttachmentStoreContainmentTests {
    private let fileManager = FileManager.default

    /// A scratch folder holding the store and a file beside it that must
    /// survive whatever the store is asked to do.
    private func makeStore() throws -> (root: URL, store: AttachmentStore, outside: URL) {
        let root = fileManager.temporaryDirectory
            .appending(path: "ContainmentTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let base = root.appending(path: "Custodian/Attachments", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        let outsideFolder = root.appending(path: "Preferences", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: outsideFolder, withIntermediateDirectories: true)
        let outside = outsideFolder.appending(path: "settings.plist")
        try Data("keep me".utf8).write(to: outside)
        return (root, AttachmentStore(baseURL: base), outside)
    }

    @Test("Removing a path that climbs out of the store removes nothing", arguments: [
        "../../Preferences/settings.plist",
        "a/../../../Preferences/settings.plist",
        "..",
        "a/..",
        "/etc/hosts",
    ])
    func removalStaysInside(path: String) async throws {
        let (root, store, outside) = try makeStore()
        defer { try? fileManager.removeItem(at: root) }
        await store.removeFile(atRelativePath: path)
        #expect(fileManager.fileExists(atPath: outside.path))
        #expect(fileManager.fileExists(atPath: store.baseURL.path))
    }

    @Test("A path that climbs out resolves to a file that doesn't exist; a normal one is unchanged")
    func urlsStayInside() throws {
        let (root, store, _) = try makeStore()
        defer { try? fileManager.removeItem(at: root) }
        let escaped = store.url(forRelativePath: "../../Preferences/settings.plist")
        #expect(escaped.path.hasPrefix(store.baseURL.path))
        #expect(!fileManager.fileExists(atPath: escaped.path))
        #expect(store.containedURL(forRelativePath: "") == nil)
        #expect(store.url(forRelativePath: "ABC/letter.pdf") == store.baseURL.appending(path: "ABC/letter.pdf"))
        #expect(store.url(forRelativePath: "ABC/./x/../letter.pdf").path == store.baseURL.appending(path: "ABC/letter.pdf").path)
    }

    @Test("Setting aside or bringing back a path outside the store is refused")
    func setAsideStaysInside() async throws {
        let (root, store, outside) = try makeStore()
        defer { try? fileManager.removeItem(at: root) }
        #expect(await store.setAside(relativePath: "../../Preferences/settings.plist") == nil)
        #expect(await store.bringBack(heldPath: "../../Preferences/settings.plist", to: "ABC/settings.plist") == false)
        #expect(fileManager.fileExists(atPath: outside.path))
    }

    @Test("A stored file's name can't carry it out of its folder", arguments: [
        ("../../../Preferences/evil.plist", "evil.plist"),
        ("..", "Attachment"),
        ("", "Attachment"),
        ("letter.pdf", "letter.pdf"),
    ])
    func storedNamesStayInside(name: String, expected: String) async throws {
        let (root, store, _) = try makeStore()
        defer { try? fileManager.removeItem(at: root) }
        let stored = try await store.store(data: Data("x".utf8), fileName: name, contentType: nil)
        #expect(stored.fileName == expected)
        #expect(AttachmentStore.containedComponents(stored.relativePath)?.count == 2)
        #expect(fileManager.fileExists(atPath: store.url(forRelativePath: stored.relativePath).path))
        #expect(!fileManager.fileExists(atPath: root.appending(path: "Preferences/evil.plist").path))
    }

    @Test("A normal stored file is still removed with its folder, set aside and brought back")
    func normalPathsStillWork() async throws {
        let (root, store, _) = try makeStore()
        defer { try? fileManager.removeItem(at: root) }
        let stored = try await store.store(data: Data("x".utf8), fileName: "letter.pdf", contentType: .pdf)
        let held = try #require(await store.setAside(relativePath: stored.relativePath))
        #expect(!fileManager.fileExists(atPath: store.url(forRelativePath: stored.relativePath).path))
        #expect(await store.bringBack(heldPath: held, to: stored.relativePath))
        #expect(fileManager.fileExists(atPath: store.url(forRelativePath: stored.relativePath).path))
        await store.removeFile(atRelativePath: stored.relativePath)
        #expect(!fileManager.fileExists(atPath: store.url(forRelativePath: stored.relativePath).deletingLastPathComponent().path))
    }
}

@Suite("Hostile archives")
struct HostileArchiveTests {
    /// An archive whose ZIP64 record claims `count` entries at `offset`.
    private func zip64Archive(count: UInt64, offset: UInt64) -> Data {
        func le64(_ value: UInt64, into data: inout Data) {
            data.append(le32: UInt32(truncatingIfNeeded: value))
            data.append(le32: UInt32(truncatingIfNeeded: value >> 32))
        }
        var archive = Data()
        // ZIP64 end-of-central-directory record (56 bytes), at offset 0.
        archive.append(le32: 0x0606_4B50)
        le64(44, into: &archive)
        archive.append(le16: 45); archive.append(le16: 45)
        archive.append(le32: 0); archive.append(le32: 0)
        le64(count, into: &archive)
        le64(count, into: &archive)
        le64(0, into: &archive)
        le64(offset, into: &archive)
        // ZIP64 locator (20 bytes), pointing at the record.
        archive.append(le32: 0x0706_4B50)
        archive.append(le32: 0)
        le64(0, into: &archive)
        archive.append(le32: 1)
        // End-of-central-directory record with the "see ZIP64" markers.
        archive.append(le32: 0x0605_4B50)
        archive.append(le16: 0); archive.append(le16: 0)
        archive.append(le16: 0xFFFF); archive.append(le16: 0xFFFF)
        archive.append(le32: 0xFFFF_FFFF); archive.append(le32: 0xFFFF_FFFF)
        archive.append(le16: 0)
        return archive
    }

    @Test("A ZIP64 archive claiming impossible counts or offsets is refused, not crashed on", arguments: [
        (UInt64.max, UInt64(0)),
        (UInt64(1), UInt64.max),
        (UInt64(Int.max), UInt64(Int.max)),
        (UInt64(1) << 40, UInt64(0)),
    ])
    func impossibleZip64(count: UInt64, offset: UInt64) {
        #expect(throws: (any Error).self) { try ZipReader(data: zip64Archive(count: count, offset: offset)) }
    }

    @Test("An entry whose size or offset runs past the archive is damaged, not a crash", arguments: [
        (Int.max, 0),
        (10, Int.max),
        (Int.max, Int.max - 10),
        (-1, 0),
        (10, -5),
    ])
    func impossibleEntry(compressedSize: Int, localHeaderOffset: Int) throws {
        let zip = try ZipReader(data: TestZip.make([("letter.txt", Data("hello".utf8))], deflate: false))
        let entry = ZipEntry(
            path: "letter.txt", compressedSize: compressedSize, uncompressedSize: 5, method: 0,
            isEncrypted: false, modifiedAt: nil, localHeaderOffset: localHeaderOffset
        )
        #expect(throws: (any Error).self) { try zip.contents(of: entry) }
    }
}

@Suite("Backups built from links")
struct BackupStructureTests {
    private let fileManager = FileManager.default

    private func makePayload() throws -> URL {
        let root = fileManager.temporaryDirectory
            .appending(path: "BackupStructureTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let database = root.appending(path: "Database", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: database, withIntermediateDirectories: true)
        try Data("store".utf8).write(to: database.appending(path: "default.store"))
        try fileManager.createDirectory(
            at: root.appending(path: "Attachments/Attachments/ABC", directoryHint: .isDirectory),
            withIntermediateDirectories: true
        )
        try Data("pdf".utf8).write(to: root.appending(path: "Attachments/Attachments/ABC/letter.pdf"))
        return root
    }

    @Test("A normal backup layout passes")
    func normalLayout() throws {
        let payload = try makePayload()
        defer { try? fileManager.removeItem(at: payload) }
        #expect(BackupService.hasSafeStructure(payloadRoot: payload))
    }

    @Test("A backup whose attachments folder, linked-files folder or database is a link is refused", arguments: [
        "Attachments/Attachments", "Attachments", "LinkedFiles", "Database/default.store", "Database",
    ])
    func linksAreRefused(path: String) throws {
        let payload = try makePayload()
        defer { try? fileManager.removeItem(at: payload) }
        let elsewhere = fileManager.temporaryDirectory
            .appending(path: "BackupStructureTests-target-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: elsewhere, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: elsewhere) }

        let victim = payload.appending(path: path)
        try? fileManager.removeItem(at: victim)
        try fileManager.createSymbolicLink(at: victim, withDestinationURL: elsewhere)
        #expect(!BackupService.hasSafeStructure(payloadRoot: payload))
    }
}

@Suite("Report CSV cells")
struct ReportCSVSafetyTests {
    @Test("Text that would run as a spreadsheet formula is exported as text; numbers are untouched")
    func formulasAreNeutralized() {
        #expect(ReportValue.text("=HYPERLINK(\"https://example.org\",\"Open\")").csvText() == "'=HYPERLINK(\"https://example.org\",\"Open\")")
        #expect(ReportValue.text("@SUM(A1)").csvText() == "'@SUM(A1)")
        #expect(ReportValue.text("+1 555 0100").csvText() == "'+1 555 0100")
        #expect(ReportValue.text("Township of Example").csvText() == "Township of Example")
        #expect(ReportValue.count(-3).csvText() == "-3")
    }
}

@Suite("FOIA.gov refresh destination")
@MainActor
struct FOIAGovDestinationTests {
    @Test("Only FOIA.gov's API over HTTPS is ever sent the key")
    func onlyFOIAGov() throws {
        #expect(FederalDirectoryStore.isFOIAGov(try #require(URL(string: "https://api.foia.gov/api/agency_components?page=2"))))
        #expect(!FederalDirectoryStore.isFOIAGov(try #require(URL(string: "http://api.foia.gov/api/agency_components"))))
        #expect(!FederalDirectoryStore.isFOIAGov(try #require(URL(string: "https://api.foia.gov.example.org/api"))))
        #expect(!FederalDirectoryStore.isFOIAGov(try #require(URL(string: "https://example.org/api/agency_components"))))
        #expect(FederalDirectoryStore.isFOIAGov(try #require(FederalDirectoryStore.firstPageURL(apiKey: "DEMO"))))
    }
}

@Suite("Files an assistant may hand over")
struct AssistantFilePolicyTests {
    private let home = "/Users/example"

    @Test("Credential and private-data locations are refused", arguments: [
        "/Users/example/.ssh/id_ed25519",
        "/Users/example/.aws/credentials",
        "/Users/example/.config/gh/hosts.yml",
        "/Users/example/.netrc",
        "/Users/example/Documents/.hidden/notes.txt",
        "/Users/example/Library/Keychains/login.keychain-db",
        "/Users/example/Library/Application Support/Browser/Login Data",
        "/Users/example/Library/Cookies/Cookies.binarycookies",
        "/Users/example/Documents/../.ssh/id_rsa",
        "/etc/master.passwd",
        "/Library/Keychains/System.keychain",
    ])
    func refused(path: String) {
        #expect(AssistantFilePolicy.refusal(forPath: path, home: home) != nil)
    }

    @Test("Ordinary documents, cloud folders and other volumes are allowed", arguments: [
        "/Users/example/Documents/OPRA/response.pdf",
        "/Users/example/Downloads/records.zip",
        "/Users/example/Desktop/letter.eml",
        "/Users/example/Library/Mobile Documents/com~apple~CloudDocs/Records/file.pdf",
        "/Users/example/Library/CloudStorage/Provider/Records/file.pdf",
        "/Volumes/Archive/records.pdf",
        "/tmp/scratch/table.csv",
    ])
    func allowed(path: String) {
        #expect(AssistantFilePolicy.refusal(forPath: path, home: home) == nil)
    }
}

@Suite("App lock")
@MainActor
struct AppLockTests {
    private func makeSettings(lockEnabled: Bool) throws -> AppSettings {
        let settings = AppSettings(store: try #require(UserDefaults(suiteName: "AppLockTests-\(UUID().uuidString)")))
        settings.appLockEnabled = lockEnabled
        return settings
    }

    @Test("The idle rule: never when off, and only once the whole time has passed")
    func idleRule() {
        #expect(!AppLockPolicy.shouldLockForIdle(idleSeconds: 100_000, idleMinutes: 0))
        #expect(!AppLockPolicy.shouldLockForIdle(idleSeconds: 899, idleMinutes: 15))
        #expect(AppLockPolicy.shouldLockForIdle(idleSeconds: 900, idleMinutes: 15))
        #expect(AppLockPolicy.idleChoices.contains(AppLockPolicy.defaultIdleMinutes))
        #expect(AppLockPolicy.idleChoices.contains(0))
    }

    @Test("New installs lock on sleep and after 15 unused minutes once the lock is on")
    func defaults() throws {
        let settings = try makeSettings(lockEnabled: false)
        #expect(settings.autoLockOnSleep)
        #expect(settings.autoLockIdleMinutes == 15)
    }

    @Test("With the lock on, the app starts locked and nothing but authentication opens it")
    func startsLocked() throws {
        let lock = AppLockService(settings: try makeSettings(lockEnabled: true))
        #expect(lock.isLocked)
    }

    @Test("Sleep or a locked screen locks the app, unless that setting is off or the lock is off")
    func sleepLocks() throws {
        let off = AppLockService(settings: try makeSettings(lockEnabled: false))
        off.systemWentAway()
        #expect(!off.isLocked)

        let settings = try makeSettings(lockEnabled: false)
        let lock = AppLockService(settings: settings)
        settings.appLockEnabled = true
        #expect(!lock.isLocked)
        settings.autoLockOnSleep = false
        lock.systemWentAway()
        #expect(!lock.isLocked)
        settings.autoLockOnSleep = true
        lock.systemWentAway()
        #expect(lock.isLocked)
    }

    @Test("An unused Mac locks the app after the chosen time, and never when set to Never")
    func idleLocks() throws {
        let settings = try makeSettings(lockEnabled: false)
        let lock = AppLockService(settings: settings)
        settings.appLockEnabled = true
        settings.autoLockIdleMinutes = 5
        lock.idleTimeChanged(to: 299)
        #expect(!lock.isLocked)
        settings.autoLockIdleMinutes = 0
        lock.idleTimeChanged(to: 86_400)
        #expect(!lock.isLocked)
        settings.autoLockIdleMinutes = 5
        lock.idleTimeChanged(to: 300)
        #expect(lock.isLocked)
    }

    @Test("A restored backup can make the lock stricter, never looser")
    func restoreOnlyTightens() throws {
        let settings = try makeSettings(lockEnabled: true)
        settings.autoLockOnSleep = true
        settings.autoLockIdleMinutes = 5

        var loose = SettingsSnapshot()
        loose.appLockEnabled = false
        loose.autoLockOnSleep = false
        loose.autoLockIdleMinutes = 0
        loose.apply(to: settings)
        #expect(settings.appLockEnabled)
        #expect(settings.autoLockOnSleep)
        #expect(settings.autoLockIdleMinutes == 5)

        var longer = SettingsSnapshot()
        longer.autoLockIdleMinutes = 60
        longer.apply(to: settings)
        #expect(settings.autoLockIdleMinutes == 5)

        var strict = SettingsSnapshot()
        strict.autoLockIdleMinutes = 1
        strict.apply(to: settings)
        #expect(settings.autoLockIdleMinutes == 1)

        settings.autoLockIdleMinutes = 0
        var fromNever = SettingsSnapshot()
        fromNever.autoLockIdleMinutes = 30
        fromNever.apply(to: settings)
        #expect(settings.autoLockIdleMinutes == 30)
    }

    @Test("The lock settings travel in a backup")
    func snapshotCarriesLockSettings() throws {
        let settings = try makeSettings(lockEnabled: true)
        settings.autoLockIdleMinutes = 30
        let snapshot = SettingsSnapshot.capture(from: settings)
        #expect(snapshot.autoLockOnSleep == true)
        #expect(snapshot.autoLockIdleMinutes == 30)
    }
}
