//
//  OCRService.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Modular text extraction. `OCRProviding` is the seam: the Vision-based
//  provider ships today; an AI-enhanced provider can replace it later
//  without touching the coordinator or the UI.
//

import Foundation
import OSLog
import PDFKit
import SwiftData
import Vision

nonisolated protocol OCRProviding: Sendable {
    /// Extracts searchable text from the file at `url`. Returns an empty
    /// string when the file type carries no recognizable text.
    func extractText(from url: URL, category: AttachmentCategory) async throws -> String
}

/// Production provider: PDFKit text layers, Vision text recognition for
/// scans and images, and direct reads for plain text and email files.
actor VisionOCRProvider: OCRProviding {
    /// Cap on OCR'd PDF pages so a scanned tome cannot stall the queue.
    private let maxPDFPages = 40
    /// Cap on stored text per attachment.
    private let maxCharacters = 500_000

    func extractText(from url: URL, category: AttachmentCategory) async throws -> String {
        switch category {
        case .text:
            let raw = Self.decodeText(try Data(contentsOf: url))
            return String(raw.prefix(maxCharacters))

        case .email:
            // Decode the message (transfer encoding, multipart, charset) so
            // search indexes readable text, not raw base64 bytes.
            let data = try Data(contentsOf: url)
            return String(EMLParser.searchableText(data: data).prefix(maxCharacters))

        case .image:
            guard let image = NSImage(contentsOf: url),
                  let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                return ""
            }
            return try await recognizeText(in: cgImage)

        case .pdf:
            return try await extractPDFText(from: url)

        case .audio, .video, .archive, .other:
            return ""
        }
    }

    /// Text files arrive from agencies in whatever their systems write:
    /// UTF-8 (with or without a BOM), UTF-16, or a Windows code page.
    /// Latin-1 decodes any byte sequence, so the cascade always ends with
    /// readable, searchable text rather than a failed extraction.
    nonisolated static func decodeText(_ data: Data) -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]),
           let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8.hasPrefix("\u{FEFF}") ? String(utf8.dropFirst()) : utf8
        }
        if let windows = String(data: data, encoding: .windowsCP1252) {
            return windows
        }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    private func extractPDFText(from url: URL) async throws -> String {
        guard let document = PDFDocument(url: url) else { return "" }

        // Prefer the embedded text layer when one exists.
        if let text = document.string, text.count > 20 {
            return String(text.prefix(maxCharacters))
        }

        // Scanned document: rasterize pages and recognize.
        var pages: [String] = []
        let pageCount = min(document.pageCount, maxPDFPages)
        for index in 0..<pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale: CGFloat = 2.0
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let image = page.thumbnail(of: size, for: .mediaBox)
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { continue }
            pages.append(try await recognizeText(in: cgImage))
        }
        return String(pages.joined(separator: "\n\n").prefix(maxCharacters))
    }

    private func recognizeText(in cgImage: CGImage) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: cgImage)
        return observations
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}

/// MainActor coordinator: serializes OCR work, resolves file locations,
/// and writes results back onto attachment models.
@MainActor
@Observable
final class OCRCoordinator {
    private let provider: any OCRProviding
    private let store: AttachmentStore
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "OCR")

    private var queue: [Attachment] = []
    private var isProcessing = false
    /// The library of each attachment waiting or in flight, held open
    /// until its pass has saved. A context doesn't keep its container
    /// alive, and saving into one whose container is gone is a crash.
    private var libraries: [ObjectIdentifier: ModelContainer] = [:]

    /// Number of attachments waiting or in flight — drives progress UI.
    private(set) var pendingCount = 0

    /// Invoked after text extraction succeeds — the seam the
    /// correspondence tripwire hangs off (wired in `AppEnvironment`).
    var onTextExtracted: ((Attachment) -> Void)?

    /// Invoked for every document handed to `enqueue`, readable or not:
    /// the one place every new or replaced file passes through, so other
    /// per-file checks (failed redactions) hang off it too (wired in
    /// `AppEnvironment`).
    var onEnqueued: ((Attachment) -> Void)?

    init(provider: any OCRProviding, store: AttachmentStore) {
        self.provider = provider
        self.store = store
    }

    func enqueue(_ attachment: Attachment) {
        onEnqueued?(attachment)
        guard attachment.category.supportsTextExtraction else {
            setState(of: attachment) { $0.ocrState = .unsupported }
            return
        }
        guard !queue.contains(where: { $0 === attachment }) else { return }
        setState(of: attachment) { $0.ocrState = .pending }
        libraries[ObjectIdentifier(attachment)] = attachment.modelContext?.container
        queue.append(attachment)
        pendingCount = queue.count + (isProcessing ? 1 : 0)
        processNextIfIdle()
    }

    /// Re-run recognition, e.g. after a failed pass or a provider upgrade.
    func retry(_ attachment: Attachment) {
        enqueue(attachment)
    }

    /// Picks up work left over from a previous launch: attachments still
    /// marked pending (never started) or running (interrupted mid-pass).
    func resumePendingWork(context: ModelContext) {
        let attachments = (try? context.fetch(FetchDescriptor<Attachment>())) ?? []
        for attachment in attachments
        where attachment.ocrState == .pending || attachment.ocrState == .running {
            enqueue(attachment)
        }
    }

    /// Recognition progress is the app's own work: it's saved at once and
    /// never lands on the Undo menu.
    private func setState(of attachment: Attachment, _ change: (Attachment) -> Void) {
        if let context = attachment.modelContext {
            context.saveWithoutUndo { change(attachment) }
        } else {
            change(attachment)
        }
    }

    /// A model is safe to touch only while it's alive in a context.
    private func isAlive(_ attachment: Attachment) -> Bool {
        attachment.modelContext != nil && !attachment.isDeleted
    }

    private func processNextIfIdle() {
        guard !isProcessing, !queue.isEmpty else { return }
        isProcessing = true
        let attachment = queue.removeFirst()
        pendingCount = queue.count + 1

        Task {
            await process(attachment)
            libraries[ObjectIdentifier(attachment)] = nil
            isProcessing = false
            pendingCount = queue.count
            processNextIfIdle()
        }
    }

    private func process(_ attachment: Attachment) async {
        // The attachment may have been removed while waiting in the queue.
        guard isAlive(attachment) else { return }
        guard let url = fileURL(for: attachment) else {
            setState(of: attachment) { $0.ocrState = .failed }
            return
        }
        setState(of: attachment) { $0.ocrState = .running }
        let category = attachment.category
        let fileName = attachment.fileName
        do {
            let text = try await provider.extractText(from: url, category: category)
            // …and it may have been removed during a long recognition pass.
            guard isAlive(attachment) else { return }
            setState(of: attachment) {
                $0.ocrText = text
                $0.ocrState = .completed
            }
            onTextExtracted?(attachment)
        } catch {
            logger.error("Text extraction failed for \(fileName, privacy: .public): \(error)")
            guard isAlive(attachment) else { return }
            // Persist the failure so a restart doesn't silently re-queue it
            // as pending via `resumePendingWork`.
            setState(of: attachment) { $0.ocrState = .failed }
        }
    }

    /// Resolves where an attachment's bytes live, for OCR and Quick Look.
    /// Referenced files whose bookmark went stale (the original moved) are
    /// re-bookmarked in place so access keeps working.
    func fileURL(for attachment: Attachment) -> URL? {
        switch attachment.storageMode {
        case .copied:
            return attachment.relativePath.isEmpty ? nil : store.url(forRelativePath: attachment.relativePath)
        case .referenced:
            guard let bookmark = attachment.bookmarkData,
                  let resolved = store.resolveReferencedURL(bookmarkData: bookmark) else {
                return nil
            }
            if let refreshed = resolved.refreshedBookmark {
                setState(of: attachment) { $0.bookmarkData = refreshed }
            }
            return resolved.url
        }
    }
}
