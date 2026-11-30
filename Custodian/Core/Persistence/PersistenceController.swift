//
//  PersistenceController.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Builds the app's ModelContainer. The library is local, always: no
//  CloudKit mirroring. Apple's mirroring deletes every local row when it
//  decides the iCloud identity changed, which is how the 2026-11-30
//  library was emptied at launch; iCloud sync was removed for that.
//

import Foundation
import OSLog
import SwiftData

@MainActor
enum PersistenceController {
    static let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Persistence")

    /// Why the library on disk couldn't be opened, when the app fell back
    /// to an empty in-memory one. The window says so at once: an empty
    /// library that looks normal invites work that is never saved.
    private(set) static var openFailure: String?
    /// Where a copy of the store that wouldn't open was kept.
    private(set) static var unopenedCopy: URL?

    /// The configuration the app's library opens with: the explicit store
    /// URL from `LibraryLocation`, never CloudKit.
    static func configuration(for location: LibraryLocation) -> ModelConfiguration {
        ModelConfiguration(
            schema: Schema(versionedSchema: CurrentSchema.self),
            url: location.storeURL,
            cloudKitDatabase: .none
        )
    }

    /// The production container. If the store won't open, its files are
    /// copied aside first and the app runs on an empty in-memory library
    /// that says so; the store itself is never removed or replaced.
    static func makeContainer(location: LibraryLocation) -> ModelContainer {
        do {
            return try openContainer(location: location)
        } catch {
            logger.critical("Persistent store failed to open; running in memory: \(error)")
            unopenedCopy = LibrarySafety.preserveUnopenedStore(location: location)
            openFailure = String(describing: error)
            return makeInMemoryContainer()
        }
    }

    /// Opens (and if needed migrates) the library at `location`; throws
    /// rather than falling back. Tests and the real-store check use this.
    static func openContainer(location: LibraryLocation) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: location.storeDirectory, withIntermediateDirectories: true)
        return try ModelContainer(
            for: Schema(versionedSchema: CurrentSchema.self),
            migrationPlan: CustodianMigrationPlan.self,
            configurations: [configuration(for: location)]
        )
    }

    /// In-memory container for previews and tests. The unique name isolates
    /// parallel test suites from each other, and CloudKit is explicitly
    /// disabled — with iCloud entitlements present, the `.automatic` default
    /// would otherwise try to mirror an in-memory store.
    static func makeInMemoryContainer() -> ModelContainer {
        let schema = Schema(versionedSchema: CurrentSchema.self)
        let configuration = ModelConfiguration(
            "InMemory-\(UUID().uuidString)",
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Unable to create an in-memory model container: \(error)")
        }
    }

    /// Where the store lives on disk — shown in Settings.
    static func storeURL(of container: ModelContainer) -> URL? {
        container.configurations.first?.url
    }
}
