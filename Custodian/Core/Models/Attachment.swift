//
//  Attachment.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  A document associated with a request. Bytes either live in Custodian's
//  managed store (`relativePath`) or at the original location, tracked via
//  a security-scoped bookmark (`bookmarkData`).
//

import Foundation
import SwiftData

@Model
final class Attachment {
    var fileName: String = ""
    /// Path inside `AttachmentStore.baseURL`; empty for referenced files.
    var relativePath: String = ""
    /// Security-scoped bookmark for referenced files; nil for copied files.
    var bookmarkData: Data?
    var storageModeRaw: String = AttachmentStorageMode.copied.rawValue
    var contentTypeIdentifier: String = ""
    var byteCount: Int64 = 0
    var addedAt: Date = Date.now

    /// Text recognized by the OCR pipeline (or extracted from a text layer).
    var ocrText: String = ""
    var ocrStateRaw: String = OCRState.pending.rawValue

    var request: RecordsRequest?

    init(fileName: String = "") {
        self.fileName = fileName
    }
}

extension Attachment {
    var storageMode: AttachmentStorageMode {
        get { AttachmentStorageMode(rawValue: storageModeRaw) ?? .copied }
        set { storageModeRaw = newValue.rawValue }
    }

    var ocrState: OCRState {
        get { OCRState(rawValue: ocrStateRaw) ?? .pending }
        set { ocrStateRaw = newValue.rawValue }
    }

    var category: AttachmentCategory {
        AttachmentCategory(contentTypeIdentifier: contentTypeIdentifier, fileName: fileName)
    }

    var byteCountText: String {
        ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }

    /// File name plus recognized text — the unit of full-text search.
    var searchableText: String {
        "\(fileName) \(ocrText)"
    }
}
