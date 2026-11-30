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

    // MARK: Import (V6)
    /// SHA-256 of the file's bytes, lowercase hex; the same file is never
    /// filed twice. Empty for files added before V6 until they are hashed.
    var sha256: String = ""
    /// The file's name as it was on disk; `fileName` is the cleaned-up
    /// display name. Empty when the two never differed.
    var originalFileName: String = ""
    /// What the document is (response letter, invoice, …); see
    /// `DocumentKind`. Empty until classified.
    var documentKindRaw: String = ""
    /// The import that filed this document; nil for files added by hand.
    var importBatchID: UUID?
    /// The original file's modification date, kept through the copy.
    var originalModifiedAt: Date?
    /// True while the document waits for a person to confirm where it
    /// belongs: unmatched (no request) or matched with low confidence.
    var needsReview: Bool = false
    /// Why the import filed it where it did ("Confirmation number W1234
    /// in the file name"), shown in the review tray.
    var matchNote: String = ""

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

/// What an imported document is, for filtering and for suggesting updates
/// to its request (an acknowledgement sets the acknowledged date, an
/// invoice adds a fee). Raw values are stored: append only.
nonisolated enum DocumentKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case responseLetter = "response-letter"
    case recordsReleased = "records-released"
    case invoice
    case acknowledgement
    case extensionLetter = "extension-letter"
    case denial
    case correspondence
    case other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .responseLetter: "Response Letter"
        case .recordsReleased: "Records Released"
        case .invoice: "Invoice or Fee Notice"
        case .acknowledgement: "Acknowledgement"
        case .extensionLetter: "Extension Letter"
        case .denial: "Denial"
        case .correspondence: "Correspondence"
        case .other: "Other"
        }
    }

    var systemImage: String {
        switch self {
        case .responseLetter: "envelope.open"
        case .recordsReleased: "doc.on.doc"
        case .invoice: "dollarsign.circle"
        case .acknowledgement: "checkmark.seal"
        case .extensionLetter: "calendar.badge.clock"
        case .denial: "xmark.octagon"
        case .correspondence: "bubble.left.and.bubble.right"
        case .other: "doc"
        }
    }
}

extension Attachment {
    var documentKind: DocumentKind? {
        get { DocumentKind(rawValue: documentKindRaw) }
        set { documentKindRaw = newValue?.rawValue ?? "" }
    }
}
