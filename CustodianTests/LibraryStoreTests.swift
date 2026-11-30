//
//  LibraryStoreTests.swift
//  CustodianTests
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The launch path that opens the library: one store location for open,
//  backup and restore; no CloudKit, ever; a safety copy before every
//  open; a library from before the App Group brought over, never
//  overwritten; and an upgrade from a populated 1.3 (V6) store, WAL and
//  all, that arrives with every row.
//
//  Written after 2026-11-30, when CloudKit's account-change reset emptied
//  a 211-request library at launch.
//

import CryptoKit
import Foundation
import SQLite3
import SwiftData
import Testing
@testable import Custodian

@Suite("Library store: location, safety and upgrade")
@MainActor
struct LibraryStoreTests {
    private let fileManager = FileManager.default

    /// A scratch app container and group container.
    private func makeLocation() throws -> (LibraryLocation, URL) {
        let root = fileManager.temporaryDirectory
            .appending(path: "LibraryStoreTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let support = root.appending(path: "Container/Library/Application Support", directoryHint: .isDirectory)
        let group = root.appending(path: "Group", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: support, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: group, withIntermediateDirectories: true)
        return (LibraryLocation.resolve(applicationSupport: support, groupContainer: group), root)
    }

    private func digest(_ url: URL) throws -> String {
        SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
    }

    /// Writes `count` requests under the current schema and closes the store.
    private func writeCurrentStore(at storeURL: URL, requests count: Int) throws {
        try fileManager.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(schema: schema, url: storeURL, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, migrationPlan: CustodianMigrationPlan.self, configurations: [configuration])
        for index in 0..<count {
            let request = RecordsRequest()
            request.title = "Request \(index)"
            container.mainContext.insert(request)
        }
        try container.mainContext.save()
    }

    // MARK: Location

    @Test("The store lives in the App Group's Application Support when the build has its group")
    func groupLocation() {
        let support = URL(filePath: "/Users/x/Library/Containers/app/Data/Library/Application Support", directoryHint: .isDirectory)
        let group = URL(filePath: "/Users/x/Library/Group Containers/TEAM.app", directoryHint: .isDirectory)
        let location = LibraryLocation.resolve(applicationSupport: support, groupContainer: group)
        #expect(location.storeURL.path == "/Users/x/Library/Group Containers/TEAM.app/Library/Application Support/default.store")
        #expect(location.containerStoreURL.path == support.appending(path: "default.store").path)
        #expect(location.safetyCopiesDirectory.lastPathComponent == "Safety Copies")
    }

    @Test("Without the group the store stays in the app container")
    func containerLocation() {
        let support = URL(filePath: "/tmp/support", directoryHint: .isDirectory)
        let location = LibraryLocation.resolve(applicationSupport: support, groupContainer: nil)
        #expect(location.storeURL == location.containerStoreURL)
    }

    @Test("An unexpanded or missing App Group in Info.plist is ignored")
    func appGroupFromInfoPlist() {
        // The unit-test bundle names no group.
        #expect(LibraryLocation.appGroupIdentifier(bundle: Bundle(for: BundleToken.self)) == nil)
    }

    // MARK: No CloudKit

    @Test("The library opens at the explicit URL with no CloudKit container, whatever the old iCloud setting says")
    func neverCloudKit() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        let defaults = try #require(UserDefaults(suiteName: "LibraryStoreTests-\(UUID().uuidString)"))
        defaults.set(true, forKey: AppSettings.retiredICloudSyncKey)
        AppSettings(store: defaults).retireICloudSync()
        #expect(defaults.object(forKey: AppSettings.retiredICloudSyncKey) as? Bool == false)

        let configuration = PersistenceController.configuration(for: location)
        #expect(configuration.cloudKitContainerIdentifier == nil)
        #expect(configuration.url == location.storeURL)

        let container = try PersistenceController.openContainer(location: location)
        #expect(container.configurations.allSatisfy { $0.cloudKitContainerIdentifier == nil })
        #expect(PersistenceController.storeURL(of: container) == location.storeURL)
        #expect(fileManager.fileExists(atPath: location.storeURL.path))
        #expect(!fileManager.fileExists(atPath: location.containerStoreURL.path))
    }

    // MARK: Restore

    @Test("A staged restore puts the database where the app opens it, and keeps the replaced one")
    func restoreTargetsStoreDirectory() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try fileManager.createDirectory(at: location.storeDirectory, withIntermediateDirectories: true)
        try Data("CURRENT-STORE".utf8).write(to: location.storeURL)
        let pendingDatabase = location.applicationSupport.appending(path: "PendingRestore/Database", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: pendingDatabase, withIntermediateDirectories: true)
        try Data("RESTORED-STORE".utf8).write(to: pendingDatabase.appending(path: "default.store"))

        #expect(BackupService.applyPendingRestoreIfNeeded(
            applicationSupport: location.applicationSupport,
            storeDirectory: location.storeDirectory
        ))
        #expect(try String(contentsOf: location.storeURL, encoding: .utf8) == "RESTORED-STORE")
        #expect(!fileManager.fileExists(atPath: location.containerStoreURL.path))
        let safety = try #require(try fileManager.contentsOfDirectory(atPath: location.applicationSupport.path)
            .first { $0.hasPrefix("PreRestore-") })
        let kept = location.applicationSupport.appending(path: "\(safety)/Database/default.store")
        #expect(try String(contentsOf: kept, encoding: .utf8) == "CURRENT-STORE")
    }

    // MARK: Adoption

    @Test("A library from before the App Group is copied over, and its original stays put")
    func adoptsContainerStore() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try writeCurrentStore(at: location.containerStoreURL, requests: 12)
        let before = try digest(location.containerStoreURL)

        #expect(LibrarySafety.adoptContainerStoreIfNeeded(location: location) == .adopted(requests: 12))
        #expect(try LibrarySafety.requestCount(in: location.storeURL) == 12)
        #expect(try digest(location.containerStoreURL) == before)
        let container = try PersistenceController.openContainer(location: location)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<RecordsRequest>()) == 12)
        // Nothing left behind but the store.
        let leftovers = try fileManager.contentsOfDirectory(atPath: location.storeDirectory.path)
        #expect(!leftovers.contains { $0.hasPrefix("Adopting-") })
    }

    @Test("A store already in the group container is never replaced by the container's")
    func neverOverwritesGroupStore() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try writeCurrentStore(at: location.containerStoreURL, requests: 210)
        try writeCurrentStore(at: location.storeURL, requests: 211)
        let before = try digest(location.storeURL)

        #expect(LibrarySafety.adoptContainerStoreIfNeeded(location: location) == .notNeeded)
        #expect(try digest(location.storeURL) == before)
        #expect(try LibrarySafety.requestCount(in: location.storeURL) == 211)
    }

    @Test("A damaged container store is left alone and nothing is created in its place")
    func damagedContainerStore() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try Data("not a database".utf8).write(to: location.containerStoreURL)

        guard case .failed = LibrarySafety.adoptContainerStoreIfNeeded(location: location) else {
            Issue.record("Expected the copy to fail")
            return
        }
        #expect(!fileManager.fileExists(atPath: location.storeURL.path))
        #expect(try String(contentsOf: location.containerStoreURL, encoding: .utf8) == "not a database")
    }

    // MARK: Safety copies

    @Test("Each launch keeps a readable copy of a library with requests, the newest seven")
    func safetyCopies() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try writeCurrentStore(at: location.storeURL, requests: 5)

        let start = Date(timeIntervalSince1970: 1_800_000_000)
        for minute in 0..<10 {
            #expect(LibrarySafety.takeSafetyCopy(location: location, now: start.addingTimeInterval(Double(minute) * 60)) != nil)
        }
        let copies = LibrarySafety.safetyCopies(in: location.safetyCopiesDirectory)
        #expect(copies.count == LibrarySafety.safetyCopyLimit)
        let newest = try #require(copies.last)
        #expect(newest.lastPathComponent.hasSuffix("-5req.store"))
        #expect(try LibrarySafety.requestCount(in: newest) == 5)
        // The oldest three went; the 10th launch's copy is there.
        #expect(copies.first?.lastPathComponent.contains("-080300-") == true)
    }

    @Test("An empty library never pushes out a good safety copy")
    func emptyLibraryIsNotCopied() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try writeCurrentStore(at: location.storeURL, requests: 0)
        #expect(LibrarySafety.takeSafetyCopy(location: location) == nil)
        #expect(LibrarySafety.safetyCopies(in: location.safetyCopiesDirectory).isEmpty)
    }

    @Test("A store that won't open is copied aside before anything else happens")
    func preservesUnopenedStore() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        try fileManager.createDirectory(at: location.storeDirectory, withIntermediateDirectories: true)
        try Data("garbage".utf8).write(to: location.storeURL)
        try Data("wal".utf8).write(to: URL(filePath: location.storeURL.path + "-wal"))

        let folder = try #require(LibrarySafety.preserveUnopenedStore(location: location))
        #expect(folder.lastPathComponent.hasPrefix("Unopened-"))
        #expect(try String(contentsOf: folder.appending(path: "default.store"), encoding: .utf8) == "garbage")
        #expect(try String(contentsOf: folder.appending(path: "default.store-wal"), encoding: .utf8) == "wal")
        #expect(try String(contentsOf: location.storeURL, encoding: .utf8) == "garbage")
    }

    // MARK: Upgrades

    /// The launch path of `AppEnvironment.live()`, minus settings and
    /// services: restore, adoption, safety copy, open.
    private func launch(_ location: LibraryLocation) throws -> ModelContainer {
        _ = BackupService.applyPendingRestoreIfNeeded(
            applicationSupport: location.applicationSupport,
            storeDirectory: location.storeDirectory
        )
        LibrarySafety.adoptContainerStoreIfNeeded(location: location)
        LibrarySafety.takeSafetyCopy(location: location)
        return try PersistenceController.openContainer(location: location)
    }

    private struct Counts: Equatable {
        var requests, attachments, workspaces: Int
    }

    private func counts(_ container: ModelContainer) throws -> Counts {
        let context = container.mainContext
        return Counts(
            requests: try context.fetchCount(FetchDescriptor<RecordsRequest>()),
            attachments: try context.fetchCount(FetchDescriptor<Custodian.Attachment>()),
            workspaces: try context.fetchCount(FetchDescriptor<Workspace>())
        )
    }

    @Test("A 1.3 (V6) library of 211 requests, 393 attachments and 9 workspaces, with writes still in its WAL, upgrades intact and reopens intact")
    func upgradesPopulatedV6StoreWithWAL() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        let writerDirectory = root.appending(path: "Writer", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: writerDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: location.storeDirectory, withIntermediateDirectories: true)
        let writerStore = writerDirectory.appending(path: "default.store")
        let submitted = Date(timeIntervalSince1970: 1_780_000_000)

        // Write under the frozen 1.3 schema, then copy the files while the
        // writer is still open: the last saves are only in the WAL, as on
        // 2026-11-30 after the assistant's edits.
        do {
            let schema = Schema(versionedSchema: CustodianSchemaV6.self)
            let configuration = ModelConfiguration(schema: schema, url: writerStore, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            let context = container.mainContext
            let workspaces = (0..<9).map { index -> CustodianSchemaV6.Workspace in
                let workspace = CustodianSchemaV6.Workspace()
                workspace.name = "Workspace \(index)"
                context.insert(workspace)
                return workspace
            }
            var attachmentIndex = 0
            for index in 0..<211 {
                let request = CustodianSchemaV6.RecordsRequest()
                request.title = "Request \(index)"
                request.registerID = String(format: "R-%03d", index)
                request.submittedAt = submitted.addingTimeInterval(Double(index) * 86_400)
                request.workspace = workspaces[index % 9]
                context.insert(request)
                let files = index < 182 ? 2 : 1   // 182 × 2 + 29 × 1 = 393
                for _ in 0..<files {
                    let attachment = CustodianSchemaV6.Attachment()
                    attachment.fileName = "File \(attachmentIndex).pdf"
                    attachment.relativePath = "\(attachmentIndex)/File \(attachmentIndex).pdf"
                    attachment.request = request
                    context.insert(attachment)
                    attachmentIndex += 1
                }
                if index % 50 == 0 { try context.save() }
            }
            try context.save()
            // A last edit that lives only in the WAL.
            let last = CustodianSchemaV6.RecordsRequest()
            last.title = "Filed by an assistant"
            last.registerID = "R-WAL"
            context.insert(last)
            try context.save()
            for suffix in ["", "-wal", "-shm"] {
                let source = URL(filePath: writerStore.path + suffix)
                if fileManager.fileExists(atPath: source.path) {
                    try fileManager.copyItem(at: source, to: URL(filePath: location.storeURL.path + suffix))
                }
            }
            #expect(fileManager.fileExists(atPath: location.storeURL.path + "-wal"))
        }

        let expected = Counts(requests: 212, attachments: 393, workspaces: 9)
        let first = try launch(location)
        #expect(try counts(first) == expected)
        let context = first.mainContext
        let walRow = try context.fetch(FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.registerID == "R-WAL" }))
        #expect(walRow.first?.title == "Filed by an assistant")
        let r100 = try #require(try context.fetch(FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.registerID == "R-100" })).first)
        #expect(r100.title == "Request 100")
        #expect(r100.submittedAt == submitted.addingTimeInterval(100 * 86_400))
        #expect(r100.workspace?.name == "Workspace 1")
        #expect(r100.attachmentList.count == 2)
        #expect(r100.clockPauseList.isEmpty)

        // The safety copy taken before the upgrade holds the whole library.
        let copy = try #require(LibrarySafety.safetyCopies(in: location.safetyCopiesDirectory).last)
        #expect(try LibrarySafety.requestCount(in: copy) == 212)

        // Second launch (the relaunch after an update): nothing changes.
        let second = try PersistenceController.openContainer(location: location)
        #expect(try counts(second) == expected)
    }

    @Test("Updating straight from 1.1.2 (a V4 library in the app container) brings every request into the group container")
    func upgradesV4ContainerStore() throws {
        let (location, root) = try makeLocation()
        defer { try? fileManager.removeItem(at: root) }
        do {
            let schema = Schema(versionedSchema: CustodianSchemaV4.self)
            let configuration = ModelConfiguration(schema: schema, url: location.containerStoreURL, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            for index in 0..<40 {
                let request = CustodianSchemaV4.RecordsRequest()
                request.title = "Old request \(index)"
                request.registerID = "OLD-\(index)"
                container.mainContext.insert(request)
            }
            try container.mainContext.save()
        }

        let container = try launch(location)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<RecordsRequest>()) == 40)
        let old7 = try container.mainContext.fetch(
            FetchDescriptor<RecordsRequest>(predicate: #Predicate { $0.registerID == "OLD-7" })
        )
        #expect(old7.first?.title == "Old request 7")
        #expect(fileManager.fileExists(atPath: location.containerStoreURL.path))
    }

    // MARK: The assistant helper

    @Test("The custodian-mcp helper never opens the library itself")
    func helperNeverOpensStore() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let folders = ["CustodianAssistantBridge", "Shared"]
        var scanned = 0
        for folder in folders {
            let directory = root.appending(path: folder, directoryHint: .isDirectory)
            for name in try fileManager.contentsOfDirectory(atPath: directory.path) where name.hasSuffix(".swift") {
                let source = try String(contentsOf: directory.appending(path: name), encoding: .utf8)
                scanned += 1
                for forbidden in ["import SwiftData", "import CoreData", "import SQLite3", "ModelContainer", "default.store"] {
                    #expect(!source.contains(forbidden), "\(folder)/\(name) mentions \(forbidden)")
                }
            }
        }
        #expect(scanned >= 3)
    }
}

private final class BundleToken {}
