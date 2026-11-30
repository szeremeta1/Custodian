//
//  AssistantUploadStore.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Files assistants hand over in pieces. A file up to 200 MB is too big
//  to send in one message, so an assistant (or the custodian-mcp helper,
//  for a path on this Mac) starts an upload, sends it in chunks of a few
//  megabytes, in order, and finishes it with the SHA-256 it expects.
//  Each chunk goes straight to a scratch file and into a running hash, so
//  memory stays flat however large the file. A finished upload is then
//  named by its `upload_id` in attach_file, file_correspondence,
//  bulk_attach, plan_import or import_requests, which take the file from
//  here without reading it whole.
//
//  Uploads live in the app's temporary folder, never in the library, and
//  one not finished and used within a day is thrown away.
//

import CryptoKit
import Foundation

@MainActor
final class AssistantUploadStore {
    /// The largest file an assistant can hand over: 200 MB.
    static let maximumFileBytes: Int64 = 200_000_000
    /// The largest piece accepted in one upload_chunk, before base64.
    static let maximumChunkBytes = 8 * 1024 * 1024
    /// The chunk size the helper uses, and the size assistants are told to.
    static let suggestedChunkBytes = 4 * 1024 * 1024
    /// Unfinished or unused uploads older than this are thrown away.
    static let lifetime: TimeInterval = 24 * 60 * 60
    /// Uploads that may be open at once.
    static let maximumOpenUploads = 32

    struct Upload {
        var id: String
        var fileName: String
        var expectedBytes: Int64
        var expectedSHA256: String?
        var receivedBytes: Int64 = 0
        var hasher = SHA256()
        var sha256: String?
        var url: URL
        var startedAt: Date

        var isFinished: Bool { sha256 != nil }
    }

    /// A finished upload, ready to be filed.
    struct Finished {
        var id: String
        var url: URL
        var fileName: String
        var bytes: Int64
        var sha256: String
    }

    let folder: URL
    private var uploads: [String: Upload] = [:]
    private let now: () -> Date

    init(folder: URL? = nil, now: @escaping () -> Date = { .now }) {
        self.folder = folder ?? FileManager.default.temporaryDirectory
            .appending(path: "AssistantUploads", directoryHint: .isDirectory)
        self.now = now
        // Whatever an earlier run left is never coming back.
        try? FileManager.default.removeItem(at: self.folder)
    }

    // MARK: Uploading

    /// Starts an upload of `size` bytes. `sha256`, if given, is checked
    /// when it finishes.
    func begin(fileName: String, size: Int64, sha256: String?) throws -> Upload {
        expire()
        let name = (fileName as NSString).lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != ".", name != ".." else {
            throw AssistantToolError.invalid("file_name is required, with its extension (\"letter.pdf\").")
        }
        guard size > 0 else { throw AssistantToolError.invalid("size must be the file's size in bytes, more than 0.") }
        guard size <= Self.maximumFileBytes else {
            throw AssistantToolError.invalid("The file is \(Self.text(size)); assistants can hand over files up to \(Self.text(Self.maximumFileBytes)). Ask the user to add it in Custodian instead (drag it onto the request).")
        }
        let digest = try sha256.map(Self.normalizedDigest)
        guard uploads.count < Self.maximumOpenUploads else {
            throw AssistantToolError(code: "too_many_uploads", message: "\(Self.maximumOpenUploads) uploads are already open. Finish or cancel some first (cancel_upload).")
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = "upload-" + UUID().uuidString.lowercased()
        let url = folder.appending(path: id)
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw AssistantToolError(code: "failed", message: "Custodian couldn't make room for the upload.")
        }
        let upload = Upload(id: id, fileName: name, expectedBytes: size, expectedSHA256: digest, url: url, startedAt: now())
        uploads[id] = upload
        return upload
    }

    /// Adds the next piece. `offset` must be where the last piece ended,
    /// so a resent or out-of-order chunk is refused, never written twice.
    func append(_ data: Data, at offset: Int64, to id: String) throws -> Upload {
        guard var upload = uploads[id] else { throw Self.unknown(id) }
        guard !upload.isFinished else { throw AssistantToolError.invalid("Upload \(id) is already finished.") }
        guard !data.isEmpty else { throw AssistantToolError.invalid("content_base64 is empty or isn't valid base64.") }
        guard data.count <= Self.maximumChunkBytes else {
            throw AssistantToolError.invalid("A chunk can be at most \(Self.text(Int64(Self.maximumChunkBytes))) (before base64); send \(Self.text(Int64(Self.suggestedChunkBytes))) at a time.")
        }
        guard offset == upload.receivedBytes else {
            throw AssistantToolError(
                code: "wrong_offset",
                message: "Upload \(id) has \(upload.receivedBytes) bytes; send the chunk that starts there.",
                details: ["received_bytes": .number(Double(upload.receivedBytes))]
            )
        }
        guard upload.receivedBytes + Int64(data.count) <= upload.expectedBytes else {
            throw AssistantToolError.invalid("That chunk goes past the \(upload.expectedBytes) bytes the upload was started with.")
        }
        do {
            let handle = try FileHandle(forWritingTo: upload.url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            throw AssistantToolError(code: "failed", message: "Custodian couldn't save the chunk: \(error.localizedDescription)")
        }
        upload.hasher.update(data: data)
        upload.receivedBytes += Int64(data.count)
        uploads[id] = upload
        return upload
    }

    /// Ends an upload once every byte is in, checking its SHA-256. A
    /// mismatch throws the upload away.
    func finish(_ id: String, sha256: String?) throws -> Finished {
        guard var upload = uploads[id] else { throw Self.unknown(id) }
        if let done = upload.sha256 {
            return Finished(id: id, url: upload.url, fileName: upload.fileName, bytes: upload.receivedBytes, sha256: done)
        }
        guard upload.receivedBytes == upload.expectedBytes else {
            throw AssistantToolError(
                code: "incomplete_upload",
                message: "Upload \(id) has \(upload.receivedBytes) of \(upload.expectedBytes) bytes; send the rest first.",
                details: ["received_bytes": .number(Double(upload.receivedBytes))]
            )
        }
        let given = try sha256.map(Self.normalizedDigest)
        guard let expected = given ?? upload.expectedSHA256 else {
            throw AssistantToolError.invalid("sha256 is required: the file's SHA-256 in hex, so Custodian can check nothing was lost on the way.")
        }
        let actual = upload.hasher.finalize().map { String(format: "%02x", $0) }.joined()
        guard actual == expected, upload.expectedSHA256.map({ $0 == actual }) ?? true else {
            cancel(id)
            throw AssistantToolError(
                code: "checksum_mismatch",
                message: "The file that arrived doesn't match its SHA-256 (got \(actual)); it was thrown away. Upload it again.",
                details: ["received_sha256": .string(actual)]
            )
        }
        upload.sha256 = actual
        uploads[id] = upload
        return Finished(id: id, url: upload.url, fileName: upload.fileName, bytes: upload.receivedBytes, sha256: actual)
    }

    /// A finished upload, without taking it.
    func finished(_ id: String) throws -> Finished {
        expire()
        guard let upload = uploads[id] else { throw Self.unknown(id) }
        guard let sha256 = upload.sha256 else {
            throw AssistantToolError(code: "incomplete_upload", message: "Upload \(id) isn't finished; call finish_upload first.")
        }
        return Finished(id: id, url: upload.url, fileName: upload.fileName, bytes: upload.receivedBytes, sha256: sha256)
    }

    /// Hands a finished upload's file over: the caller now owns it (moves
    /// it into the library, or deletes it).
    func take(_ id: String) throws -> Finished {
        let finished = try finished(id)
        uploads[id] = nil
        return finished
    }

    /// Throws an upload away.
    func cancel(_ id: String) {
        guard let upload = uploads.removeValue(forKey: id) else { return }
        try? FileManager.default.removeItem(at: upload.url)
    }

    var openCount: Int { uploads.count }

    // MARK: Housekeeping

    private func expire() {
        let cutoff = now().addingTimeInterval(-Self.lifetime)
        for upload in uploads.values where upload.startedAt < cutoff {
            cancel(upload.id)
        }
    }

    private static func unknown(_ id: String) -> AssistantToolError {
        AssistantToolError.notFound("No upload \(id): it was never started, was already used, or expired after a day. Start again with begin_upload.")
    }

    static func normalizedDigest(_ text: String) throws -> String {
        let hex = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard hex.count == 64, hex.allSatisfy(\.isHexDigit) else {
            throw AssistantToolError.invalid("sha256 must be 64 hex digits.")
        }
        return hex
    }

    static func text(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
