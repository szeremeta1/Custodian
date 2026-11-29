//
//  PDFRenderer.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Renders generated letters and reports to PDF — no third-party PDF
//  dependencies. Letters are typeset with CoreText and paginate across
//  US Letter pages; reports render one SwiftUI view per Letter page.
//

import AppKit
import CoreText
import SwiftUI

@MainActor
enum PDFRenderer {
    /// US Letter width in points.
    static let letterWidth: CGFloat = 612
    /// US Letter page size in points.
    static let letterSize = CGSize(width: 612, height: 792)
    /// One-inch margins, in the spirit of a well-set legal document.
    static let letterMargin: CGFloat = 72

    /// Renders a plain-text document as a typeset letter PDF, paginated
    /// onto as many US Letter pages as the text needs.
    static func renderLetter(title: String, body: String) -> Data? {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3

        let serifDescriptor = NSFont.systemFont(ofSize: 12).fontDescriptor.withDesign(.serif)
        let font = serifDescriptor.flatMap { NSFont(descriptor: $0, size: 12) }
            ?? NSFont.systemFont(ofSize: 12)

        let attributed = NSAttributedString(
            string: body.isEmpty ? " " : body,
            attributes: [
                .font: font,
                .foregroundColor: NSColor.black,
                .paragraphStyle: style,
            ]
        )

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        var mediaBox = CGRect(origin: .zero, size: letterSize)
        let pdfInfo = [kCGPDFContextTitle: title] as CFDictionary
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, pdfInfo) else { return nil }

        let textRect = mediaBox.insetBy(dx: letterMargin, dy: letterMargin)
        let path = CGPath(rect: textRect, transform: nil)
        let framesetter = CTFramesetterCreateWithAttributedString(attributed)

        var location = 0
        let length = attributed.length
        while location < length {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor.white)
            context.fill(mediaBox)
            let frame = CTFramesetterCreateFrame(
                framesetter, CFRange(location: location, length: 0), path, nil
            )
            CTFrameDraw(frame, context)
            context.endPDFPage()

            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { break }
            location += visible.length
        }
        context.closePDF()
        return data as Data
    }

    /// Renders SwiftUI views as consecutive US Letter pages, one view per
    /// page, top-aligned. Reports paginate their own rows so the result
    /// prints and opens everywhere (one tall sheet exceeds PDF's
    /// 200-inch page limit after a few hundred rows).
    static func renderPages(_ pages: [AnyView], pageSize: CGSize = letterSize) -> Data? {
        guard !pages.isEmpty else { return nil }
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        var mediaBox = CGRect(origin: .zero, size: pageSize)
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
        for page in pages {
            let renderer = ImageRenderer(
                content: page.frame(width: pageSize.width, height: pageSize.height, alignment: .top)
            )
            renderer.proposedSize = ProposedViewSize(pageSize)
            context.beginPDFPage(nil)
            renderer.render { _, draw in draw(context) }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }
}
