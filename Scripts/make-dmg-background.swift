// SPDX-License-Identifier: GPL-3.0-or-later
// Custodian: renders the installer window's background picture at 1x and 2x.
//
//   swift Scripts/make-dmg-background.swift <version> <output-dir>
//
// Writes background.png (660×420) and background@2x.png (1320×840); Scripts/make-dmg.sh joins them into one
// multi-resolution TIFF so Finder picks the sharp one on Retina displays.
//
// Layout contract (points, top-left origin), which must match Scripts/dmg-settings.py:
//   window 660×420, icons 128 pt, Custodian centred at (170, 196), Applications at (490, 196).
//
// The palette is BRAND.md's: an Ink Navy → Deep Docket field, Sky Accent light, white type. The wordmark is
// Baskerville, like the logo kit (Branding/Scripts/render-logo-kit.swift); it ships with macOS and is rendered
// into the picture, so nothing needs the font installed.
import AppKit

let args = CommandLine.arguments
let version = args.count > 1 ? args[1] : "0.0"
let outDir = URL(fileURLWithPath: args.count > 2 ? args[2] : ".")
let W: CGFloat = 660, H: CGFloat = 420
let appCenter = CGPoint(x: 170, y: 196), appsCenter = CGPoint(x: 490, y: 196)

// MARK: - Palette

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
let inkNavy = color(0x0B1F3F), deepDocket = color(0x16346B), custodianBlue = color(0x2F6FED), skyAccent = color(0x4A8CFF)
let paper = color(0xF5F7FA)

// MARK: - Type

func baskerville(_ face: String, _ size: CGFloat) -> NSFont {
    guard let font = NSFont(name: face, size: size) else {
        FileHandle.standardError.write("Missing font \(face); it ships with macOS in /System/Library/Fonts/Supplemental.\n".data(using: .utf8)!)
        exit(1)
    }
    return font
}

/// Draws one line of text centred on `centerX`, its top `top` points below the window's top edge.
func drawText(_ string: String, _ font: NSFont, _ textColor: NSColor, centerX: CGFloat, top: CGFloat, kern: CGFloat = 0) {
    let text = NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: textColor, .kern: kern])
    let size = text.size()
    // Kerning adds trailing space after the last glyph; half of it is taken back so the line stays optically centred.
    text.draw(at: CGPoint(x: centerX - size.width / 2 + kern / 2, y: H - top - size.height))
}

// MARK: - Rendering

func render(scale: CGFloat) -> Data {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else {
        fatalError("Couldn't make a \(scale)x bitmap.")
    }
    // The size in points must be set before the context is made: the context takes its scale from it.
    rep.size = NSSize(width: W, height: H)
    guard let graphics = NSGraphicsContext(bitmapImageRep: rep) else { fatalError("Couldn't draw into a \(scale)x bitmap.") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = graphics
    let ctx = graphics.cgContext

    // Field: Deep Docket at the top falling to Ink Navy, as on the brand's marketing surfaces.
    NSGradient(colors: [deepDocket, inkNavy])?.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: -90)
    // A wide, low glow of Sky Accent behind the two icons, so the eye lands on the stage.
    let stage = CGPoint(x: W / 2, y: H - appCenter.y)
    NSGradient(colors: [skyAccent.withAlphaComponent(0.20), skyAccent.withAlphaComponent(0)])?
        .draw(fromCenter: stage, radius: 0, toCenter: stage, radius: 330, options: [])
    // Fine grain, so the gradients never band on 8-bit displays.
    var rng = SystemRandomNumberGenerator()
    for _ in 0..<Int(W * H * 0.05) {
        color(0xFFFFFF, CGFloat.random(in: 0.006...0.018, using: &rng)).setFill()
        NSRect(x: CGFloat.random(in: 0..<W, using: &rng), y: CGFloat.random(in: 0..<H, using: &rng),
               width: 1 / scale, height: 1 / scale).fill()
    }

    // Wordmark and tagline.
    drawText("Custodian", baskerville("Baskerville-SemiBold", 34), paper, centerX: W / 2, top: 30, kern: -0.3)
    drawText("Public records, kept in order.", baskerville("Baskerville-Italic", 14), paper.withAlphaComponent(0.62),
             centerX: W / 2, top: 74)

    // A soft spotlight under each icon (no strokes, so nothing competes with Finder's own icon drawing).
    for center in [appCenter, appsCenter] {
        let c = CGPoint(x: center.x, y: H - center.y)
        NSGradient(colors: [color(0xFFFFFF, 0.07), color(0xFFFFFF, 0)])?
            .draw(fromCenter: c, radius: 0, toCenter: c, radius: 96, options: [])
    }

    // Label tags. Over a background picture Finder draws icon labels in black, which navy would swallow, so each
    // label sits on a paper-white tag. At 128 pt icons and 13 pt text Finder centres the label 82 pt below the icon.
    for center in [appCenter, appsCenter] {
        let tag = NSRect(x: center.x - 60, y: H - (center.y + 82) - 11, width: 120, height: 22)
        let path = NSBezierPath(roundedRect: tag, xRadius: 11, yRadius: 11)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -1), blur: 6, color: NSColor.black.withAlphaComponent(0.40).cgColor)
        NSGradient(colors: [color(0xFFFFFF), color(0xE6ECF5)])?.draw(in: path, angle: -90)
        ctx.restoreGState()
    }

    // Arrow from Custodian to Applications: a gentle arc in Sky Accent with a matching glow.
    let y = H - appCenter.y
    let x0 = appCenter.x + 92, x1 = appsCenter.x - 92
    let shaft = NSBezierPath()
    shaft.move(to: CGPoint(x: x0, y: y))
    shaft.curve(to: CGPoint(x: x1, y: y), controlPoint1: CGPoint(x: x0 + 40, y: y + 18), controlPoint2: CGPoint(x: x1 - 40, y: y + 18))
    let head = NSBezierPath()
    head.move(to: CGPoint(x: x1 - 11, y: y + 8))
    head.line(to: CGPoint(x: x1, y: y))
    head.line(to: CGPoint(x: x1 - 11, y: y - 6))
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 10, color: skyAccent.withAlphaComponent(0.75).cgColor)
    for path in [shaft, head] {
        path.lineWidth = 2
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color(0x8DB6FF).setStroke()
        path.stroke()
    }
    ctx.restoreGState()

    // Instruction and provenance.
    drawText("Drag Custodian into Applications to install.", baskerville("Baskerville", 15), paper.withAlphaComponent(0.86),
             centerX: W / 2, top: 326)
    drawText("VERSION \(version)  ·  NOTARIZED BY APPLE  ·  YOUR LIBRARY STAYS ON YOUR MAC",
             baskerville("Baskerville", 9.5), paper.withAlphaComponent(0.42), centerX: W / 2, top: 354, kern: 1.6)

    // Hairline top edge in Custodian Blue: a quiet brand accent under Finder's title bar.
    custodianBlue.withAlphaComponent(0.55).setFill()
    NSRect(x: 0, y: H - 1, width: W, height: 1).fill()

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("Couldn't encode a \(scale)x PNG.") }
    return png
}

do {
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    try render(scale: 1).write(to: outDir.appendingPathComponent("background.png"))
    try render(scale: 2).write(to: outDir.appendingPathComponent("background@2x.png"))
    print("wrote \(outDir.path)/background.png and background@2x.png")
} catch {
    FileHandle.standardError.write("Couldn't write the background: \(error.localizedDescription)\n".data(using: .utf8)!)
    exit(1)
}
