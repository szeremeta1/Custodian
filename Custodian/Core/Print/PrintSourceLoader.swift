//
//  PrintSourceLoader.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Turns a file on disk into PDF pages the stamper can number: a PDF
//  as it is, an image placed on a page, a text or saved-email file set
//  in type. Anything else (a spreadsheet, a recording) has no pages to
//  stamp, and the loader says so instead of returning something empty.
//

import AppKit
import PDFKit
import UniformTypeIdentifiers

nonisolated enum PrintSourceError: Error, Equatable {
    case unreadable
    case notPageBased(String)

    /// The error as the alert shows it.
    var alertError: NSError {
        NSError(domain: "Custodian.Print", code: 1, userInfo: [
            NSLocalizedDescriptionKey: "Couldn't Print “with Page Stamps”",
            NSLocalizedRecoverySuggestionErrorKey: message,
        ])
    }

    var message: String {
        switch self {
        case .unreadable: "The file couldn't be read."
        case .notPageBased(let kind): "A \(kind) file has no pages to stamp. Open it in its own app to print it."
        }
    }
}

nonisolated enum PrintSourceLoader {
    static func pages(from url: URL, profile: PrintProfile) -> Result<PDFDocument, PrintSourceError> {
        let type = UTType(filenameExtension: url.pathExtension.lowercased())
        if type?.conforms(to: .pdf) == true {
            return PDFDocument(url: url).map { $0.pageCount > 0 ? .success($0) : .failure(.unreadable) } ?? .failure(.unreadable)
        }
        if type?.conforms(to: .image) == true {
            guard let image = NSImage(contentsOf: url), let doc = imagePage(image, profile: profile) else { return .failure(.unreadable) }
            return .success(doc)
        }
        if type?.conforms(to: .text) == true || url.pathExtension.lowercased() == "eml" {
            guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else { return .failure(.unreadable) }
            return textPages(text, title: url.deletingPathExtension().lastPathComponent, profile: profile).map { .success($0) } ?? .failure(.unreadable)
        }
        return .failure(.notPageBased(type?.localizedDescription ?? (url.pathExtension.isEmpty ? "this kind of" : url.pathExtension.uppercased())))
    }

    /// An image on one page of the profile's paper, as large as the margins allow.
    static func imagePage(_ image: NSImage, profile rawProfile: PrintProfile) -> PDFDocument? {
        let profile = rawProfile.clamped
        var size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let landscape = size.width > size.height * 1.15
        let page = profile.pageSize(landscape: landscape)
        let room = CGSize(width: page.width - 2 * profile.margin, height: page.height - 2 * profile.margin)
        let scale = min(room.width / size.width, room.height / size.height)
        size = CGSize(width: size.width * scale, height: size.height * scale)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        var box = CGRect(origin: .zero, size: page)
        guard let context = CGContext(consumer: consumer, mediaBox: &box, nil),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(box)
        context.draw(cg, in: CGRect(x: (page.width - size.width) / 2, y: (page.height - size.height) / 2, width: size.width, height: size.height))
        context.endPDFPage()
        context.closePDF()
        return PDFDocument(data: data as Data)
    }

    /// Plain text typeset on the profile's paper, with no letterhead.
    static func textPages(_ text: String, title: String, profile: PrintProfile) -> PDFDocument? {
        var plain = profile
        plain.showLetterhead = false
        plain.batesEnabled = false
        plain.watermarkEnabled = false
        plain.confidentiality = .none
        plain.pageNumbers = .none
        plain.headerText = ""
        plain.footerText = ""
        plain.dateStamp = .none
        plain.logoOnEveryPage = false
        let document = PrintDocument(kind: .stampedDocument, title: title, blocks: [.letterBody(text)], usesLetterhead: false)
        return PrintEngine.render(document, profile: plain, identity: PrintIdentity()).flatMap { PDFDocument(data: $0.data) }
    }
}
