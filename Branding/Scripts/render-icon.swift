#!/usr/bin/swift
//
//  render-icon.swift
//  Custodian branding
//
//  Renders the app icon (macOS squircle geometry: 824/1024 canvas, 22.5%
//  corner radius), a promotional banner, and the brand palette strip.
//  Pure AppKit — rerun any time: `swift Branding/Scripts/render-icon.swift`
//

import AppKit

// MARK: - Brand colors

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let skyAccent = color(0x4A8CFF)      // gradient top
let custodianBlue = color(0x2F6FED)  // primary brand
let deepDocket = color(0x16346B)     // gradient bottom
let inkNavy = color(0x0B1F3F)        // banner background base

// MARK: - Symbol

func whiteSymbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight) -> NSImage? {
    let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration) else { return nil }
    let size = base.size
    let tinted = NSImage(size: size)
    tinted.lockFocus()
    base.draw(in: NSRect(origin: .zero, size: size))
    NSColor.white.set()
    NSRect(origin: .zero, size: size).fill(using: .sourceAtop)
    tinted.unlockFocus()
    return tinted
}

// MARK: - Icon drawing

func drawIcon(canvas: CGFloat) {
    let inset = canvas * 100.0 / 1024.0
    let square = NSRect(x: inset, y: inset, width: canvas - inset * 2, height: canvas - inset * 2)
    let radius = square.width * 0.225
    let squircle = NSBezierPath(roundedRect: square, xRadius: radius, yRadius: radius)

    // Baked drop shadow, per the macOS icon template.
    NSGraphicsContext.current?.saveGraphicsState()
    let dropShadow = NSShadow()
    dropShadow.shadowColor = NSColor.black.withAlphaComponent(0.30)
    dropShadow.shadowBlurRadius = canvas * 0.020
    dropShadow.shadowOffset = NSSize(width: 0, height: -canvas * 0.009)
    dropShadow.set()
    deepDocket.setFill()
    squircle.fill()
    NSGraphicsContext.current?.restoreGraphicsState()

    // Body gradient.
    NSGradient(starting: deepDocket, ending: skyAccent)?.draw(in: squircle, angle: 90)

    // Soft radial highlight toward the top.
    if let highlight = NSGradient(colors: [NSColor.white.withAlphaComponent(0.22), NSColor.white.withAlphaComponent(0)]) {
        highlight.draw(in: squircle, relativeCenterPosition: NSPoint(x: 0, y: 0.7))
    }

    // Hairline inner edge.
    let edge = NSBezierPath(
        roundedRect: square.insetBy(dx: canvas * 0.0045, dy: canvas * 0.0045),
        xRadius: radius - canvas * 0.0045,
        yRadius: radius - canvas * 0.0045
    )
    edge.lineWidth = canvas * 0.006
    NSColor.white.withAlphaComponent(0.14).setStroke()
    edge.stroke()

    // Glyph: the records hall.
    guard let symbol = whiteSymbol("building.columns.fill", pointSize: square.width * 0.4, weight: .medium) else { return }
    let targetWidth = square.width * 0.60
    let scale = targetWidth / symbol.size.width
    let drawSize = NSSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
    let origin = NSPoint(
        x: square.midX - drawSize.width / 2,
        y: square.midY - drawSize.height / 2 + square.height * 0.01
    )

    NSGraphicsContext.current?.saveGraphicsState()
    let glyphShadow = NSShadow()
    glyphShadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    glyphShadow.shadowBlurRadius = canvas * 0.012
    glyphShadow.shadowOffset = NSSize(width: 0, height: -canvas * 0.006)
    glyphShadow.set()
    symbol.draw(in: NSRect(origin: origin, size: drawSize))
    NSGraphicsContext.current?.restoreGraphicsState()
}

// MARK: - Offscreen rendering

func renderPNG(pixels: Int, to url: URL, draw: (CGFloat) -> Void) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Could not create bitmap for \(pixels)px")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    draw(CGFloat(pixels))
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed for \(pixels)px")
    }
    try! data.write(to: url)
    print("  \(url.lastPathComponent)  (\(pixels)×\(pixels))")
}

func renderWidePNG(width: Int, height: Int, to url: URL, draw: (NSRect) -> Void) {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: rep) else {
        fatalError("Could not create bitmap \(width)×\(height)")
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    draw(NSRect(x: 0, y: 0, width: width, height: height))
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encode failed")
    }
    try! data.write(to: url)
    print("  \(url.lastPathComponent)  (\(width)×\(height))")
}

// MARK: - Banner

func drawBanner(in bounds: NSRect) {
    NSGradient(starting: inkNavy, ending: color(0x142B52))?.draw(in: bounds, angle: 75)

    // Icon artwork, drawn oversized into an image first for clean scaling.
    let iconImage = NSImage(size: NSSize(width: 512, height: 512))
    iconImage.lockFocus()
    drawIcon(canvas: 512)
    iconImage.unlockFocus()
    let iconSide: CGFloat = bounds.height * 0.46
    iconImage.draw(in: NSRect(
        x: bounds.width * 0.09,
        y: bounds.midY - iconSide / 2,
        width: iconSide,
        height: iconSide
    ))

    let textX = bounds.width * 0.09 + iconSide + bounds.width * 0.045

    let wordmark = NSAttributedString(
        string: "Custodian",
        attributes: [
            .font: NSFont.systemFont(ofSize: bounds.height * 0.17, weight: .semibold),
            .foregroundColor: NSColor.white,
            .kern: -1.0,
        ]
    )
    wordmark.draw(at: NSPoint(x: textX, y: bounds.midY + bounds.height * 0.015))

    let tagline = NSAttributedString(
        string: "Public records, kept in order.",
        attributes: [
            .font: NSFont.systemFont(ofSize: bounds.height * 0.052, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.70),
        ]
    )
    tagline.draw(at: NSPoint(x: textX + bounds.width * 0.004, y: bounds.midY - bounds.height * 0.07))
}

// MARK: - Palette strip

func drawPalette(in bounds: NSRect) {
    color(0x101418).setFill()
    bounds.fill()

    let swatches: [(String, String, UInt32)] = [
        ("Custodian Blue", "#2F6FED", 0x2F6FED),
        ("Sky Accent", "#4A8CFF", 0x4A8CFF),
        ("Deep Docket", "#16346B", 0x16346B),
        ("Deadline Orange", "#FF9F0A", 0xFF9F0A),
        ("Signal Green", "#30D158", 0x30D158),
        ("Overdue Red", "#FF453A", 0xFF453A),
    ]

    let margin: CGFloat = bounds.width * 0.03
    let gap: CGFloat = bounds.width * 0.015
    let cellWidth = (bounds.width - margin * 2 - gap * CGFloat(swatches.count - 1)) / CGFloat(swatches.count)

    for (index, swatch) in swatches.enumerated() {
        let x = margin + CGFloat(index) * (cellWidth + gap)
        let swatchRect = NSRect(x: x, y: bounds.height * 0.32, width: cellWidth, height: bounds.height * 0.48)
        let path = NSBezierPath(roundedRect: swatchRect, xRadius: 16, yRadius: 16)
        color(swatch.2).setFill()
        path.fill()

        let name = NSAttributedString(string: swatch.0, attributes: [
            .font: NSFont.systemFont(ofSize: bounds.height * 0.055, weight: .medium),
            .foregroundColor: NSColor.white,
        ])
        name.draw(at: NSPoint(x: x + 4, y: bounds.height * 0.19))

        let hex = NSAttributedString(string: swatch.1, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: bounds.height * 0.05, weight: .regular),
            .foregroundColor: NSColor.white.withAlphaComponent(0.55),
        ])
        hex.draw(at: NSPoint(x: x + 4, y: bounds.height * 0.10))
    }
}

// MARK: - Main

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
let brandingDir = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let iconDir = brandingDir.appending(path: "AppIcon")
try? FileManager.default.createDirectory(at: iconDir, withIntermediateDirectories: true)

print("Rendering app icon…")
for pixels in [16, 32, 64, 128, 256, 512, 1024, 2048] {
    renderPNG(pixels: pixels, to: iconDir.appending(path: "icon_\(pixels).png"), draw: drawIcon(canvas:))
}

print("Rendering promotional assets…")
renderWidePNG(width: 1800, height: 1000, to: brandingDir.appending(path: "banner.png"), draw: drawBanner(in:))
renderWidePNG(width: 1560, height: 360, to: brandingDir.appending(path: "palette.png"), draw: drawPalette(in:))

print("Done.")
