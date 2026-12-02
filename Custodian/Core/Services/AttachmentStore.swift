//
//  AttachmentStore.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Owns the on-disk attachment library inside the app's sandbox container.
//  An actor so large file copies never block the main thread. Metadata
//  flows back to the (MainActor) model layer as Sendable value types.
//

import Foundation
import OSLog
import UniformTypeIdentifiers

/// Result of ingesting a file — everything needed to populate an
/// `Attachment` or `FormTemplate` model.
nonisolated struct StoredFile: Sendable {
    var fileName: String
    /// Path relative to the store root; empty for referenced files.
    var relativePath: String
    var contentTypeIdentifier: String
    var byteCount: Int64
    /// Present only for referenced (non-copied) files.
    var bookmarkData: Data?
    /// SHA-256 of the file's bytes as they arrived, lowercase hex: the
    /// fingerprint later integrity checks compare against. Empty only
    /// when the file couldn't be read to hash it.
    var sha256: String = ""
}

nonisolated enum AttachmentStoreError: Error, LocalizedError {
    case sourceUnreadable(URL)
    case copyFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .sourceUnreadable(let url):
            "The file “\(url.lastPathComponent)” could not be read."
        case .copyFailed(let underlying):
            "The file could not be copied into Custodian: \(underlying.localizedDescription)"
        }
    }
}

actor AttachmentStore {
    nonisolated let baseURL: URL
    /// Open sandbox access to linked files, at most once per file.
    nonisolated let scopedAccess: SecurityScopedAccess
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "AttachmentStore")

    init(baseURL: URL, scopedAccess: SecurityScopedAccess = SecurityScopedAccess()) {
        self.baseURL = baseURL
        self.scopedAccess = scopedAccess
    }

    /// The production store: ~/Library/Containers/…/Application Support/Custodian/Attachments
    static func makeDefault() -> AttachmentStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return AttachmentStore(baseURL: support.appending(path: "Custodian/Attachments", directoryHint: .isDirectory))
    }

    /// Store for previews and tests, isolated under a unique temp directory.
    static func makeEphemeral() -> AttachmentStore {
        AttachmentStore(
            baseURL: FileManager.default.temporaryDirectory
                .appending(path: "CustodianEphemeral-\(UUID().uuidString)", directoryHint: .isDirectory)
        )
    }

    // MARK: Paths

    /// Absolute URL for a stored file. Pure path math — safe from any actor.
    ///
    /// The path comes from the database, and a database can come from a
    /// restored backup someone else made: a path that climbs out of the
    /// store ("../../…") resolves to a file that doesn't exist instead, so
    /// nothing outside the store is ever read, replaced or removed.
    nonisolated func url(forRelativePath relativePath: String) -> URL {
        guard let url = containedURL(forRelativePath: relativePath) else {
            return baseURL.appending(path: Self.rejectedPathName)
        }
        return url
    }

    /// The name every out-of-store path resolves to. Never created.
    nonisolated static let rejectedPathName = ".rejected-path"

    /// The stored file's URL, or nil when the path is empty or doesn't
    /// stay strictly inside the store once "." and ".." are resolved.
    nonisolated func containedURL(forRelativePath relativePath: String) -> URL? {
        guard let components = Self.containedComponents(relativePath) else { return nil }
        return baseURL.appending(path: components.joined(separator: "/"))
    }

    /// The path's components with "." and ".." resolved, by text alone
    /// (nothing is looked up on disk). Nil for an empty or absolute path
    /// and for one that climbs above where it started.
    nonisolated static func containedComponents(_ relativePath: String) -> [String]? {
        guard !relativePath.hasPrefix("/"), !relativePath.contains("\0") else { return nil }
        var components: [String] = []
        for part in relativePath.split(separator: "/", omittingEmptySubsequences: true) {
            switch part {
            case ".":
                continue
            case "..":
                guard !components.isEmpty else { return nil }
                components.removeLast()
            default:
                components.append(String(part))
            }
        }
        return components.isEmpty ? nil : components
    }

    /// Whether the path names a file in a folder of its own inside the
    /// store (the "<uuid>/<name>" layout), so the folder can be moved or
    /// removed with it.
    nonisolated static func hasOwnFolder(_ relativePath: String) -> Bool {
        (containedComponents(relativePath)?.count ?? 0) >= 2
    }

    /// A file name that can't leave the folder it is stored in: the last
    /// path component, never empty, "." or "..".
    nonisolated static func containedFileName(_ name: String) -> String {
        let last = name.replacingOccurrences(of: "\0", with: "").split(separator: "/").last.map(String.init) ?? ""
        return last.isEmpty || last == "." || last == ".." ? "Attachment" : last
    }

    /// Resolves a referenced attachment's bookmark and opens security-scoped
    /// access to it, once per file however often it is resolved, so Quick
    /// Look and OCR can read it. `releaseReferencedFile(bookmarkData:)`
    /// closes it when the attachment is removed. When macOS reports the bookmark
    /// stale (the original moved or was renamed), a fresh bookmark is
    /// returned for the caller to persist — otherwise access would
    /// eventually be lost for good.
    nonisolated func resolveReferencedURL(
        bookmarkData: Data
    ) -> (url: URL, refreshedBookmark: Data?)? {
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return nil }
        scopedAccess.begin(url)

        var refreshed: Data?
        if stale {
            refreshed = try? url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
        return (url, refreshed)
    }

    /// Closes the access `resolveReferencedURL` opened for a linked file.
    /// Resolving a bookmark doesn't itself start access, so this never
    /// leaves anything open.
    nonisolated func releaseReferencedFile(bookmarkData: Data) {
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope, .withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return }
        scopedAccess.end(url)
    }

    // MARK: Ingestion

    /// Copies (or references) a user-provided file and returns its metadata.
    func importFile(at sourceURL: URL, mode: AttachmentStorageMode) throws -> StoredFile {
        let accessing = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessing { sourceURL.stopAccessingSecurityScopedResource() } }

        let values = try? sourceURL.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey])
        let contentType = values?.contentType?.identifier ?? ""
        let byteCount = Int64(values?.fileSize ?? 0)
        let fileName = sourceURL.lastPathComponent
        // Fingerprint the file as it arrived, before anything else can
        // touch it. A folder or unreadable file has none.
        let sha256 = (try? FileHasher.sha256(ofFileAt: sourceURL)) ?? ""

        switch mode {
        case .referenced:
            let bookmark = try? sourceURL.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            guard let bookmark else { throw AttachmentStoreError.sourceUnreadable(sourceURL) }
            return StoredFile(
                fileName: fileName,
                relativePath: "",
                contentTypeIdentifier: contentType,
                byteCount: byteCount,
                bookmarkData: bookmark,
                sha256: sha256
            )

        case .copied:
            let relativeDirectory = UUID().uuidString
            let destinationDirectory = baseURL.appending(path: relativeDirectory, directoryHint: .isDirectory)
            let destination = destinationDirectory.appending(path: fileName)
            do {
                try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: sourceURL, to: destination)
            } catch {
                throw AttachmentStoreError.copyFailed(underlying: error)
            }
            return StoredFile(
                fileName: fileName,
                relativePath: "\(relativeDirectory)/\(fileName)",
                contentTypeIdentifier: contentType,
                byteCount: byteCount,
                bookmarkData: nil,
                sha256: sha256
            )
        }
    }

    /// Persists in-memory data (generated letters, dragged emails) into the store.
    func store(data: Data, fileName: String, contentType: UTType?) throws -> StoredFile {
        let fileName = Self.containedFileName(fileName)
        let relativeDirectory = UUID().uuidString
        let destinationDirectory = baseURL.appending(path: relativeDirectory, directoryHint: .isDirectory)
        let destination = destinationDirectory.appending(path: fileName)
        do {
            try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
            try data.write(to: destination, options: .atomic)
        } catch {
            throw AttachmentStoreError.copyFailed(underlying: error)
        }
        return StoredFile(
            fileName: fileName,
            relativePath: "\(relativeDirectory)/\(fileName)",
            contentTypeIdentifier: contentType?.identifier ?? "",
            byteCount: Int64(data.count),
            bookmarkData: nil,
            sha256: FileHasher.sha256(of: data)
        )
    }

    /// Takes a file Custodian already holds in a scratch folder (an
    /// assistant's upload) into the store by moving it, never copying:
    /// a 200 MB file costs no second 200 MB, and nothing is read into
    /// memory. Falls back to a streamed copy when the move can't happen.
    func adoptFile(at sourceURL: URL, fileName: String, contentType: UTType?) throws -> StoredFile {
        let fileName = Self.containedFileName(fileName)
        let relativeDirectory = UUID().uuidString
        let destinationDirectory = baseURL.appending(path: relativeDirectory, directoryHint: .isDirectory)
        let destination = destinationDirectory.appending(path: fileName)
        do {
            try FileManager.default.createDirectory(at: destinationDirectory, withIntermediateDirectories: true)
            do {
                try FileManager.default.moveItem(at: sourceURL, to: destination)
            } catch {
                try FileManager.default.copyItem(at: sourceURL, to: destination)
                try? FileManager.default.removeItem(at: sourceURL)
            }
        } catch {
            throw AttachmentStoreError.copyFailed(underlying: error)
        }
        let size = (try? destination.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return StoredFile(
            fileName: fileName,
            relativePath: "\(relativeDirectory)/\(fileName)",
            contentTypeIdentifier: contentType?.identifier ?? "",
            byteCount: Int64(size),
            bookmarkData: nil
        )
    }

    // MARK: Set aside (assistants' removals)

    /// Where files removed by an assistant wait, so the removal can be
    /// undone. Hidden, inside the store, so a backup carries them too.
    nonisolated static let setAsideFolder = ".Removed"

    /// How long a removed file waits before the launch-time purge
    /// deletes it; after that the removal can't be undone.
    nonisolated static let setAsideLifetime: TimeInterval = 90 * 24 * 60 * 60

    /// Moves a stored file's folder aside instead of deleting it, and
    /// returns the path it now has (relative to the store). Nil when the
    /// file isn't in the store (a linked file, or one already gone).
    func setAside(relativePath: String) -> String? {
        guard Self.hasOwnFolder(relativePath), let file = containedURL(forRelativePath: relativePath) else { return nil }
        let folder = file.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: folder.path) else { return nil }
        let token = UUID().uuidString
        let heldFolder = baseURL.appending(path: Self.setAsideFolder, directoryHint: .isDirectory)
            .appending(path: token, directoryHint: .isDirectory)
        do {
            try FileManager.default.createDirectory(at: heldFolder, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: folder, to: heldFolder.appending(path: folder.lastPathComponent))
        } catch {
            logger.error("Couldn't set aside \(relativePath, privacy: .public): \(error)")
            return nil
        }
        return "\(Self.setAsideFolder)/\(token)/\(relativePath)"
    }

    /// Puts a set-aside file back where it was. False when it's gone.
    func bringBack(heldPath: String, to relativePath: String) -> Bool {
        guard heldPath.hasPrefix(Self.setAsideFolder + "/"), Self.hasOwnFolder(relativePath),
              let heldFile = containedURL(forRelativePath: heldPath),
              let file = containedURL(forRelativePath: relativePath) else { return false }
        let held = heldFile.deletingLastPathComponent()
        let destination = file.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: held.path) else { return false }
        do {
            if FileManager.default.fileExists(atPath: destination.path) { return true }
            try FileManager.default.moveItem(at: held, to: destination)
            try? FileManager.default.removeItem(at: held.deletingLastPathComponent())
            return true
        } catch {
            logger.error("Couldn't bring back \(relativePath, privacy: .public): \(error)")
            return false
        }
    }

    /// Whether a set-aside file is still waiting.
    nonisolated func isHeld(_ heldPath: String) -> Bool {
        FileManager.default.fileExists(atPath: url(forRelativePath: heldPath).path)
    }

    /// Deletes set-aside files older than `age`: removals that can no
    /// longer be undone. The removal itself was the user's (or their
    /// assistant's) explicit act; this only empties the bin.
    func purgeSetAside(olderThan age: TimeInterval, now: Date = .now) {
        let root = baseURL.appending(path: Self.setAsideFolder, directoryHint: .isDirectory)
        guard let tokens = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.creationDateKey], options: []
        ) else { return }
        for token in tokens {
            let created = (try? token.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? now
            if now.timeIntervalSince(created) > age {
                try? FileManager.default.removeItem(at: token)
            }
        }
    }

    // MARK: PDF portfolios

    /// The folder, beside an unpacked portfolio's readable PDF, that keeps
    /// the portfolio exactly as it arrived.
    nonisolated static let portfolioOriginalFolder = "Original Portfolio"

    /// Where the original of an unpacked portfolio is kept: in the same
    /// folder as the readable PDF, so removing the attachment (its folder)
    /// takes both, and a backup (the whole store) keeps both. Nil for a
    /// file stored without a folder of its own.
    nonisolated func portfolioOriginalURL(forRelativePath relativePath: String) -> URL? {
        guard Self.hasOwnFolder(relativePath), let file = containedURL(forRelativePath: relativePath) else { return nil }
        return file.deletingLastPathComponent()
            .appending(path: Self.portfolioOriginalFolder, directoryHint: .isDirectory)
            .appending(path: file.lastPathComponent)
    }

    /// Swaps a stored portfolio for its readable PDF and returns the new
    /// size. The original is copied aside first and the readable PDF then
    /// replaces the file in one step, so an interruption at any point
    /// leaves the portfolio (or its copy) in place. Nothing is deleted.
    func replacePortfolio(atRelativePath relativePath: String, withReadablePDF data: Data) throws -> Int64 {
        guard let original = portfolioOriginalURL(forRelativePath: relativePath) else {
            throw AttachmentStoreError.sourceUnreadable(url(forRelativePath: relativePath))
        }
        let file = url(forRelativePath: relativePath)
        let fileManager = FileManager.default
        do {
            if !fileManager.fileExists(atPath: original.path) {
                try fileManager.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
                try fileManager.copyItem(at: file, to: original)
            }
            let staged = file.deletingLastPathComponent().appending(path: ".unpacking-\(UUID().uuidString).pdf")
            try data.write(to: staged, options: .atomic)
            _ = try fileManager.replaceItemAt(file, withItemAt: staged)
        } catch {
            throw AttachmentStoreError.copyFailed(underlying: error)
        }
        return Int64(data.count)
    }

    /// Stores the readable PDF of a portfolio that isn't in the store (a
    /// linked file), with a copy of the original kept beside it. The
    /// linked file itself is left exactly as it is.
    func storeUnpackedPortfolio(original source: URL, readablePDF data: Data, fileName: String) throws -> StoredFile {
        let accessing = source.startAccessingSecurityScopedResource()
        defer { if accessing { source.stopAccessingSecurityScopedResource() } }
        let stored = try store(data: data, fileName: fileName, contentType: .pdf)
        guard let original = portfolioOriginalURL(forRelativePath: stored.relativePath) else { return stored }
        do {
            try FileManager.default.createDirectory(at: original.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: source, to: original)
        } catch {
            removeFile(atRelativePath: stored.relativePath)
            throw AttachmentStoreError.copyFailed(underlying: error)
        }
        return stored
    }

    // MARK: Removal & bookkeeping

    /// Removes a stored file (and its UUID folder). Missing files are ignored.
    func removeFile(atRelativePath relativePath: String) {
        guard let fileURL = containedURL(forRelativePath: relativePath) else {
            if !relativePath.isEmpty {
                logger.error("Refused to remove a path outside the attachment store")
            }
            return
        }
        do {
            if Self.hasOwnFolder(relativePath) {
                try FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
            } else {
                try FileManager.default.removeItem(at: fileURL)
            }
        } catch {
            logger.info("Skipped removing \(relativePath, privacy: .public): \(error)")
        }
    }

    func removeFiles(atRelativePaths paths: [String]) {
        for path in paths {
            removeFile(atRelativePath: path)
        }
    }

    /// Total bytes in the managed store — shown in Settings.
    func totalBytesUsed() -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: baseURL,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var total: Int64 = 0
        for case let url as URL in enumerator {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            total += Int64(size)
        }
        return total
    }
}
