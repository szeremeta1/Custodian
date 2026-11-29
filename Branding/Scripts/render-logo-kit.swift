#!/usr/bin/swift
//
//  render-logo-kit.swift
//  Custodian branding
//
//  Renders the logo kit: README headers (light/dark), flat and monochrome
//  marks, wordmarks, the GitHub social preview, copies of the rounded app
//  icon, and Custodian.icns (built with iconutil from a temporary .iconset).
//
//  Source art: Branding/AppIcon/icon_*.png (from render-icon.swift).
//  Wordmark face: Baskerville (system, /System/Library/Fonts/Supplemental).
//  Run render-icon.swift first if the icons are missing, then:
//      swift Branding/Scripts/render-logo-kit.swift
//

import AppKit

// MARK: - Palette

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let custodianBlue = color(0x2F6FED)
let inkNavy = color(0x0B1F3F)
let deepDocket = color(0x16346B)
let nearBlack = color(0x101418)
let nearWhite = color(0xF5F7FA)
let black = NSColor.black
let white = NSColor.white

let tagline = "Public records, kept in order."
let wordmarkText = "Custodian"

// MARK: - Paths

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
let brandingDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let iconDir = brandingDir.appending(path: "AppIcon")
let headerDir = brandingDir.appending(path: "Header")
let logosDir = brandingDir.appending(path: "Logos")
let logosIconDir = logosDir.appending(path: "app-icon")
let fm = FileManager.default
for dir in [headerDir, logosDir, logosIconDir] {
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
}

guard let icon2048 = NSImage(contentsOf: iconDir.appending(path: "icon_2048.png")) else {
    fatalError("Missing Branding/AppIcon/icon_2048.png — run render-icon.swift first")
}

// MARK: - Fonts

func baskerville(_ size: CGFloat, face: String = "Baskerville-SemiBold") -> NSFont {
    guard let font = NSFont(name: face, size: size) else {
        fatalError("Baskerville face \(face) not found")
    }
    return font
}

func attributed(_ text: String, font: NSFont, color: NSColor, kern: CGFloat = 0) -> NSAttributedString {
    NSAttributedString(string: text, attributes: [
        .font: font, .foregroundColor: color, .kern: kern,
    ])
}

/// Tight typographic bounds of a single line, relative to its baseline origin.
func lineBounds(_ string: NSAttributedString) -> NSRect {
    let line = CTLineCreateWithAttributedString(string)
    return CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
}

/// Draws a line so its tight ink bounds have their lower-left at `origin`.
func drawLine(_ string: NSAttributedString, inkOrigin origin: NSPoint) {
    let b = lineBounds(string)
    string.draw(at: NSPoint(x: origin.x - b.minX, y: origin.y - b.minY))
}

// MARK: - Bitmap helpers

func render(width: Int, height: Int, to url: URL, draw: (NSRect) -> Void) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Could not create bitmap \(width)×\(height)")
    }
    context.imageInterpolation = .high
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    draw(NSRect(x: 0, y: 0, width: width, height: height))
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed for \(url.lastPathComponent)")
    }
    try! data.write(to: url)
    print("  \(url.deletingLastPathComponent().lastPathComponent)/\(url.lastPathComponent)  (\(width)×\(height))")
}

func tintedSymbol(_ name: String, pointSize: CGFloat, color tint: NSColor) -> NSImage {
    let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration) else { fatalError("Symbol \(name) unavailable") }
    let size = base.size
    let tinted = NSImage(size: size)
    tinted.lockFocus()
    base.draw(in: NSRect(origin: .zero, size: size))
    tint.set()
    NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
    tinted.unlockFocus()
    return tinted
}

// MARK: - Header (icon left; wordmark + tagline right)

/// Draws the lockup centered in `bounds`, with the icon `iconSide` tall.
func drawLockup(in bounds: NSRect, iconSide: CGFloat, wordSize: CGFloat, taglineSize: CGFloat,
                ink: NSColor, taglineInk: NSColor) {
    let word = attributed(wordmarkText, font: baskerville(wordSize), color: ink, kern: -wordSize * 0.01)
    let tag = attributed(tagline, font: baskerville(taglineSize, face: "Baskerville-Italic"), color: taglineInk,
                         kern: taglineSize * 0.01)
    let wb = lineBounds(word), tb = lineBounds(tag)
    let gap = wordSize * 0.20          // word baseline-box to tagline ink gap
    let blockHeight = wb.height + gap + tb.height
    let textWidth = max(wb.width, tb.width)
    let iconGap = iconSide * 0.10
    let totalWidth = iconSide + iconGap + textWidth
    let left = bounds.midX - totalWidth / 2

    icon2048.draw(in: NSRect(x: left, y: bounds.midY - iconSide / 2, width: iconSide, height: iconSide))

    let textX = left + iconSide + iconGap
    let blockBottom = bounds.midY - blockHeight / 2
    drawLine(tag, inkOrigin: NSPoint(x: textX + wordSize * 0.012, y: blockBottom))
    drawLine(word, inkOrigin: NSPoint(x: textX, y: blockBottom + tb.height + gap))
}

print("Rendering headers…")
render(width: 1600, height: 400, to: headerDir.appending(path: "header-light.png")) { b in
    drawLockup(in: b, iconSide: 380, wordSize: 190, taglineSize: 56,
               ink: nearBlack, taglineInk: nearBlack.withAlphaComponent(0.72))
}
render(width: 1600, height: 400, to: headerDir.appending(path: "header-dark.png")) { b in
    drawLockup(in: b, iconSide: 380, wordSize: 190, taglineSize: 56,
               ink: nearWhite, taglineInk: nearWhite.withAlphaComponent(0.74))
}

// MARK: - Marks (glyph only, no squircle, no gradient)

func drawMark(in bounds: NSRect, tint: NSColor) {
    let symbol = tintedSymbol("building.columns.fill", pointSize: 600, color: tint)
    let targetWidth = bounds.width * 0.84
    let scale = targetWidth / symbol.size.width
    let size = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
    symbol.draw(in: NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
                           width: size.width, height: size.height))
}

print("Rendering marks…")
render(width: 1024, height: 1024, to: logosDir.appending(path: "mark-flat.png")) { drawMark(in: $0, tint: custodianBlue) }
render(width: 1024, height: 1024, to: logosDir.appending(path: "mark-black.png")) { drawMark(in: $0, tint: black) }
render(width: 1024, height: 1024, to: logosDir.appending(path: "mark-white.png")) { drawMark(in: $0, tint: white) }

// MARK: - Wordmarks (text only, tight crop with even padding)

func renderWordmark(name: String, ink: NSColor) {
    let size: CGFloat = 320
    let word = attributed(wordmarkText, font: baskerville(size), color: ink, kern: -size * 0.01)
    let b = lineBounds(word)
    let pad = size * 0.12
    let width = Int(ceil(b.width + pad * 2)), height = Int(ceil(b.height + pad * 2))
    render(width: width, height: height, to: logosDir.appending(path: name)) { _ in
        drawLine(word, inkOrigin: NSPoint(x: pad, y: pad))
    }
}

print("Rendering wordmarks…")
renderWordmark(name: "wordmark-light.png", ink: nearBlack)   // for light backgrounds
renderWordmark(name: "wordmark-dark.png", ink: nearWhite)    // for dark backgrounds

// MARK: - Social preview (1280×640, opaque)

print("Rendering social preview…")
render(width: 1280, height: 640, to: logosDir.appending(path: "social-preview.png")) { b in
    NSGradient(starting: inkNavy, ending: color(0x142B52))?.draw(in: b, angle: 75)
    // Keep everything inside GitHub's 40 pt safe margin; lockup is centered.
    drawLockup(in: b, iconSide: 330, wordSize: 150, taglineSize: 44,
               ink: white, taglineInk: white.withAlphaComponent(0.72))
}

// MARK: - Rounded app icon copies

print("Copying rounded app icon…")
for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    let src = iconDir.appending(path: "icon_\(pixels).png")
    let dst = logosIconDir.appending(path: "icon_\(pixels).png")
    try? fm.removeItem(at: dst)
    try fm.copyItem(at: src, to: dst)
    print("  app-icon/icon_\(pixels).png")
}

// MARK: - Custodian.icns

print("Building Custodian.icns…")
let tmp = fm.temporaryDirectory.appending(path: "custodian-iconset-\(ProcessInfo.processInfo.processIdentifier)")
let iconset = tmp.appending(path: "Custodian.iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
let slots: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, pixels) in slots {
    try fm.copyItem(at: iconDir.appending(path: "icon_\(pixels).png"), to: iconset.appending(path: name))
}
let icnsURL = logosDir.appending(path: "Custodian.icns")
try? fm.removeItem(at: icnsURL)
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", icnsURL.path]
try process.run()
process.waitUntilExit()
try? fm.removeItem(at: tmp)
guard process.terminationStatus == 0 else { fatalError("iconutil failed") }
print("  Custodian.icns")

print("Done.")
