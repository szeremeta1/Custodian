//
//  BackupService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Whole-library backup and restore. A backup is a zip with the same layout
//  as a hand-made copy of the container (Database/ + Attachments/ + optional
//  Manifest.json + Settings.json), so archives made by hand from the sandbox
//  container restore just as well as app-exported ones. App-made backups
//  hold the database as one consistent snapshot file, without -shm/-wal.
//
//  Restores are staged: the zip's contents are validated and parked in
//  Application Support/PendingRestore, and the swap happens on next launch —
//  before the ModelContainer opens the store — with the replaced data kept
//  in a PreRestore-<timestamp> safety folder.
//

import CryptoKit
import Foundation
import OSLog
import SQLite3
import SwiftData

/// Written into app-exported backups. Absent from hand-made archives,
/// which are still restorable.
nonisolated struct BackupManifest: Codable, Sendable {
    var formatVersion: Int
    var appVersion: String
    var createdAt: Date
    var databaseByteCount: Int64
    var attachmentFileCount: Int
    /// Linked (not copied) attachments carried in LinkedFiles/. Absent
    /// from backups made before linked files were included.
    var linkedFileCount: Int?
    /// Linked attachments whose original file couldn't be read, so they
    /// are not in this backup.
    var missingLinkedFileCount: Int?
}

/// A linked attachment's original file, to be copied into a backup under
/// its key. The key is derived from the attachment's stored bookmark,
/// which the database carries through a restore unchanged, so the copy
/// can be matched back to its attachment without a schema change.
nonisolated struct LinkedFileSource: Sendable {
    var key: String
    /// The original file, or nil when its bookmark no longer resolves.
    var url: URL?
}

/// The requester identity and preferences, carried inside backups so a
/// restore onto a fresh machine brings letters' tokens along.
nonisolated struct SettingsSnapshot: Codable, Sendable {
    var requesterName: String?
    var requesterAddress: String?
    var requesterEmail: String?
    var requesterPhone: String?
    /// Nil in backups made before other own addresses existed.
    var otherOwnAddresses: [String]?
    var appearance: String?
    var attachmentStorageMode: String?
    var notificationsEnabled: Bool?
    var notifyDueSoon: Bool?
    var dueSoonLeadDays: Int?
    var notifyDueToday: Bool?
    var notifyOverdue: Bool?
    /// Nil in backups made before follow-up reminders existed.
    var notifyFollowUp: Bool?
    /// What the Dock badge counts, and whether the menu bar item shows;
    /// nil in backups made before either existed.
    var dockBadgeMode: String?
    var showMenuBarItem: Bool?
    var appLockEnabled: Bool?
    /// Nil in backups made before the app could lock itself.
    var autoLockOnSleep: Bool?
    var autoLockIdleMinutes: Int?
    /// Nil in backups made before backups could be encrypted.
    var encryptBackups: Bool?
    var preferredEmailClient: String?
    var feeContactThreshold: String?
    var requestSortKey: String?
    var requestSortAscending: Bool?
    /// Saved reports (JSON); nil in backups made before reports could be saved.
    var savedReports: String?
    /// Smart lists (JSON); nil in backups made before filters could be saved.
    var smartLists: String?
    /// Settings → Printing (JSON, logo included); nil in backups made before printing was customizable.
    var printProfile: String?
    /// The law new requests use by default; nil in backups made before it
    /// was carried.
    var defaultLawID: String?
    /// Column mappings remembered per spreadsheet layout.
    var importMappingPresets: Data?
    /// The import batch holding the sample library, if the backed-up
    /// library had it loaded.
    var sampleDataBatchID: String?

    @MainActor
    static func capture(from settings: AppSettings) -> SettingsSnapshot {
        SettingsSnapshot(
            requesterName: settings.requesterName,
            requesterAddress: settings.requesterAddress,
            requesterEmail: settings.requesterEmail,
            requesterPhone: settings.requesterPhone,
            otherOwnAddresses: settings.otherOwnAddresses,
            appearance: settings.appearanceRaw,
            attachmentStorageMode: settings.attachmentStorageModeRaw,
            notificationsEnabled: settings.notificationsEnabled,
            notifyDueSoon: settings.notifyDueSoon,
            dueSoonLeadDays: settings.dueSoonLeadDays,
            notifyDueToday: settings.notifyDueToday,
            notifyOverdue: settings.notifyOverdue,
            notifyFollowUp: settings.notifyFollowUp,
            dockBadgeMode: settings.dockBadgeModeRaw,
            showMenuBarItem: settings.showMenuBarItem,
            appLockEnabled: settings.appLockEnabled,
            autoLockOnSleep: settings.autoLockOnSleep,
            autoLockIdleMinutes: settings.autoLockIdleMinutes,
            encryptBackups: settings.encryptBackups,
            preferredEmailClient: settings.preferredEmailClientRaw,
            feeContactThreshold: settings.feeContactThreshold,
            requestSortKey: settings.requestSortKeyRaw,
            requestSortAscending: settings.requestSortAscending,
            savedReports: settings.savedReportsJSON,
            smartLists: settings.smartListsJSON,
            printProfile: settings.printProfileJSON,
            defaultLawID: settings.defaultLawID,
            importMappingPresets: settings.importMappingPresetsData,
            sampleDataBatchID: settings.sampleDataBatchID
        )
    }

    /// Applies every captured value; nils (fields added after the backup
    /// was made) leave the current value untouched. The last-backup stamp,
    /// Setup Assistant progress and AI assistant access are deliberately
    /// not carried across machines: restoring a backup must never quietly
    /// let assistants in. For the same reason the app lock is only
    /// ever tightened.
    @MainActor
    func apply(to settings: AppSettings) {
        if let requesterName { settings.requesterName = requesterName }
        if let requesterAddress { settings.requesterAddress = requesterAddress }
        if let requesterEmail { settings.requesterEmail = requesterEmail }
        if let requesterPhone { settings.requesterPhone = requesterPhone }
        if let otherOwnAddresses { settings.otherOwnAddresses = AppSettings.ownAddressList(from: otherOwnAddresses.joined(separator: "\n")) }
        if let appearance { settings.appearanceRaw = appearance }
        if let attachmentStorageMode { settings.attachmentStorageModeRaw = attachmentStorageMode }
        if let notificationsEnabled { settings.notificationsEnabled = notificationsEnabled }
        if let notifyDueSoon { settings.notifyDueSoon = notifyDueSoon }
        if let dueSoonLeadDays { settings.dueSoonLeadDays = dueSoonLeadDays }
        if let notifyDueToday { settings.notifyDueToday = notifyDueToday }
        if let notifyOverdue { settings.notifyOverdue = notifyOverdue }
        if let notifyFollowUp { settings.notifyFollowUp = notifyFollowUp }
        if let dockBadgeMode { settings.dockBadgeModeRaw = dockBadgeMode }
        if let showMenuBarItem { settings.showMenuBarItem = showMenuBarItem }
        // A backup can turn the lock on, never off: restoring an archive
        // made on an unlocked Mac must not quietly unlock this one.
        if appLockEnabled == true { settings.appLockEnabled = true }
        if autoLockOnSleep == true { settings.autoLockOnSleep = true }
        if let autoLockIdleMinutes, autoLockIdleMinutes > 0,
           settings.autoLockIdleMinutes == 0 || autoLockIdleMinutes < settings.autoLockIdleMinutes {
            settings.autoLockIdleMinutes = autoLockIdleMinutes
        }
        if encryptBackups == true { settings.encryptBackups = true }
        if let preferredEmailClient { settings.preferredEmailClientRaw = preferredEmailClient }
        if let feeContactThreshold { settings.feeContactThreshold = feeContactThreshold }
        if let requestSortKey { settings.requestSortKeyRaw = requestSortKey }
        if let requestSortAscending { settings.requestSortAscending = requestSortAscending }
        if let savedReports { settings.savedReportsJSON = savedReports }
        if let smartLists { settings.smartListsJSON = smartLists }
        if let printProfile { settings.printProfileJSON = printProfile }
        if let defaultLawID { settings.defaultLawID = defaultLawID }
        if let importMappingPresets { settings.importMappingPresetsData = importMappingPresets }
        // Names a row in the library being replaced, so the current value
        // can't outlive it: a backup that doesn't say has no sample library.
        settings.sampleDataBatchID = sampleDataBatchID ?? ""
    }
}

/// How long ago the last backup was made, in calendar days (start of day
/// in the user's calendar, not 24-hour spans), and whether that's long
/// enough to say something.
nonisolated enum BackupFreshness: Equatable, Sendable {
    case never
    case recent(days: Int)
    case stale(days: Int)

    /// A backup this many days old, or older, is worth a nudge.
    static let staleAfterDays = 30

    init(lastBackup: Date?, now: Date = .now, calendar: Calendar = .current) {
        guard let lastBackup else {
            self = .never
            return
        }
        let days = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: lastBackup),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
        self = days >= Self.staleAfterDays ? .stale(days: days) : .recent(days: max(days, 0))
    }

    /// What to tell the user, or nil when the last backup is recent.
    var warning: String? {
        switch self {
        case .never: "You haven’t backed up yet."
        case .recent: nil
        case .stale(let days): "Your last backup was \(days) days ago."
        }
    }
}

/// What `inspect` found inside a backup zip — enough for the UI to show a
/// meaningful confirmation before anything is replaced.
nonisolated struct BackupContents: Sendable {
    /// Extracted payload root: the directory containing `Database/`.
    var payloadRoot: URL
    /// The temp directory owning the extraction — remove when done.
    var extractionRoot: URL
    var manifest: BackupManifest?
    var settings: SettingsSnapshot?
    var databaseByteCount: Int64
    var attachmentFileCount: Int
    var linkedFileCount: Int
}

nonisolated enum BackupError: Error, LocalizedError {
    case storeMissing
    case snapshotFailed(message: String)
    case zipFailed(underlying: Error?)
    case extractionFailed(status: Int32)
    case notABackup
    case unsafeContents
    case passphraseRequired
    case encryption(EncryptedArchiveError)
    case restoreStagingFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .storeMissing:
            "The database file could not be found, so there is nothing to back up."
        case .snapshotFailed(let message):
            "The database could not be copied for the backup: \(message)"
        case .zipFailed(let underlying):
            "The backup archive could not be created\(underlying.map { ": \($0.localizedDescription)" } ?? ".")"
        case .extractionFailed:
            "The archive could not be opened. It may be damaged or not a zip file."
        case .notABackup:
            "This zip does not look like a Custodian backup — no Database/default.store inside."
        case .unsafeContents:
            "This backup can't be restored: its database or one of its folders is a link to somewhere else, which a real Custodian backup never contains."
        case .passphraseRequired:
            "This backup is encrypted. Enter its passphrase to restore it."
        case .encryption(let error):
            error.errorDescription ?? "The backup could not be encrypted or decrypted."
        case .restoreStagingFailed(let underlying):
            "The restore could not be prepared: \(underlying.localizedDescription)"
        }
    }
}

/// An actor so multi-megabyte copies and compression never block the UI.
actor BackupService {
    static let pendingRestoreDirectoryName = "PendingRestore"
    static let linkedFilesDirectoryName = "LinkedFiles"
    /// Where a restore parks the backup's linked-file copies until the
    /// restored database is open and they can be matched to attachments.
    static let restoredLinkedFilesPath = "Custodian/RestoredLinkedFiles"
    private static let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Backup")

    private let fileManager = FileManager.default

    // MARK: Backup

    /// Assembles Database + Attachments + LinkedFiles (+ manifest and
    /// settings) into a staging folder named after the destination, zips
    /// it, and writes the zip to `destination` (a user-chosen,
    /// sandbox-granted URL). Linked attachments live outside the container,
    /// so their originals are copied in too; one that can't be read is
    /// counted in `missingLinkedFileCount` rather than failing the backup.
    func createBackup(
        storeURL: URL,
        attachmentsURL: URL,
        linkedFiles: [LinkedFileSource] = [],
        settings: SettingsSnapshot?,
        passphrase: String? = nil,
        to destination: URL
    ) throws -> BackupManifest {
        guard fileManager.fileExists(atPath: storeURL.path) else {
            throw BackupError.storeMissing
        }

        let stagingName = destination.deletingPathExtension().lastPathComponent
        let workRoot = fileManager.temporaryDirectory
            .appending(path: "CustodianBackup-\(UUID().uuidString)", directoryHint: .isDirectory)
        let staging = workRoot.appending(path: stagingName, directoryHint: .isDirectory)
        defer { try? fileManager.removeItem(at: workRoot) }

        let databaseDirectory = staging.appending(path: "Database", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: databaseDirectory, withIntermediateDirectories: true)

        // One consistent snapshot of the open store, WAL contents included,
        // as a single self-contained file. Copying default.store, -shm and
        // -wal one after another while Custodian is running can catch them
        // at different moments and produce a backup that won't open.
        let snapshot = databaseDirectory.appending(path: storeURL.lastPathComponent)
        try Self.snapshotDatabase(at: storeURL, to: snapshot)
        let databaseBytes = Self.fileSize(at: snapshot)

        // Mirror the hand-made layout: Attachments/Attachments/<uuid>/file.
        let attachmentsParent = staging.appending(path: "Attachments", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: attachmentsParent, withIntermediateDirectories: true)
        var attachmentCount = 0
        if fileManager.fileExists(atPath: attachmentsURL.path) {
            try fileManager.copyItem(
                at: attachmentsURL,
                to: attachmentsParent.appending(path: "Attachments", directoryHint: .isDirectory)
            )
            attachmentCount = Self.regularFileCount(under: attachmentsURL)
        } else {
            try fileManager.createDirectory(
                at: attachmentsParent.appending(path: "Attachments", directoryHint: .isDirectory),
                withIntermediateDirectories: true
            )
        }

        let linkedDirectory = staging.appending(path: Self.linkedFilesDirectoryName, directoryHint: .isDirectory)
        var linkedCount = 0
        var missingCount = 0
        for linked in linkedFiles {
            guard let source = linked.url, fileManager.isReadableFile(atPath: source.path) else {
                missingCount += 1
                continue
            }
            let folder = linkedDirectory.appending(path: linked.key, directoryHint: .isDirectory)
            do {
                try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
                try fileManager.copyItem(at: source, to: folder.appending(path: source.lastPathComponent))
                linkedCount += 1
            } catch {
                Self.logger.error("Linked file not backed up: \(error.localizedDescription, privacy: .public)")
                try? fileManager.removeItem(at: folder)
                missingCount += 1
            }
        }

        let manifest = BackupManifest(
            formatVersion: 1,
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0",
            createdAt: .now,
            databaseByteCount: databaseBytes,
            attachmentFileCount: attachmentCount,
            linkedFileCount: linkedCount,
            missingLinkedFileCount: missingCount
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: staging.appending(path: "Manifest.json"))
        if let settings {
            try encoder.encode(settings).write(to: staging.appending(path: "Settings.json"))
        }

        if let passphrase {
            // Zip inside the container, then write only the encrypted
            // file to the place the user chose: the plain zip never
            // touches their disk, a shared folder or a cloud drive.
            let plainZip = workRoot.appending(path: "plain.zip")
            try Self.zip(directory: staging, to: plainZip)
            do {
                try EncryptedArchive.encrypt(fileAt: plainZip, to: destination, passphrase: passphrase)
            } catch let error as EncryptedArchiveError {
                throw BackupError.encryption(error)
            }
        } else {
            try Self.zip(directory: staging, to: destination)
        }
        Self.logger.info("Backup written to \(destination.path, privacy: .public)")
        return manifest
    }

    // MARK: Inspection

    /// Extracts a backup zip into temp and validates it, returning enough
    /// detail for a confirmation dialog. Caller must eventually remove
    /// `extractionRoot` (staging a restore does this by moving it).
    ///
    /// An encrypted backup needs its `passphrase`; without one this throws
    /// `passphraseRequired`, so the caller can ask and try again.
    func inspect(backupAt zipURL: URL, passphrase: String? = nil) throws -> BackupContents {
        let extractionRoot = fileManager.temporaryDirectory
            .appending(path: "CustodianRestore-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: extractionRoot, withIntermediateDirectories: true)

        // Copy the zip inside our container first: the extraction runs in a
        // child process, which the user's Powerbox grant does not cover.
        let accessing = zipURL.startAccessingSecurityScopedResource()
        defer { if accessing { zipURL.stopAccessingSecurityScopedResource() } }
        let localZip = extractionRoot.appending(path: "backup.zip")
        if EncryptedArchive.isEncrypted(zipURL) {
            guard let passphrase, !passphrase.isEmpty else {
                try? fileManager.removeItem(at: extractionRoot)
                throw BackupError.passphraseRequired
            }
            do {
                try EncryptedArchive.decrypt(fileAt: zipURL, to: localZip, passphrase: passphrase)
            } catch let error as EncryptedArchiveError {
                try? fileManager.removeItem(at: extractionRoot)
                throw BackupError.encryption(error)
            }
        } else {
            try fileManager.copyItem(at: zipURL, to: localZip)
        }

        let extracted = extractionRoot.appending(path: "extracted", directoryHint: .isDirectory)
        try Self.unzip(archive: localZip, to: extracted)

        guard let payloadRoot = Self.findPayloadRoot(under: extracted) else {
            try? fileManager.removeItem(at: extractionRoot)
            throw BackupError.notABackup
        }
        guard Self.hasSafeStructure(payloadRoot: payloadRoot) else {
            try? fileManager.removeItem(at: extractionRoot)
            throw BackupError.unsafeContents
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = (try? Data(contentsOf: payloadRoot.appending(path: "Manifest.json")))
            .flatMap { try? decoder.decode(BackupManifest.self, from: $0) }
        let settings = (try? Data(contentsOf: payloadRoot.appending(path: "Settings.json")))
            .flatMap { try? decoder.decode(SettingsSnapshot.self, from: $0) }

        let databaseDirectory = payloadRoot.appending(path: "Database", directoryHint: .isDirectory)
        var databaseBytes: Int64 = 0
        for name in (try? fileManager.contentsOfDirectory(atPath: databaseDirectory.path)) ?? [] {
            databaseBytes += Self.fileSize(at: databaseDirectory.appending(path: name))
        }

        return BackupContents(
            payloadRoot: payloadRoot,
            extractionRoot: extractionRoot,
            manifest: manifest,
            settings: settings,
            databaseByteCount: databaseBytes,
            attachmentFileCount: Self.regularFileCount(
                under: Self.attachmentsPayload(in: payloadRoot)
            ),
            linkedFileCount: Self.regularFileCount(
                under: payloadRoot.appending(path: Self.linkedFilesDirectoryName, directoryHint: .isDirectory)
            )
        )
    }

    /// The extension of an encrypted backup: it is not a zip any more, and
    /// must not look like one to Archive Utility.
    nonisolated static let encryptedFileExtension = "custodianbackup"

    /// "Custodian-Backup-2026-12-02.zip", or ".custodianbackup" encrypted.
    nonisolated static func suggestedFileName(
        encrypted: Bool, now: Date = .now, timeZone: TimeZone = .current
    ) -> String {
        "Custodian-Backup-\(dayStamp(now, timeZone: timeZone)).\(encrypted ? encryptedFileExtension : "zip")"
    }

    /// The calendar day where the user is, for file names: "2026-12-02".
    /// (An ISO 8601 date without a time zone is in GMT, which is already
    /// tomorrow on an East Coast evening.)
    nonisolated static func dayStamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day().dateSeparator(.dash))
    }

    /// Whether the file is a passphrase-encrypted backup.
    nonisolated static func isEncryptedBackup(_ url: URL) -> Bool {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return EncryptedArchive.isEncrypted(url)
    }

    /// Removes the temp extraction of an inspected backup the user decided
    /// not to restore.
    func discard(_ contents: BackupContents) {
        try? fileManager.removeItem(at: contents.extractionRoot)
    }

    // MARK: Restore staging

    /// Parks validated backup contents in Application Support/PendingRestore.
    /// The actual swap happens in `applyPendingRestoreIfNeeded()` on next
    /// launch, before the store is opened.
    func stageRestore(
        _ contents: BackupContents,
        applicationSupport: URL = BackupService.defaultApplicationSupport()
    ) throws {
        let pending = applicationSupport.appending(
            path: Self.pendingRestoreDirectoryName, directoryHint: .isDirectory
        )
        do {
            try? fileManager.removeItem(at: pending)
            try fileManager.createDirectory(at: applicationSupport, withIntermediateDirectories: true)
            try fileManager.moveItem(at: contents.payloadRoot, to: pending)
            try? fileManager.removeItem(at: contents.extractionRoot)
        } catch {
            throw BackupError.restoreStagingFailed(underlying: error)
        }
    }

    // MARK: Launch-time apply

    /// Called from the composition root before the ModelContainer is built.
    /// If a staged restore is waiting, the current Database + Attachments are
    /// moved into a PreRestore-<timestamp> safety folder and the staged data
    /// takes their place. Synchronous by design: nothing else may touch the
    /// store while this runs.
    ///
    /// `storeDirectory` is where the database lives (the App Group's
    /// container since 1.2; see LibraryLocation); attachments and the
    /// staging folder stay in `applicationSupport`.
    nonisolated static func applyPendingRestoreIfNeeded(
        applicationSupport: URL = defaultApplicationSupport(),
        storeDirectory: URL? = nil
    ) -> Bool {
        let storeDirectory = storeDirectory ?? applicationSupport
        let fileManager = FileManager.default
        let pending = applicationSupport.appending(
            path: pendingRestoreDirectoryName, directoryHint: .isDirectory
        )
        let pendingDatabase = pending.appending(path: "Database", directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: pendingDatabase.appending(path: "default.store").path) else {
            // A stray, invalid staging directory should not survive.
            if fileManager.fileExists(atPath: pending.path) {
                logger.error("PendingRestore exists but has no database; removing it and keeping the current store")
                try? fileManager.removeItem(at: pending)
            }
            return false
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        let stamp = formatter.string(from: .now)
        let safety = applicationSupport.appending(
            path: "PreRestore-\(stamp)", directoryHint: .isDirectory
        )
        do {
            let safetyDatabase = safety.appending(path: "Database", directoryHint: .isDirectory)
            try fileManager.createDirectory(at: safetyDatabase, withIntermediateDirectories: true)

            let liveStore = storeDirectory.appending(path: "default.store")
            for name in storeFileNames(for: liveStore) {
                let live = storeDirectory.appending(path: name)
                if fileManager.fileExists(atPath: live.path) {
                    try fileManager.moveItem(at: live, to: safetyDatabase.appending(path: name))
                }
            }

            let liveAttachments = applicationSupport.appending(
                path: "Custodian/Attachments", directoryHint: .isDirectory
            )
            if fileManager.fileExists(atPath: liveAttachments.path) {
                try fileManager.moveItem(
                    at: liveAttachments,
                    to: safety.appending(path: "Attachments", directoryHint: .isDirectory)
                )
            }

            for name in storeFileNames(for: liveStore) {
                let staged = pendingDatabase.appending(path: name)
                if fileManager.fileExists(atPath: staged.path) {
                    try fileManager.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
                    try fileManager.moveItem(at: staged, to: storeDirectory.appending(path: name))
                }
            }

            let stagedAttachments = attachmentsPayload(in: pending)
            if fileManager.fileExists(atPath: stagedAttachments.path) {
                try fileManager.createDirectory(
                    at: applicationSupport.appending(path: "Custodian", directoryHint: .isDirectory),
                    withIntermediateDirectories: true
                )
                try fileManager.moveItem(at: stagedAttachments, to: liveAttachments)
            }

            // Linked-file copies wait beside the attachments until the
            // restored database opens; see `relinkRestoredFiles`.
            let restoredLinked = applicationSupport.appending(path: restoredLinkedFilesPath, directoryHint: .isDirectory)
            try? fileManager.removeItem(at: restoredLinked)
            let stagedLinked = pending.appending(path: linkedFilesDirectoryName, directoryHint: .isDirectory)
            if fileManager.fileExists(atPath: stagedLinked.path) {
                try fileManager.createDirectory(
                    at: restoredLinked.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                try fileManager.moveItem(at: stagedLinked, to: restoredLinked)
            }

            try? fileManager.removeItem(at: pending)
            logger.notice("Restore applied; previous data preserved in \(safety.lastPathComponent, privacy: .public)")
            return true
        } catch {
            // Best-effort rollback: the safety folder holds every original
            // file (they move out before staged files move in), so put them
            // back rather than leaving a half-swapped store.
            logger.critical("Restore failed midway, rolling back: \(error)")
            let liveStore = storeDirectory.appending(path: "default.store")
            for name in storeFileNames(for: liveStore) {
                let saved = safety.appending(path: "Database/\(name)")
                guard fileManager.fileExists(atPath: saved.path) else { continue }
                let live = storeDirectory.appending(path: name)
                try? fileManager.removeItem(at: live)
                try? fileManager.moveItem(at: saved, to: live)
            }
            let savedAttachments = safety.appending(path: "Attachments", directoryHint: .isDirectory)
            if fileManager.fileExists(atPath: savedAttachments.path) {
                let liveAttachments = applicationSupport.appending(
                    path: "Custodian/Attachments", directoryHint: .isDirectory
                )
                try? fileManager.removeItem(at: liveAttachments)
                try? fileManager.moveItem(at: savedAttachments, to: liveAttachments)
            }
            try? fileManager.removeItem(at: applicationSupport.appending(
                path: restoredLinkedFilesPath, directoryHint: .isDirectory
            ))
            try? fileManager.removeItem(at: pending)
            return false
        }
    }

    // MARK: Linked files

    /// The key a linked attachment's backup copy is filed under.
    nonisolated static func linkedFileKey(bookmarkData: Data) -> String {
        SHA256.hash(data: bookmarkData).map { String(format: "%02x", $0) }.joined()
    }

    /// Every linked attachment in the library, with its original file
    /// where the bookmark still resolves (access is opened through the
    /// attachment store, which balances it).
    @MainActor
    static func linkedFileSources(context: ModelContext, store: AttachmentStore) -> [LinkedFileSource] {
        let attachments = (try? context.fetch(FetchDescriptor<Attachment>())) ?? []
        var seen = Set<String>()
        return attachments.compactMap { attachment in
            guard attachment.storageMode == .referenced, let bookmark = attachment.bookmarkData else { return nil }
            let key = linkedFileKey(bookmarkData: bookmark)
            guard seen.insert(key).inserted else { return nil }
            return LinkedFileSource(key: key, url: store.resolveReferencedURL(bookmarkData: bookmark)?.url)
        }
    }

    /// After a restore, gives each linked attachment its backed-up copy
    /// when the original can't be reached (another Mac, or the file has
    /// moved or gone): the copy moves into the attachment library and the
    /// attachment becomes a stored one. A link that still works is left
    /// alone and its copy discarded. Returns how many were relinked.
    @MainActor
    @discardableResult
    static func relinkRestoredFiles(
        context: ModelContext,
        attachmentsBaseURL: URL,
        applicationSupport: URL = defaultApplicationSupport(),
        originalIsReachable: (Data) -> Bool = BackupService.linkedOriginalIsReachable
    ) -> Int {
        let fileManager = FileManager.default
        let restored = applicationSupport.appending(path: restoredLinkedFilesPath, directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: restored.path) else { return 0 }

        var relinked = 0
        let attachments = (try? context.fetch(FetchDescriptor<Attachment>())) ?? []
        for attachment in attachments where attachment.storageMode == .referenced {
            guard let bookmark = attachment.bookmarkData else { continue }
            let folder = restored.appending(path: linkedFileKey(bookmarkData: bookmark), directoryHint: .isDirectory)
            guard let copy = (try? fileManager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
            ))?.first else { continue }
            if originalIsReachable(bookmark) { continue }

            let relativeDirectory = UUID().uuidString
            let destinationDirectory = attachmentsBaseURL.appending(path: relativeDirectory, directoryHint: .isDirectory)
            do {
                try fileManager.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
                try fileManager.moveItem(at: copy, to: destinationDirectory.appending(path: copy.lastPathComponent))
            } catch {
                logger.error("Restored linked file could not be stored: \(error.localizedDescription, privacy: .public)")
                continue
            }
            attachment.relativePath = "\(relativeDirectory)/\(copy.lastPathComponent)"
            attachment.storageMode = .copied
            attachment.bookmarkData = nil
            relinked += 1
        }
        do {
            try context.save()
        } catch {
            // Keep the copies: the next launch tries again.
            logger.error("Relinking restored files could not be saved: \(error.localizedDescription, privacy: .public)")
            context.rollback()
            return 0
        }
        // Everything left is either moved or backs a link that still works.
        try? fileManager.removeItem(at: restored)
        if relinked > 0 {
            logger.notice("Restored \(relinked) linked file(s) into the attachment library")
        }
        return relinked
    }

    /// Whether a linked attachment's original can still be opened.
    nonisolated static func linkedOriginalIsReachable(bookmarkData: Data) -> Bool {
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return false }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        return FileManager.default.isReadableFile(atPath: url.path)
    }

    nonisolated static func defaultApplicationSupport() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    // MARK: Helpers

    /// The SQLite store and its sidecars, in copy order.
    private nonisolated static func storeFileNames(for storeURL: URL) -> [String] {
        let base = storeURL.lastPathComponent
        return [base, base + "-shm", base + "-wal"]
    }

    /// Backups place attachments at Attachments/Attachments (mirroring a
    /// hand-copied container); accept a bare Attachments/ tree too.
    private nonisolated static func attachmentsPayload(in payloadRoot: URL) -> URL {
        let nested = payloadRoot.appending(path: "Attachments/Attachments", directoryHint: .isDirectory)
        if FileManager.default.fileExists(atPath: nested.path) { return nested }
        return payloadRoot.appending(path: "Attachments", directoryHint: .isDirectory)
    }

    /// The payload is wherever `Database/default.store` lives: at the
    /// extraction root, or one folder down (zips made with --keepParent).
    private nonisolated static func findPayloadRoot(under root: URL) -> URL? {
        let fileManager = FileManager.default
        func isPayload(_ url: URL) -> Bool {
            fileManager.fileExists(atPath: url.appending(path: "Database/default.store").path)
        }
        if isPayload(root) { return root }
        let children = (try? fileManager.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        )) ?? []
        return children.first(where: isPayload)
    }

    /// A restore moves the backup's Database, Attachments and LinkedFiles
    /// into the container. Each must be a real folder, and every database
    /// file a real file: a symbolic link in their place would make the
    /// restored library read, and later remove, whatever the link points
    /// at. Files deeper inside the attachment folders are left alone.
    nonisolated static func hasSafeStructure(payloadRoot: URL) -> Bool {
        let fileManager = FileManager.default
        func kind(_ url: URL) -> FileAttributeType? {
            (try? fileManager.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType
        }
        let folders = ["Database", "Attachments", "Attachments/Attachments", linkedFilesDirectoryName]
        for folder in folders {
            let url = payloadRoot.appending(path: folder)
            if let type = kind(url), type != .typeDirectory { return false }
        }
        let database = payloadRoot.appending(path: "Database", directoryHint: .isDirectory)
        for name in (try? fileManager.contentsOfDirectory(atPath: database.path)) ?? [] {
            if kind(database.appending(path: name)) != .typeRegular { return false }
        }
        return kind(payloadRoot) == .typeDirectory
    }

    private nonisolated static func fileSize(at url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    private nonisolated static func regularFileCount(under url: URL) -> Int {
        guard let enumerator = FileManager.default.enumerator(
            at: url, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        ) else { return 0 }
        var count = 0
        for case let item as URL in enumerator {
            if (try? item.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                count += 1
            }
        }
        return count
    }

    /// Copies a live SQLite database with SQLite's online-backup API: the
    /// copy is a transactionally consistent image of every committed
    /// transaction, whatever is still sitting in the WAL, and the source's
    /// other connections (SwiftData's) can keep reading and writing.
    nonisolated static func snapshotDatabase(at source: URL, to destination: URL) throws {
        func failure(_ db: OpaquePointer?, _ fallback: String) -> BackupError {
            .snapshotFailed(message: db.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? fallback)
        }

        var sourceDB: OpaquePointer?
        defer { sqlite3_close_v2(sourceDB) }
        guard sqlite3_open_v2(source.path, &sourceDB, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            throw failure(sourceDB, "the library database could not be opened")
        }
        sqlite3_busy_timeout(sourceDB, 5_000)

        var destinationDB: OpaquePointer?
        guard sqlite3_open_v2(destination.path, &destinationDB, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK else {
            let error = failure(destinationDB, "the backup copy could not be created")
            sqlite3_close_v2(destinationDB)
            throw error
        }

        guard let backup = sqlite3_backup_init(destinationDB, "main", sourceDB, "main") else {
            let error = failure(destinationDB, "the copy could not start")
            sqlite3_close_v2(destinationDB)
            throw error
        }
        var status: Int32
        repeat {
            status = sqlite3_backup_step(backup, -1)
            if status == SQLITE_BUSY || status == SQLITE_LOCKED {
                sqlite3_sleep(50)
            }
        } while status == SQLITE_OK || status == SQLITE_BUSY || status == SQLITE_LOCKED
        sqlite3_backup_finish(backup)
        var error = status == SQLITE_DONE ? nil : failure(destinationDB, "the copy did not finish")
        // The copy inherits the live store's WAL mode, which needs -shm and
        // -wal beside it to be read. A rollback-journal header makes it a
        // truly standalone file; SwiftData switches it back to WAL when it
        // opens the restored store.
        if error == nil, sqlite3_exec(destinationDB, "PRAGMA journal_mode=DELETE;", nil, nil, nil) != SQLITE_OK {
            error = failure(destinationDB, "the copy could not be finalized")
        }
        sqlite3_close_v2(destinationDB)
        if let error { throw error }
        // Leaving WAL mode can strand an empty shared-memory file; a
        // rollback-journal database never reads it.
        for suffix in ["-shm", "-wal"] {
            try? FileManager.default.removeItem(atPath: destination.path + suffix)
        }
    }

    /// In-process zip via NSFileCoordinator's `.forUploading` — no child
    /// processes, works fully inside the sandbox.
    nonisolated static func zip(directory: URL, to destination: URL) throws {
        var coordinatorError: NSError?
        var copyError: Error?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(
            readingItemAt: directory, options: [.forUploading], error: &coordinatorError
        ) { zippedURL in
            do {
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: zippedURL, to: destination)
            } catch {
                copyError = error
            }
        }
        if let error = coordinatorError ?? (copyError as NSError?) {
            throw BackupError.zipFailed(underlying: error)
        }
    }

    /// Extraction has no in-process Foundation API; `ditto -x -k` inherits
    /// the sandbox and both paths are inside our container.
    private nonisolated static func unzip(archive: URL, to destination: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", archive.path, destination.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            throw BackupError.extractionFailed(status: -1)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw BackupError.extractionFailed(status: process.terminationStatus)
        }
    }
}
