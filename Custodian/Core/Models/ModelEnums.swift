//
//  ModelEnums.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Shared, storage-stable enumerations. Raw values are persisted by SwiftData:
//  never change an existing raw value — add new cases instead.
//

import Foundation
import UniformTypeIdentifiers

/// How a request was (or will be) delivered to the agency.
nonisolated enum SubmissionMethod: String, CaseIterable, Codable, Sendable, Identifiable {
    case email
    case portal
    case mail
    case inPerson = "in-person"
    case fax

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .email: "Email"
        case .portal: "Online Portal"
        case .mail: "Mail"
        case .inPerson: "In Person"
        case .fax: "Fax"
        }
    }

    var systemImage: String {
        switch self {
        case .email: "envelope"
        case .portal: "globe"
        case .mail: "paperplane"
        case .inPerson: "person.crop.circle"
        case .fax: "printer"
        }
    }
}

/// Whether an attachment's bytes live inside Custodian's managed store
/// or remain at their original location (tracked via security-scoped bookmark).
nonisolated enum AttachmentStorageMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case copied
    case referenced

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .copied: "Copy into Custodian"
        case .referenced: "Reference Original File"
        }
    }
}

/// Lifecycle of text recognition for an attachment.
nonisolated enum OCRState: String, Codable, Sendable {
    case pending
    case running
    case completed
    case failed
    case unsupported

    var displayName: String {
        switch self {
        case .pending: "Waiting"
        case .running: "Recognizing…"
        case .completed: "Indexed"
        case .failed: "Failed"
        case .unsupported: "Not Applicable"
        }
    }
}

/// Direction of a piece of correspondence relative to the user.
nonisolated enum EmailDirection: String, CaseIterable, Codable, Sendable, Identifiable {
    case incoming
    case outgoing

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .incoming: "Received"
        case .outgoing: "Sent"
        }
    }

    var systemImage: String {
        switch self {
        case .incoming: "arrow.down.left"
        case .outgoing: "arrow.up.right"
        }
    }
}

/// Classification of a fee entry on a request.
nonisolated enum FeeKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case estimated
    case charged
    case paid
    case refunded
    case waived

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .estimated: "Estimated"
        case .charged: "Charged"
        case .paid: "Paid"
        case .refunded: "Refunded"
        case .waived: "Waived"
        }
    }
}

/// Coarse media classification used for icons, filtering, and OCR eligibility.
nonisolated enum AttachmentCategory: String, CaseIterable, Codable, Sendable, Identifiable {
    case pdf
    case image
    case email
    case audio
    case video
    case archive
    case text
    case other

    var id: String { rawValue }

    /// Derives a category from a Uniform Type Identifier string.
    init(contentTypeIdentifier: String, fileName: String = "") {
        let type = UTType(contentTypeIdentifier)
        if let type {
            if type.conforms(to: .pdf) { self = .pdf; return }
            if type.conforms(to: .image) { self = .image; return }
            if type.conforms(to: .emailMessage) { self = .email; return }
            if type.conforms(to: .audio) { self = .audio; return }
            if type.conforms(to: .movie) || type.conforms(to: .video) { self = .video; return }
            if type.conforms(to: .archive) { self = .archive; return }
            if type.conforms(to: .text) { self = .text; return }
        }
        if fileName.lowercased().hasSuffix(".eml") { self = .email; return }
        self = .other
    }

    var displayName: String {
        switch self {
        case .pdf: "PDF"
        case .image: "Image"
        case .email: "Email"
        case .audio: "Audio"
        case .video: "Video"
        case .archive: "Archive"
        case .text: "Text"
        case .other: "Document"
        }
    }

    var systemImage: String {
        switch self {
        case .pdf: "doc.richtext"
        case .image: "photo"
        case .email: "envelope"
        case .audio: "waveform"
        case .video: "film"
        case .archive: "doc.zipper"
        case .text: "doc.text"
        case .other: "doc"
        }
    }

    /// Whether Custodian attempts text recognition for this category.
    var supportsTextExtraction: Bool {
        switch self {
        case .pdf, .image, .text, .email: true
        case .audio, .video, .archive, .other: false
        }
    }
}
