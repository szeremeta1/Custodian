//
//  PersistenceController.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Builds the app's ModelContainer. Offline-first: the store is always
//  local; CloudKit mirroring is layered on only when the user enables
//  iCloud sync (and the build carries the iCloud entitlement).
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

    /// The production container. Falls back gracefully: CloudKit → local →
    /// in-memory, logging each downgrade, so the app always launches.
    static func makeContainer(settings: AppSettings) -> ModelContainer {
        let schema = Schema(versionedSchema: CurrentSchema.self)

        if settings.iCloudSyncEnabled {
            do {
                let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .automatic)
                return try ModelContainer(
                    for: schema,
                    migrationPlan: CustodianMigrationPlan.self,
                    configurations: [configuration]
                )
            } catch {
                logger.error("CloudKit-backed container unavailable (missing entitlement or account); falling back to local store: \(error)")
            }
        }

        do {
            let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
            return try ModelContainer(
                for: schema,
                migrationPlan: CustodianMigrationPlan.self,
                configurations: [configuration]
            )
        } catch {
            logger.critical("Persistent store failed to open; running in memory: \(error)")
            openFailure = String(describing: error)
            return makeInMemoryContainer()
        }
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
