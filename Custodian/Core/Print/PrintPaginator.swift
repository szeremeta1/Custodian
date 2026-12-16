//
//  PrintPaginator.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Sets a `PrintDocument` on pages with CoreText. The result is a list of
//  pages of drawing operations in top-down coordinates (y from the top
//  edge), so the layout can be checked without drawing: how many pages,
//  that nothing runs past the bottom margin, that a table's header repeats.
//  Long paragraphs break across pages at a line; table rows and key/value
//  rows never split.
//

import AppKit
import CoreText
import ImageIO

nonisolated enum PrintOp {
    case text(NSAttributedString, CGRect)
    case line(from: CGPoint, to: CGPoint, width: CGFloat, gray: CGFloat)
    case fill(CGRect, gray: CGFloat)
    case image(CGImage, CGRect)

    var bottom: CGFloat {
        switch self {
        case .text(_, let rect), .fill(let rect, _), .image(_, let rect): rect.maxY
        case .line(let from, let to, _, _): max(from.y, to.y)
        }
    }
}

nonisolated struct PrintPage {
    var ops: [PrintOp] = []
    var contentBottom: CGFloat { ops.map(\.bottom).max() ?? 0 }
}

nonisolated struct PrintLayout {
    var pageSize: CGSize
    var margin: CGFloat
    var pages: [PrintPage]
    var contentRect: CGRect { CGRect(x: margin, y: margin, width: pageSize.width - 2 * margin, height: pageSize.height - 2 * margin) }
}

nonisolated struct PrintFonts {
    let profile: PrintProfile

    func regular(_ size: CGFloat) -> NSFont {
        NSFont(name: profile.fontFamily.regularName, size: size) ?? NSFont.systemFont(ofSize: size)
    }
    func bold(_ size: CGFloat) -> NSFont {
        NSFont(name: profile.fontFamily.boldName, size: size) ?? NSFont.boldSystemFont(ofSize: size)
    }
    var bodySize: CGFloat { CGFloat(profile.fontSize) }
}

nonisolated enum PrintPaginator {
    static func layout(_ document: PrintDocument, profile rawProfile: PrintProfile, identity: PrintIdentity) -> PrintLayout {
        let profile = rawProfile.clamped
        var engine = Engine(document: document, profile: profile, identity: identity)
        engine.run()
        return PrintLayout(pageSize: engine.pageSize, margin: engine.margin, pages: engine.pages)
    }

    // MARK: Engine

    private struct Engine {
        let document: PrintDocument
        let profile: PrintProfile
        let identity: PrintIdentity
        let fonts: PrintFonts
        let pageSize: CGSize
        let margin: CGFloat
        let width: CGFloat
        let bottomLimit: CGFloat
        var pages: [PrintPage] = [PrintPage()]
        var y: CGFloat

        init(document: PrintDocument, profile: PrintProfile, identity: PrintIdentity) {
            self.document = document
            self.profile = profile
            self.identity = identity
            self.fonts = PrintFonts(profile: profile)
            self.pageSize = profile.pageSize(landscape: document.landscape)
            self.margin = profile.margin
            self.width = pageSize.width - 2 * profile.margin
            self.bottomLimit = pageSize.height - profile.margin
            self.y = profile.margin
        }

        var remaining: CGFloat { bottomLimit - y }

        mutating func newPage() {
            pages.append(PrintPage())
            y = margin
        }

        mutating func add(_ op: PrintOp) { pages[pages.count - 1].ops.append(op) }

        mutating func run() {
            if document.usesLetterhead, profile.showLetterhead { letterhead() }
            for block in document.blocks { place(block) }
            // A trailing empty page (a closing page break) isn't a page.
            if pages.count > 1, pages[pages.count - 1].ops.isEmpty { pages.removeLast() }
        }

        // MARK: Blocks

        mutating func place(_ block: PrintBlock) {
            switch block {
            case .heading(let title, let level):
                let size = level == 1 ? fonts.bodySize + 7 : (level == 2 ? fonts.bodySize + 2 : fonts.bodySize)
                let before: CGFloat = level == 1 ? 0 : (level == 2 ? 14 : 8)
                if y > margin { y += before }
                // A heading never sits alone at the bottom of a page.
                if remaining < size * 3.2 { newPage() }
                text(title, font: fonts.bold(size), color: 0, spacingAfter: level == 1 ? 6 : 3)
                if level == 2 {
                    add(.line(from: CGPoint(x: margin, y: y), to: CGPoint(x: margin + width, y: y), width: 0.5, gray: 0.6))
                    y += 5
                }
            case .paragraph(let string):
                text(string, font: fonts.regular(fonts.bodySize), color: 0.1, spacingAfter: 6)
            case .letterBody(let string):
                text(string.isEmpty ? " " : string, font: fonts.regular(fonts.bodySize), color: 0, spacingAfter: 0, lineSpacing: 3)
            case .note(let string):
                text(string, font: fonts.regular(max(fonts.bodySize - 2.5, 7)), color: 0.4, spacingAfter: 4)
            case .bullets(let items):
                for item in items { bullet(item) }
                y += 4
            case .keyValues(let pairs):
                keyValues(pairs)
            case .table(let table):
                self.table(table)
            case .rule:
                if remaining < 12 { newPage() }
                y += 4
                add(.line(from: CGPoint(x: margin, y: y), to: CGPoint(x: margin + width, y: y), width: 0.5, gray: 0.7))
                y += 6
            case .space(let amount):
                y += CGFloat(amount)
                if y >= bottomLimit { newPage() }
            case .pageBreak:
                if !(pages[pages.count - 1].ops.isEmpty) { newPage() }
            }
        }

        func attributed(_ string: String, font: NSFont, gray: CGFloat, lineSpacing: CGFloat = 1.5, alignment: NSTextAlignment = .left) -> NSAttributedString {
            let style = NSMutableParagraphStyle()
            style.lineSpacing = lineSpacing
            style.alignment = alignment
            style.lineBreakMode = .byWordWrapping
            return NSAttributedString(string: string, attributes: [
                .font: font,
                .foregroundColor: NSColor(white: gray, alpha: 1),
                .paragraphStyle: style,
            ])
        }

        /// Height `string` needs in `width` points.
        func height(of string: NSAttributedString, width: CGFloat) -> CGFloat {
            guard string.length > 0 else { return 0 }
            let setter = CTFramesetterCreateWithAttributedString(string)
            let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: 0), nil, CGSize(width: width, height: .greatestFiniteMagnitude), nil)
            return ceil(size.height)
        }

        /// Text that may break across pages, at a line.
        mutating func text(_ string: String, font: NSFont, color: CGFloat, spacingAfter: CGFloat, lineSpacing: CGFloat = 1.5) {
            let full = attributed(string, font: font, gray: color, lineSpacing: lineSpacing)
            guard full.length > 0 else { return }
            var location = 0
            while location < full.length {
                let rest = full.attributedSubstring(from: NSRange(location: location, length: full.length - location))
                let needed = height(of: rest, width: width)
                if needed <= remaining {
                    add(.text(rest, CGRect(x: margin, y: y, width: width, height: needed)))
                    y += needed + spacingAfter
                    return
                }
                // How much of it fits here.
                let setter = CTFramesetterCreateWithAttributedString(rest)
                let room = max(remaining, 0)
                if room < font.pointSize * 2 && y > margin { newPage(); continue }
                let path = CGPath(rect: CGRect(x: 0, y: 0, width: width, height: room), transform: nil)
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: 0), path, nil)
                let visible = CTFrameGetVisibleStringRange(frame)
                if visible.length == 0 {
                    if y > margin { newPage(); continue }
                    // A single line taller than a page can't happen; place it to stay finite.
                    add(.text(rest, CGRect(x: margin, y: y, width: width, height: needed)))
                    return
                }
                let head = rest.attributedSubstring(from: NSRange(location: 0, length: visible.length))
                let headHeight = min(height(of: head, width: width), room)
                add(.text(head, CGRect(x: margin, y: y, width: width, height: headHeight)))
                location += visible.length
                newPage()
            }
        }

        mutating func bullet(_ item: String) {
            let indent: CGFloat = 14
            let body = attributed(item, font: fonts.regular(fonts.bodySize), gray: 0.1)
            let needed = height(of: body, width: width - indent)
            if needed > remaining, y > margin { newPage() }
            add(.text(attributed("•", font: fonts.regular(fonts.bodySize), gray: 0.1), CGRect(x: margin + 3, y: y, width: indent, height: needed)))
            add(.text(body, CGRect(x: margin + indent, y: y, width: width - indent, height: needed)))
            y += needed + 2
        }

        mutating func keyValues(_ pairs: [PrintKeyValue]) {
            let labelWidth = min(width * 0.28, 150)
            let valueWidth = width - labelWidth - 8
            for pair in pairs {
                let label = attributed(pair.label, font: fonts.bold(fonts.bodySize - 1), gray: 0.35)
                let value = attributed(pair.value.isEmpty ? "—" : pair.value, font: fonts.regular(fonts.bodySize), gray: 0)
                let rowHeight = max(height(of: label, width: labelWidth), height(of: value, width: valueWidth))
                if rowHeight > remaining { newPage() }
                add(.text(label, CGRect(x: margin, y: y, width: labelWidth, height: rowHeight)))
                add(.text(value, CGRect(x: margin + labelWidth + 8, y: y, width: valueWidth, height: rowHeight)))
                y += rowHeight + 3
            }
            y += 3
        }

        mutating func table(_ table: PrintTable) {
            guard !table.columns.isEmpty else { return }
            let totalWeight = table.columns.map(\.weight).reduce(0, +)
            let padding: CGFloat = 4
            let widths = table.columns.map { CGFloat($0.weight / max(totalWeight, 0.001)) * width }
            let size = max(fonts.bodySize - 2, 7.5)

            func rowHeight(_ values: [String], bold: Bool) -> CGFloat {
                var tallest: CGFloat = 0
                for (index, column) in table.columns.enumerated() {
                    let text = attributed(index < values.count ? values[index] : "", font: bold ? fonts.bold(size) : fonts.regular(size), gray: 0, lineSpacing: 0.5, alignment: column.alignsRight ? .right : .left)
                    tallest = max(tallest, height(of: text, width: widths[index] - 2 * padding))
                }
                return tallest + 2 * padding - 2
            }
            func drawRow(_ values: [String], bold: Bool, shaded: CGFloat?) {
                let h = rowHeight(values, bold: bold)
                if let shaded { add(.fill(CGRect(x: margin, y: y, width: width, height: h), gray: shaded)) }
                var x = margin
                for (index, column) in table.columns.enumerated() {
                    let text = attributed(index < values.count ? values[index] : "", font: bold ? fonts.bold(size) : fonts.regular(size), gray: bold ? 0.15 : 0, lineSpacing: 0.5, alignment: column.alignsRight ? .right : .left)
                    add(.text(text, CGRect(x: x + padding, y: y + padding - 1, width: widths[index] - 2 * padding, height: h)))
                    x += widths[index]
                }
                y += h
                add(.line(from: CGPoint(x: margin, y: y), to: CGPoint(x: margin + width, y: y), width: 0.3, gray: 0.8))
            }

            let header = table.columns.map(\.title)
            let headerHeight = rowHeight(header, bold: true)
            if let first = table.rows.first, headerHeight + rowHeight(first, bold: false) > remaining { newPage() }
            else if table.rows.isEmpty, headerHeight > remaining { newPage() }
            drawRow(header, bold: true, shaded: 0.92)
            for (index, row) in table.rows.enumerated() {
                if rowHeight(row, bold: false) > remaining {
                    newPage()
                    drawRow(header, bold: true, shaded: 0.92)
                }
                drawRow(row, bold: false, shaded: index.isMultiple(of: 2) ? nil : 0.97)
            }
            y += 8
        }

        // MARK: Letterhead

        mutating func letterhead() {
            let image = profile.logoData.flatMap { PrintLogo.cgImage(from: $0) }
            let lines = identity.lines
            guard image != nil || !lines.isEmpty else { return }
            let logoHeight = CGFloat(profile.logoHeight)
            var logoSize = CGSize.zero
            if let image, image.height > 0 {
                let aspect = CGFloat(image.width) / CGFloat(image.height)
                logoSize = CGSize(width: min(logoHeight * aspect, width * 0.4), height: logoHeight)
                if logoHeight * aspect > width * 0.4 { logoSize.height = logoSize.width / aspect }
            }
            let top = y
            // Identity text, set in the opposite corner (or centered under a centered logo).
            let identityWidth = width - (logoSize.width > 0 && profile.logoPlacement != .center ? logoSize.width + 18 : 0)
            let nameFont = fonts.bold(fonts.bodySize + 1)
            let lineFont = fonts.regular(max(fonts.bodySize - 1.5, 8))
            let textAlignment: NSTextAlignment = {
                if logoSize.width == 0 { return profile.logoPlacement == .center ? .center : .left }
                switch profile.logoPlacement {
                case .left: return .right
                case .right: return .left
                case .center: return .center
                }
            }()
            let composed = NSMutableAttributedString()
            for (index, line) in lines.enumerated() {
                let isName = index == 0 && !identity.name.trimmingCharacters(in: .whitespaces).isEmpty
                composed.append(attributed(line + (index == lines.count - 1 ? "" : "\n"), font: isName ? nameFont : lineFont, gray: isName ? 0 : 0.3, lineSpacing: 1, alignment: textAlignment))
            }
            let textHeight = height(of: composed, width: identityWidth)

            if profile.logoPlacement == .center, let image {
                let rect = CGRect(x: margin + (width - logoSize.width) / 2, y: top, width: logoSize.width, height: logoSize.height)
                add(.image(image, rect))
                y = top + logoSize.height + 6
                if textHeight > 0 {
                    add(.text(composed, CGRect(x: margin, y: y, width: width, height: textHeight)))
                    y += textHeight
                }
            } else {
                if let image {
                    let x = profile.logoPlacement == .left ? margin : margin + width - logoSize.width
                    add(.image(image, CGRect(x: x, y: top, width: logoSize.width, height: logoSize.height)))
                }
                if textHeight > 0 {
                    let x = (logoSize.width > 0 && profile.logoPlacement == .left) ? margin + logoSize.width + 18 : margin
                    add(.text(composed, CGRect(x: x, y: top, width: identityWidth, height: textHeight)))
                }
                y = top + max(logoSize.height, textHeight)
            }
            y += 8
            add(.line(from: CGPoint(x: margin, y: y), to: CGPoint(x: margin + width, y: y), width: 0.75, gray: 0.55))
            y += 16
        }
    }
}

/// The logo as it is kept: a PNG no larger than a letterhead needs.
nonisolated enum PrintLogo {
    static let maxPixelHeight: CGFloat = 400

    static func cgImage(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// PNG data scaled to at most `maxPixelHeight` tall, from any image file's bytes; nil when it isn't an image.
    static func normalized(_ data: Data) -> Data? {
        guard let image = cgImage(from: data), image.width > 0, image.height > 0 else { return nil }
        let scale = min(1, maxPixelHeight / CGFloat(image.height))
        let width = max(Int((CGFloat(image.width) * scale).rounded()), 1)
        let height = max(Int((CGFloat(image.height) * scale).rounded()), 1)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: scaled)
        return rep.representation(using: .png, properties: [:])
    }
}
