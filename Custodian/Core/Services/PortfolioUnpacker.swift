//
//  PortfolioUnpacker.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns Adobe PDF portfolios into documents every app can show. An
//  attachment that is a portfolio keeps its place, name and request, but
//  its file becomes one ordinary PDF of the documents inside (see
//  PDFPortfolio). The portfolio itself is kept, untouched, in an
//  "Original Portfolio" folder beside it. Files inside that can't become
//  pages (spreadsheets, Word files, email) are added to the same request
//  as attachments of their own. Nothing is ever deleted.
//
//  Attaching and importing unpack new portfolios as they arrive; the
//  Documents library offers to unpack the ones already in the library.
//

import Foundation
import OSLog
import SwiftData
import UniformTypeIdentifiers

/// What unpacking one attachment did.
enum PortfolioUnpackOutcome: Equatable {
    /// Not a portfolio (or not a PDF): nothing changed.
    case notPortfolio
    /// Unpacked. `documents` were merged into the readable PDF; `otherFiles`
    /// were added as attachments of their own.
    case unpacked(documents: Int, otherFiles: [Attachment])
    /// A portfolio that couldn't be unpacked; nothing changed.
    case failed(String)

    var addedAttachments: [Attachment] {
        if case .unpacked(_, let others) = self { others } else { [] }
    }
}

@MainActor
final class PortfolioUnpacker {
    private let store: AttachmentStore
    private let ocr: OCRCoordinator
    private let logger = Logger(subsystem: "aszeremeta.CustodianApp", category: "Portfolios")

    init(store: AttachmentStore, ocr: OCRCoordinator) {
        self.store = store
        self.ocr = ocr
    }

    // MARK: One attachment

    /// Unpacks `attachment` in place when its file is a PDF portfolio.
    /// Changes the model (and inserts the other files as new attachments)
    /// without saving or queueing text recognition: the caller does both,
    /// as part of whatever added the attachment.
    @discardableResult
    func unpackIfPortfolio(_ attachment: Attachment, context: ModelContext) async -> PortfolioUnpackOutcome {
        guard attachment.category == .pdf, let url = fileURL(for: attachment) else { return .notPortfolio }
        let title = (attachment.fileName as NSString).deletingPathExtension
        guard let work = await Self.read(url, title: title) else { return .notPortfolio }
        let unpacked = work.unpacked

        if let readable = unpacked.readablePDF {
            do {
                if attachment.storageMode == .copied, store.portfolioOriginalURL(forRelativePath: attachment.relativePath) != nil {
                    attachment.byteCount = try await store.replacePortfolio(
                        atRelativePath: attachment.relativePath, withReadablePDF: readable
                    )
                } else {
                    let stored = try await store.storeUnpackedPortfolio(
                        original: url, readablePDF: readable, fileName: MailFile.sanitizedFileName(attachment.fileName)
                    )
                    if let bookmark = attachment.bookmarkData { store.releaseReferencedFile(bookmarkData: bookmark) }
                    attachment.relativePath = stored.relativePath
                    attachment.bookmarkData = nil
                    attachment.storageMode = .copied
                    attachment.byteCount = stored.byteCount
                }
            } catch {
                logger.error("Couldn't unpack \(attachment.fileName, privacy: .public): \(error)")
                return .failed(error.localizedDescription)
            }
            attachment.contentTypeIdentifier = UTType.pdf.identifier
            // The same portfolio, brought in again, is still recognized.
            if attachment.sha256.isEmpty { attachment.sha256 = work.originalHash }
            attachment.ocrText = ""
            attachment.ocrState = .pending
        }

        let others = await addOtherFiles(unpacked.otherFiles, from: attachment, context: context)
        return .unpacked(documents: unpacked.documentNames.count, otherFiles: others)
    }

    /// Files inside that couldn't become pages, as attachments beside the
    /// portfolio. One already in Custodian (same bytes) isn't added again.
    private func addOtherFiles(_ files: [PDFPortfolio.EmbeddedFile], from parent: Attachment, context: ModelContext) async -> [Attachment] {
        var present = Set(((try? context.fetch(FetchDescriptor<Attachment>())) ?? []).map(\.sha256))
        present.formUnion(((try? context.fetch(FetchDescriptor<EmailMessage>())) ?? []).map(\.sha256))
        present.remove("")
        var added: [Attachment] = []
        for file in files {
            let hash = FileHasher.sha256(of: file.data)
            guard !present.contains(hash) else { continue }
            let name = MailFile.sanitizedFileName(file.name)
            do {
                let stored = try await store.store(
                    data: file.data, fileName: name,
                    contentType: UTType(filenameExtension: (name as NSString).pathExtension)
                )
                let attachment = Attachment(fileName: stored.fileName)
                attachment.relativePath = stored.relativePath
                attachment.storageMode = .copied
                attachment.contentTypeIdentifier = stored.contentTypeIdentifier
                attachment.byteCount = stored.byteCount
                attachment.sha256 = hash
                attachment.originalModifiedAt = file.modifiedAt
                attachment.importBatchID = parent.importBatchID
                attachment.needsReview = parent.needsReview
                attachment.matchNote = "From the PDF portfolio “\(parent.fileName)”."
                attachment.request = parent.request
                context.insert(attachment)
                present.insert(hash)
                added.append(attachment)
            } catch {
                logger.error("Couldn't keep \(name, privacy: .public) from a portfolio: \(error)")
            }
        }
        return added
    }

    // MARK: The library

    /// Attachments whose file is still a portfolio. Reads only each PDF's
    /// catalog, off the main actor.
    func portfolios(context: ModelContext) async -> [Attachment] {
        let pdfs = ((try? context.fetch(FetchDescriptor<Attachment>())) ?? []).filter { $0.category == .pdf }
        let located = pdfs.compactMap { attachment in fileURL(for: attachment).map { (attachment, $0) } }
        let flags = await Self.detect(located.map(\.1))
        return zip(located, flags).compactMap { $1 ? $0.0 : nil }
    }

    /// Unpacks every portfolio in `attachments`, saving after each and
    /// queueing text recognition for what changed. Files were rewritten,
    /// so like any file step this ends the undo history. Returns how many
    /// were unpacked.
    @discardableResult
    func unpack(_ attachments: [Attachment], context: ModelContext) async -> Int {
        let undoManager = context.undoManager
        context.undoManager = nil
        defer {
            context.undoManager = undoManager
            undoManager?.removeAllActions()
        }
        var count = 0
        for attachment in attachments where attachment.modelContext != nil && !attachment.isDeleted {
            let outcome = await unpackIfPortfolio(attachment, context: context)
            guard case .unpacked(_, let others) = outcome else { continue }
            try? context.save()
            count += 1
            ocr.enqueue(attachment)
            for other in others { ocr.enqueue(other) }
        }
        return count
    }

    // MARK: Files

    /// The original of an unpacked portfolio, when this attachment is one.
    func originalURL(for attachment: Attachment) -> URL? {
        guard attachment.storageMode == .copied,
              let url = store.portfolioOriginalURL(forRelativePath: attachment.relativePath),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private func fileURL(for attachment: Attachment) -> URL? {
        switch attachment.storageMode {
        case .copied:
            attachment.relativePath.isEmpty ? nil : store.url(forRelativePath: attachment.relativePath)
        case .referenced:
            attachment.bookmarkData.flatMap { store.resolveReferencedURL(bookmarkData: $0)?.url }
        }
    }

    private struct Work: Sendable {
        var unpacked: PDFPortfolio.Unpacked
        var originalHash: String
    }

    @concurrent
    private static func read(_ url: URL, title: String) async -> Work? {
        guard PDFPortfolio.isPortfolio(at: url),
              let data = try? Data(contentsOf: url, options: .mappedIfSafe),
              let unpacked = PDFPortfolio.unpack(data: data, title: title) else { return nil }
        return Work(unpacked: unpacked, originalHash: FileHasher.sha256(of: data))
    }

    @concurrent
    private static func detect(_ urls: [URL]) async -> [Bool] {
        urls.map(PDFPortfolio.isPortfolio(at:))
    }
}
