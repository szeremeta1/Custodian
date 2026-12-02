//
//  RedactionScanner.swift
//  Custodian
//  SPDX-License-Identifier: GPL-3.0-or-later
//
//  Finds redactions that didn't redact. Agencies often "redact" a PDF by
//  drawing a box over the words, or highlighting them in black, and
//  sending the file with the words still in it: select-all and paste
//  brings them back. That matters twice over: the record may disclose
//  what the agency meant to withhold (a person's address, a juvenile's
//  name), and the requester should know before sharing the file onward.
//
//  The scanner only flags. It reports where on which page, and how many
//  characters sit under the cover; it never returns the covered text.
//
//  How a page is checked:
//    1. Every filled rectangle in the page's drawing instructions (and in
//       the forms it draws) is a candidate, whatever its color: black
//       boxes and white-out alike.
//    2. A candidate with text-layer characters inside it is rendered. If
//       that patch of the page comes out one flat color, the text isn't
//       visible, so something is covering it. A table header (dark band,
//       white words) or a tinted cell renders with its words showing and
//       is not flagged.
//    3. Annotations are checked too: a redaction mark that was never
//       applied, an opaque shape, or a black highlight over text.
//
//  Not detected: text hidden under a pasted image, and text hidden by
//  shapes that aren't rectangles. A clean result means "nothing found",
//  not "proven safe".
//

import CoreGraphics
import Foundation
import PDFKit

nonisolated struct RedactionFinding: Sendable, Equatable {
    enum Kind: String, Sendable {
        /// A drawn box hides text that is still in the file.
        case coveredText
        /// A shape or black highlight added on top hides text.
        case annotationOverText
        /// A redaction was marked but never applied.
        case unappliedRedaction
    }

    /// Zero-based page.
    var pageIndex: Int
    var kind: Kind
    /// Where on the page, in PDF points.
    var bounds: CGRect
    /// How many characters of text sit under the cover.
    var characterCount: Int
}

nonisolated struct RedactionReport: Sendable, Equatable {
    var pageCount: Int
    var findings: [RedactionFinding]

    var isClean: Bool { findings.isEmpty }
    /// Pages with at least one finding, one-based, in order.
    var affectedPages: [Int] { Array(Set(findings.map { $0.pageIndex + 1 })).sorted() }
    var hiddenCharacterCount: Int { findings.reduce(0) { $0 + $1.characterCount } }
}

nonisolated enum RedactionScanner {
    /// Smaller boxes are rules, underlines and bullets, not redactions.
    static let minimumWidth: CGFloat = 6
    static let minimumHeight: CGFloat = 4
    /// A lone covered character is usually a stray overlap.
    static let minimumCharacters = 2
    /// A box over most of the page is a background.
    static let maximumPageFraction: CGFloat = 0.9
    /// Largest difference between color channels still counted as flat.
    static let flatTolerance = 16
    static let maximumPages = 2_000

    /// Nil when the file isn't a PDF that can be read (missing, damaged,
    /// or locked with a password).
    static func scan(fileAt url: URL) -> RedactionReport? {
        guard let document = PDFDocument(url: url) else { return nil }
        return scan(document)
    }

    static func scan(data: Data) -> RedactionReport? {
        guard let document = PDFDocument(data: data) else { return nil }
        return scan(document)
    }

    static func scan(_ document: PDFDocument) -> RedactionReport? {
        guard !document.isLocked || document.unlock(withPassword: "") else { return nil }
        var findings: [RedactionFinding] = []
        let pageCount = document.pageCount
        for index in 0..<min(pageCount, maximumPages) {
            guard let page = document.page(at: index) else { continue }
            findings += scan(page, index: index)
        }
        return RedactionReport(pageCount: pageCount, findings: findings)
    }

    // MARK: One page

    private static func scan(_ page: PDFPage, index: Int) -> [RedactionFinding] {
        let characters = characterCenters(on: page)
        guard !characters.isEmpty else { return [] }
        let pageBounds = page.bounds(for: .mediaBox)
        let pageArea = max(pageBounds.width * pageBounds.height, 1)

        func covered(by rect: CGRect) -> Int {
            characters.reduce(0) { $0 + (rect.contains($1) ? 1 : 0) }
        }
        func plausible(_ rect: CGRect) -> Bool {
            rect.width >= minimumWidth && rect.height >= minimumHeight
                && (rect.width * rect.height) / pageArea <= maximumPageFraction
        }

        var findings: [RedactionFinding] = []

        // Drawn boxes: candidates first (cheap), then one render of the
        // page to see whether the text under each is visible.
        var candidates: [(rect: CGRect, count: Int)] = []
        if let pageRef = page.pageRef {
            for rect in filledRectangles(on: pageRef) where plausible(rect) {
                let count = covered(by: rect)
                if count >= minimumCharacters, !candidates.contains(where: { $0.rect == rect }) {
                    candidates.append((rect, count))
                }
            }
            if !candidates.isEmpty, let bitmap = PageBitmap(page: pageRef) {
                for candidate in candidates where bitmap.isFlat(candidate.rect, tolerance: flatTolerance) {
                    findings.append(RedactionFinding(
                        pageIndex: index, kind: .coveredText, bounds: candidate.rect, characterCount: candidate.count
                    ))
                }
            }
        }

        for annotation in page.annotations {
            guard let kind = coveringKind(of: annotation), plausible(annotation.bounds) else { continue }
            let count = covered(by: annotation.bounds)
            guard count >= minimumCharacters else { continue }
            findings.append(RedactionFinding(
                pageIndex: index, kind: kind, bounds: annotation.bounds, characterCount: count
            ))
        }
        return findings
    }

    /// The center of every visible (non-space) character in the page's
    /// text layer, in page points.
    private static func characterCenters(on page: PDFPage) -> [CGPoint] {
        guard let string = page.string, !string.isEmpty else { return [] }
        let text = string as NSString
        let count = min(page.numberOfCharacters, text.length)
        var centers: [CGPoint] = []
        centers.reserveCapacity(count)
        let spaces = CharacterSet.whitespacesAndNewlines
        for index in 0..<count {
            if let scalar = Unicode.Scalar(text.character(at: index)), spaces.contains(scalar) { continue }
            let bounds = page.characterBounds(at: index)
            guard bounds.width > 0, bounds.height > 0 else { continue }
            centers.append(CGPoint(x: bounds.midX, y: bounds.midY))
        }
        return centers
    }

    /// Whether an annotation hides what is under it, and how.
    private static func coveringKind(of annotation: PDFAnnotation) -> RedactionFinding.Kind? {
        switch annotation.type {
        case "Redact":
            return .unappliedRedaction
        case "Square", "Circle", "Polygon":
            guard let fill = annotation.interiorColor, isOpaque(fill) else { return nil }
            return .annotationOverText
        case "Highlight":
            return isOpaque(annotation.color) && isDark(annotation.color) ? .annotationOverText : nil
        default:
            return nil
        }
    }

    private static func isOpaque(_ color: NSColor) -> Bool {
        color.alphaComponent >= 0.99
    }

    private static func isDark(_ color: NSColor) -> Bool {
        guard let rgb = color.usingColorSpace(.deviceRGB) else { return false }
        return max(rgb.redComponent, rgb.greenComponent, rgb.blueComponent) < 0.15
    }

    // MARK: Drawing instructions

    /// Every filled rectangle the page draws, in page points.
    static func filledRectangles(on page: CGPDFPage) -> [CGRect] {
        guard let table = CGPDFOperatorTableCreate() else { return [] }
        defer { CGPDFOperatorTableRelease(table) }
        ContentState.install(on: table)

        let state = ContentState(table: table)
        let stream = CGPDFContentStreamCreateWithPage(page)
        defer { CGPDFContentStreamRelease(stream) }
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(state).toOpaque())
        defer { CGPDFScannerRelease(scanner) }
        CGPDFScannerScan(scanner)
        return state.filled
    }
}

// MARK: - Content stream state

/// The little of a PDF graphics state the scanner follows: the transform,
/// the path under construction, and the forms being drawn.
nonisolated private final class ContentState {
    static let maximumFormDepth = 6
    static let maximumRectangles = 20_000

    let table: CGPDFOperatorTableRef
    var transform = CGAffineTransform.identity
    var saved: [CGAffineTransform] = []
    /// Finished subpaths that are rectangles, already in page points.
    var pathRectangles: [CGRect] = []
    /// Points of the subpath being drawn with m/l; nil once it curves.
    var subpath: [CGPoint]? = []
    var filled: [CGRect] = []
    var formDepth = 0

    init(table: CGPDFOperatorTableRef) {
        self.table = table
    }

    static func state(_ info: UnsafeMutableRawPointer?) -> ContentState? {
        info.map { Unmanaged<ContentState>.fromOpaque($0).takeUnretainedValue() }
    }

    static func numbers(_ scanner: CGPDFScannerRef, _ count: Int) -> [CGFloat]? {
        var values = [CGFloat](repeating: 0, count: count)
        for index in stride(from: count - 1, through: 0, by: -1) {
            var value: CGPDFReal = 0
            guard CGPDFScannerPopNumber(scanner, &value) else { return nil }
            values[index] = value
        }
        return values
    }

    func closeSubpath() {
        defer { subpath = [] }
        guard let points = subpath, points.count >= 4 else { return }
        // Four corners (a fifth may repeat the first), sides along the axes.
        let corners = points.count == 5 && points[0] == points[4] ? Array(points.prefix(4)) : points
        guard corners.count == 4 else { return }
        let xs = Set(corners.map { ($0.x * 100).rounded() })
        let ys = Set(corners.map { ($0.y * 100).rounded() })
        guard xs.count == 2, ys.count == 2 else { return }
        let rect = CGRect(
            x: corners.map(\.x).min() ?? 0, y: corners.map(\.y).min() ?? 0,
            width: (corners.map(\.x).max() ?? 0) - (corners.map(\.x).min() ?? 0),
            height: (corners.map(\.y).max() ?? 0) - (corners.map(\.y).min() ?? 0)
        )
        pathRectangles.append(rect.applying(transform))
    }

    func endPath(filling: Bool) {
        closeSubpath()
        if filling, filled.count < Self.maximumRectangles {
            filled += pathRectangles.map(\.standardized)
        }
        pathRectangles = []
        subpath = []
    }

    static func install(on table: CGPDFOperatorTableRef) {
        CGPDFOperatorTableSetCallback(table, "q") { _, info in
            guard let state = ContentState.state(info) else { return }
            state.saved.append(state.transform)
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, info in
            guard let state = ContentState.state(info), let last = state.saved.popLast() else { return }
            state.transform = last
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, info in
            guard let state = ContentState.state(info), let m = ContentState.numbers(scanner, 6) else { return }
            state.transform = CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5])
                .concatenating(state.transform)
        }
        CGPDFOperatorTableSetCallback(table, "re") { scanner, info in
            guard let state = ContentState.state(info), let r = ContentState.numbers(scanner, 4) else { return }
            state.closeSubpath()
            state.pathRectangles.append(CGRect(x: r[0], y: r[1], width: r[2], height: r[3]).standardized.applying(state.transform))
        }
        CGPDFOperatorTableSetCallback(table, "m") { scanner, info in
            guard let state = ContentState.state(info), let p = ContentState.numbers(scanner, 2) else { return }
            state.closeSubpath()
            state.subpath = [CGPoint(x: p[0], y: p[1])]
        }
        CGPDFOperatorTableSetCallback(table, "l") { scanner, info in
            guard let state = ContentState.state(info), let p = ContentState.numbers(scanner, 2) else { return }
            state.subpath?.append(CGPoint(x: p[0], y: p[1]))
        }
        CGPDFOperatorTableSetCallback(table, "h") { _, info in
            ContentState.state(info)?.closeSubpath()
        }
        for curve in ["c", "v", "y"] {
            CGPDFOperatorTableSetCallback(table, curve) { _, info in
                ContentState.state(info)?.subpath = nil
            }
        }
        for fill in ["f", "F", "f*", "B", "B*", "b", "b*"] {
            CGPDFOperatorTableSetCallback(table, fill) { _, info in
                ContentState.state(info)?.endPath(filling: true)
            }
        }
        for noFill in ["n", "S", "s"] {
            CGPDFOperatorTableSetCallback(table, noFill) { _, info in
                ContentState.state(info)?.endPath(filling: false)
            }
        }
        CGPDFOperatorTableSetCallback(table, "Do") { scanner, info in
            guard let state = ContentState.state(info) else { return }
            state.drawForm(scanner)
        }
    }

    /// A form is a reusable piece of page content with drawing
    /// instructions of its own; boxes drawn inside one count too.
    func drawForm(_ scanner: CGPDFScannerRef) {
        var name: UnsafePointer<CChar>?
        guard formDepth < Self.maximumFormDepth, CGPDFScannerPopName(scanner, &name), let name else { return }
        let parent = CGPDFScannerGetContentStream(scanner)
        guard let object = CGPDFContentStreamGetResource(parent, "XObject", name) else { return }
        var stream: CGPDFStreamRef?
        guard CGPDFObjectGetValue(object, .stream, &stream), let stream,
              let dictionary = CGPDFStreamGetDictionary(stream) else { return }
        var subtype: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(dictionary, "Subtype", &subtype), let subtype,
              String(cString: subtype) == "Form" else { return }

        var matrix = CGAffineTransform.identity
        var array: CGPDFArrayRef?
        if CGPDFDictionaryGetArray(dictionary, "Matrix", &array), let array, CGPDFArrayGetCount(array) == 6 {
            var m = [CGFloat](repeating: 0, count: 6)
            var complete = true
            for index in 0..<6 {
                var value: CGPDFReal = 0
                complete = complete && CGPDFArrayGetNumber(array, index, &value)
                m[index] = value
            }
            if complete {
                matrix = CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5])
            }
        }

        let outerTransform = transform
        let outerSaved = saved
        let outerPath = pathRectangles
        let outerSubpath = subpath
        transform = matrix.concatenating(transform)
        pathRectangles = []
        subpath = []
        formDepth += 1

        let formStream = CGPDFContentStreamCreateWithStream(stream, dictionary, parent)
        let formScanner = CGPDFScannerCreate(formStream, table, Unmanaged.passUnretained(self).toOpaque())
        CGPDFScannerScan(formScanner)
        CGPDFScannerRelease(formScanner)
        CGPDFContentStreamRelease(formStream)

        formDepth -= 1
        transform = outerTransform
        saved = outerSaved
        pathRectangles = outerPath
        subpath = outerSubpath
    }
}

// MARK: - Rendered page

/// The page drawn into memory once, so each candidate box is a lookup.
nonisolated private struct PageBitmap {
    private let context: CGContext
    private let origin: CGPoint
    private let scale: CGFloat
    private let width: Int
    private let height: Int

    /// Two pixels per point, less for very large pages.
    init?(page: CGPDFPage) {
        let box = page.getBoxRect(.mediaBox)
        guard box.width > 0, box.height > 0 else { return nil }
        let scale = min(2, 2_400 / max(box.width, box.height))
        let width = Int((box.width * scale).rounded(.up))
        let height = Int((box.height * scale).rounded(.up))
        guard width > 0, height > 0,
              let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              ) else { return nil }
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.drawPDFPage(page)
        self.context = context
        self.origin = box.origin
        self.scale = scale
        self.width = width
        self.height = height
    }

    /// Whether the patch of the page under `rect` is one flat color:
    /// nothing drawn there can be read.
    func isFlat(_ rect: CGRect, tolerance: Int) -> Bool {
        guard let base = context.data else { return false }
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        // Two pixels in from each edge: borders and soft edges don't count.
        let minX = max(0, Int(((rect.minX - origin.x) * scale).rounded(.up)) + 2)
        let maxX = min(width, Int(((rect.maxX - origin.x) * scale).rounded(.down)) - 2)
        // Memory rows run top to bottom; page coordinates bottom to top.
        let minY = max(0, height - Int(((rect.maxY - origin.y) * scale).rounded(.down)) + 2)
        let maxY = min(height, height - Int(((rect.minY - origin.y) * scale).rounded(.up)) - 2)
        guard maxX > minX, maxY > minY else { return false }

        var low = [Int](repeating: 255, count: 3)
        var high = [Int](repeating: 0, count: 3)
        for y in minY..<maxY {
            let row = y * width * 4
            for x in minX..<maxX {
                for channel in 0..<3 {
                    let value = Int(pixels[row + x * 4 + channel])
                    if value < low[channel] { low[channel] = value }
                    if value > high[channel] { high[channel] = value }
                }
            }
        }
        return (0..<3).allSatisfy { high[$0] - low[$0] <= tolerance }
    }
}
