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
    nonisolated func url(forRelativePath relativePath: String) -> URL {
        baseURL.appending(path: relativePath)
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
                bookmarkData: bookmark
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
                bookmarkData: nil
            )
        }
    }

    /// Persists in-memory data (generated letters, dragged emails) into the store.
    func store(data: Data, fileName: String, contentType: UTType?) throws -> StoredFile {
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
            bookmarkData: nil
        )
    }

    // MARK: Removal & bookkeeping

    /// Removes a stored file (and its UUID folder). Missing files are ignored.
    func removeFile(atRelativePath relativePath: String) {
        guard !relativePath.isEmpty else { return }
        let fileURL = baseURL.appending(path: relativePath)
        let directory = fileURL.deletingLastPathComponent()
        do {
            if directory != baseURL {
                try FileManager.default.removeItem(at: directory)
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
