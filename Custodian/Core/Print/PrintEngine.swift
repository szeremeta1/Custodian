//
//  PrintEngine.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The one place a printout becomes a PDF. A `PrintDocument` is paginated
//  and drawn, or an existing PDF (a report, a received record) is copied
//  page by page, and either way the page furniture is stamped on top.
//  Printing, previewing and "Save as PDF" all take these bytes, so what
//  you see is what the printer and the file get.
//

import AppKit
import PDFKit

nonisolated struct PrintOutput {
    var data: Data
    var pageCount: Int
    var pageSize: CGSize
    var batesRange: String?
    /// Where the next Bates-numbered job would start.
    var nextBatesStart: Int?
}

nonisolated enum PrintEngine {
    // MARK: Generated documents

    static func render(
        _ document: PrintDocument,
        profile rawProfile: PrintProfile,
        identity: PrintIdentity,
        now: Date = .now
    ) -> PrintOutput? {
        let profile = rawProfile.clamped
        let layout = PrintPaginator.layout(document, profile: profile, identity: identity)
        let pageCount = layout.pages.count
        let info = PrintJobInfo(title: document.title, reference: document.reference, agency: document.agency, name: identity.name, date: now)
        let bates = BatesNumbering(profile: profile)
        let smallLogo = (profile.logoOnEveryPage || document.kind == .report) ? profile.logoData.flatMap { PrintLogo.cgImage(from: $0) } : nil

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        var box = CGRect(origin: .zero, size: layout.pageSize)
        guard let context = CGContext(consumer: consumer, mediaBox: &box, pdfInfo(title: document.title, author: identity.name)) else { return nil }
        for (index, page) in layout.pages.enumerated() {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(box)
            for op in page.ops { draw(op, in: context, pageHeight: layout.pageSize.height) }
            PrintStamper.draw(in: context, pageRect: box, page: index + 1, pageCount: pageCount, profile: profile, info: info, bates: bates, smallLogo: smallLogo)
            context.endPDFPage()
        }
        context.closePDF()
        return PrintOutput(
            data: data as Data, pageCount: pageCount, pageSize: layout.pageSize,
            batesRange: bates?.rangeText(pageCount: pageCount),
            nextBatesStart: bates?.nextStart(afterPages: pageCount)
        )
    }

    // MARK: Existing PDFs

    /// Copies every page of `source` and stamps the furniture on top. A page keeps its own size, so a
    /// landscape report or an A4 record stays as it is.
    static func stamp(
        _ source: PDFDocument,
        title: String,
        reference: String = "",
        agency: String = "",
        kind: PrintDocumentKind,
        profile rawProfile: PrintProfile,
        identity: PrintIdentity,
        now: Date = .now
    ) -> PrintOutput? {
        let profile = rawProfile.clamped
        let pageCount = source.pageCount
        guard pageCount > 0 else { return nil }
        let info = PrintJobInfo(title: title, reference: reference, agency: agency, name: identity.name, date: now)
        let bates = BatesNumbering(profile: profile)
        let smallLogo = (profile.logoOnEveryPage || kind == .report) ? profile.logoData.flatMap { PrintLogo.cgImage(from: $0) } : nil

        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }
        guard let context = CGContext(consumer: consumer, mediaBox: nil, pdfInfo(title: title, author: identity.name)) else { return nil }
        var firstSize = CGSize.zero
        for index in 0..<pageCount {
            guard let page = source.page(at: index), let reference = page.pageRef else { continue }
            let size = displaySize(of: page)
            if index == 0 { firstSize = size }
            var box = CGRect(origin: .zero, size: size)
            let boxData = Data(bytes: &box, count: MemoryLayout<CGRect>.size)
            context.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(box)
            context.saveGState()
            context.concatenate(reference.getDrawingTransform(.cropBox, rect: box, rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(reference)
            context.restoreGState()
            PrintStamper.draw(in: context, pageRect: box, page: index + 1, pageCount: pageCount, profile: profile, info: info, bates: bates, smallLogo: smallLogo)
            context.endPDFPage()
        }
        context.closePDF()
        return PrintOutput(
            data: data as Data, pageCount: pageCount, pageSize: firstSize,
            batesRange: bates?.rangeText(pageCount: pageCount),
            nextBatesStart: bates?.nextStart(afterPages: pageCount)
        )
    }

    // MARK: Pieces

    private static func displaySize(of page: PDFPage) -> CGSize {
        let bounds = page.bounds(for: .cropBox)
        let turned = page.rotation % 180 != 0
        return turned ? CGSize(width: bounds.height, height: bounds.width) : bounds.size
    }

    private static func pdfInfo(title: String, author: String) -> CFDictionary {
        var info: [CFString: Any] = [kCGPDFContextTitle: title, kCGPDFContextCreator: "Custodian"]
        if !author.isEmpty { info[kCGPDFContextAuthor] = author }
        return info as CFDictionary
    }

    private static func draw(_ op: PrintOp, in context: CGContext, pageHeight: CGFloat) {
        switch op {
        case .text(let string, let rect):
            let height = rect.height + 4
            let path = CGPath(rect: CGRect(x: rect.minX, y: pageHeight - rect.minY - height, width: rect.width, height: height), transform: nil)
            let frame = CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(string), CFRange(location: 0, length: 0), path, nil)
            CTFrameDraw(frame, context)
        case .line(let from, let to, let width, let gray):
            context.saveGState()
            context.setStrokeColor(CGColor(gray: gray, alpha: 1))
            context.setLineWidth(width)
            context.move(to: CGPoint(x: from.x, y: pageHeight - from.y))
            context.addLine(to: CGPoint(x: to.x, y: pageHeight - to.y))
            context.strokePath()
            context.restoreGState()
        case .fill(let rect, let gray):
            context.setFillColor(CGColor(gray: gray, alpha: 1))
            context.fill(CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height))
        case .image(let image, let rect):
            context.draw(image, in: CGRect(x: rect.minX, y: pageHeight - rect.maxY, width: rect.width, height: rect.height))
        }
    }
}
