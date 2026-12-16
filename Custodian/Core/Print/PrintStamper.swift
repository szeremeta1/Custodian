//
//  PrintStamper.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  The page furniture every printout shares, drawn into a PDF context on
//  top of a page: the confidentiality banner, header and footer text with
//  {{tokens}}, the date stamp, "Page X of Y", the Bates-style page ID and
//  the diagonal watermark. It sits in the outer edge of the page, so it
//  works the same on a page Custodian typeset and on a received PDF.
//

import AppKit
import CoreText

/// What the furniture on one job's pages can say.
nonisolated struct PrintJobInfo: Equatable, Sendable {
    var title = ""
    var reference = ""
    var agency = ""
    var name = ""
    var date = Date.now
}

nonisolated enum PrintTokens {
    /// `{{TITLE}}`, `{{REFERENCE}}`, `{{AGENCY}}`, `{{NAME}}`, `{{DATE}}`, `{{PAGE}}` and `{{PAGES}}`, in any case.
    static func expand(_ text: String, info: PrintJobInfo, page: Int, pageCount: Int, dateStyle: PrintDateStyle = .long) -> String {
        guard text.contains("{{") else { return text }
        let values: [(String, String)] = [
            ("{{TITLE}}", info.title),
            ("{{REFERENCE}}", info.reference),
            ("{{AGENCY}}", info.agency),
            ("{{NAME}}", info.name),
            ("{{DATE}}", (dateStyle == .none ? PrintDateStyle.long : dateStyle).text(for: info.date) ?? ""),
            ("{{PAGES}}", String(pageCount)),
            ("{{PAGE}}", String(page)),
        ]
        var result = text
        for (token, value) in values {
            result = result.replacingOccurrences(of: token, with: value, options: [.caseInsensitive])
        }
        return tidy(result)
    }

    /// A token that came out empty leaves no stray separator behind: "{{REFERENCE}} · {{NAME}}" with no
    /// reference is just the name, and with neither it is nothing.
    static func tidy(_ text: String) -> String {
        let separators = CharacterSet(charactersIn: "·•|-–—,;:/").union(.whitespaces)
        var parts = text.components(separatedBy: " · ")
        parts = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let joined = parts.joined(separator: " · ")
        return joined.trimmingCharacters(in: separators).isEmpty ? "" : joined
    }
}

nonisolated enum PrintStamper {
    /// Draws the furniture for page `page` (1-based) of `pageCount` onto `context`, whose origin is the page's bottom-left.
    static func draw(
        in context: CGContext,
        pageRect: CGRect,
        page: Int,
        pageCount: Int,
        profile rawProfile: PrintProfile,
        info: PrintJobInfo,
        bates: BatesNumbering?,
        pageIndexInJob: Int? = nil,
        smallLogo: CGImage? = nil
    ) {
        let profile = rawProfile.clamped
        let fonts = PrintFonts(profile: profile)
        let inset: CGFloat = 36
        let usable = pageRect.width - 2 * inset
        let banner = profile.bannerText
        let numbers = (pageCount == 1 && profile.hidePageNumberOnSinglePage) ? nil : profile.pageNumbers.text(page: page, total: pageCount)

        // Header: banner on the outermost line, then headerText | logo | date.
        var topLine = pageRect.maxY - 17
        if let banner, profile.confidentialityPlacement.inHeader {
            text(banner, in: context, rect: CGRect(x: pageRect.minX + inset, y: topLine, width: usable, height: 10), alignment: .center, font: fonts.bold(8), gray: 0.2, tracking: 1.2)
            topLine -= 12
        }
        let headerText = PrintTokens.expand(profile.headerText, info: info, page: page, pageCount: pageCount)
        let dateText = profile.dateStamp.text(for: info.date)
        if !headerText.isEmpty || dateText != nil || smallLogo != nil {
            var leftX = pageRect.minX + inset
            if let smallLogo, smallLogo.height > 0 {
                let height: CGFloat = 14
                let width = height * CGFloat(smallLogo.width) / CGFloat(smallLogo.height)
                context.draw(smallLogo, in: CGRect(x: leftX, y: topLine - 3, width: min(width, 60), height: height))
                leftX += min(width, 60) + 6
            }
            if !headerText.isEmpty {
                text(headerText, in: context, rect: CGRect(x: leftX, y: topLine, width: usable * 0.62 - (leftX - pageRect.minX - inset), height: 10), alignment: .left, font: fonts.regular(8), gray: 0.35)
            }
            if let dateText {
                text(dateText, in: context, rect: CGRect(x: pageRect.minX + inset + usable * 0.62, y: topLine, width: usable * 0.38, height: 10), alignment: .right, font: fonts.regular(8), gray: 0.35)
            }
        }

        // Footer: footerText | Page X of Y | Bates, then the banner on the outermost line.
        var bottomLine = pageRect.minY + 14
        if let banner, profile.confidentialityPlacement.inFooter {
            text(banner, in: context, rect: CGRect(x: pageRect.minX + inset, y: bottomLine - 2, width: usable, height: 10), alignment: .center, font: fonts.bold(8), gray: 0.2, tracking: 1.2)
            bottomLine += 12
        }
        let footerText = PrintTokens.expand(profile.footerText, info: info, page: page, pageCount: pageCount)
        let batesID = bates.map { $0.id(forPage: pageIndexInJob ?? (page - 1)) }
        if !footerText.isEmpty {
            text(footerText, in: context, rect: CGRect(x: pageRect.minX + inset, y: bottomLine, width: usable * 0.36, height: 10), alignment: .left, font: fonts.regular(8), gray: 0.35)
        }
        if let numbers {
            text(numbers, in: context, rect: CGRect(x: pageRect.minX + inset + usable * 0.36, y: bottomLine, width: usable * 0.28, height: 10), alignment: .center, font: fonts.regular(8), gray: 0.35)
        }
        if let batesID {
            text(batesID, in: context, rect: CGRect(x: pageRect.minX + inset + usable * 0.64, y: bottomLine, width: usable * 0.36, height: 11), alignment: .right, font: fonts.bold(9), gray: 0.1)
        }

        if profile.watermarkEnabled {
            watermark(profile.watermarkText, opacity: profile.watermarkOpacity, angle: profile.watermarkAngle, in: context, pageRect: pageRect, fonts: fonts)
        }
    }

    /// The font size at which `text` fills about 80% of the line it can run along at `angle` degrees across a page.
    static func watermarkFontSize(for string: String, angle: Double, pageSize: CGSize, fontName: String) -> CGFloat {
        let font = NSFont(name: fontName, size: 100) ?? NSFont.boldSystemFont(ofSize: 100)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: [.font: font]))
        let natural = max(CTLineGetTypographicBounds(line, nil, nil, nil), 1)
        let radians = angle * .pi / 180
        let along = min(pageSize.width / max(cos(radians), 0.05), pageSize.height / max(sin(radians), 0.05)) * 0.8
        return min(max(100 * CGFloat(along) / CGFloat(natural), 18), 170)
    }

    static func watermark(_ string: String, opacity: Double, angle: Double, in context: CGContext, pageRect: CGRect, fonts: PrintFonts) {
        let words = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        let size = watermarkFontSize(for: words, angle: angle, pageSize: pageRect.size, fontName: fonts.profile.fontFamily.boldName)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: fonts.bold(size),
            .foregroundColor: NSColor(white: 0.35, alpha: 1),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: attributes))
        var ascent: CGFloat = 0, descent: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        context.saveGState()
        context.setAlpha(CGFloat(opacity))
        context.translateBy(x: pageRect.midX, y: pageRect.midY)
        context.rotate(by: CGFloat(angle * .pi / 180))
        context.textPosition = CGPoint(x: -width / 2, y: -(ascent - descent) / 2)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    /// One line of text in `rect` (origin bottom-left), cut with an ellipsis when it is too long.
    static func text(_ string: String, in context: CGContext, rect: CGRect, alignment: NSTextAlignment, font: NSFont, gray: CGFloat, tracking: CGFloat = 0) {
        guard !string.isEmpty, rect.width > 4 else { return }
        let singleLine = string.replacingOccurrences(of: "\n", with: "  ")
        var attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(white: gray, alpha: 1)]
        if tracking != 0 { attributes[.kern] = tracking }
        var line = CTLineCreateWithAttributedString(NSAttributedString(string: singleLine, attributes: attributes))
        var width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        if width > rect.width {
            let token = CTLineCreateWithAttributedString(NSAttributedString(string: "…", attributes: attributes))
            if let cut = CTLineCreateTruncatedLine(line, Double(rect.width), .end, token) {
                line = cut
                width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            }
        }
        let x: CGFloat
        switch alignment {
        case .center: x = rect.minX + (rect.width - width) / 2
        case .right: x = rect.maxX - width
        default: x = rect.minX
        }
        context.saveGState()
        context.setAlpha(1)
        context.textPosition = CGPoint(x: x, y: rect.minY)
        CTLineDraw(line, context)
        context.restoreGState()
    }
}
