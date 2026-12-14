#!/usr/bin/env swift
import AppKit

// Draws the Quiescence icon: a white moon-and-zzz on the brand-blue plate.
// The plate is the Jorvik brand plate — full bleed, corner radius 0.22,
// #0D5294 → #00356B vertical gradient — drawn the same way as every other
// Jorvik icon. The glyph keeps to the brand: cool white on blue.
// CG coordinate origin: bottom-left.

func drawIcon(ctx: CGContext, s: CGFloat) {
    let cs = CGColorSpaceCreateDeviceRGB()

    // ── 1. Background: brand blue gradient, full bleed ──────────────────────
    let bgRadius = s * 0.22
    let bgPath = CGPath(roundedRect: CGRect(x: 0, y: 0, width: s, height: s),
                        cornerWidth: bgRadius, cornerHeight: bgRadius, transform: nil)
    ctx.saveGState()
    ctx.addPath(bgPath)
    ctx.clip()
    let bgGrad = CGGradient(
        colorsSpace: cs,
        colors: [CGColor(red: 0.05, green: 0.32, blue: 0.58, alpha: 1),   // #0D5294
                 CGColor(red: 0.00, green: 0.20, blue: 0.42, alpha: 1)] as CFArray,  // #00356B
        locations: [0, 1])!
    ctx.drawLinearGradient(bgGrad,
                           start: CGPoint(x: s / 2, y: s),
                           end:   CGPoint(x: s / 2, y: 0),
                           options: [])
    ctx.restoreGState()

    // ── 2. Glyph: moon.zzz.fill, cool white, centred with air around it ────
    // Drawn as the SF Symbol rather than hand paths: the menu-bar icon and the
    // app icon then come from the same shape, and small sizes stay crisp.
    let config = NSImage.SymbolConfiguration(pointSize: s * 0.52, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: [NSColor(white: 1.0, alpha: 0.95)]))
    guard let symbol = NSImage(systemSymbolName: "moon.zzz.fill",
                               accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }

    let symbolSize = symbol.size
    let origin = CGPoint(x: (s - symbolSize.width) / 2, y: (s - symbolSize.height) / 2)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    symbol.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1.0)
    NSGraphicsContext.restoreGraphicsState()
}

func renderIcon(pixels: Int) -> Data? {
    guard let bmp = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false,
        colorSpaceName: NSColorSpaceName.deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    else { return nil }

    guard let ctx = NSGraphicsContext(bitmapImageRep: bmp)?.cgContext else { return nil }
    drawIcon(ctx: ctx, s: CGFloat(pixels))
    return bmp.representation(using: NSBitmapImageRep.FileType.png, properties: [:])
}

// ── Main ─────────────────────────────────────────────────────────────────────
// Writes the iconset PNGs into the directory given as argument (or the current
// directory); `iconutil -c icns` turns them into AppIcon.icns afterwards.
let destDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : FileManager.default.currentDirectoryPath

let sizes: [(String, Int)] = [
    ("icon_16x16.png",      16),
    ("icon_16x16@2x.png",   32),
    ("icon_32x32.png",      32),
    ("icon_32x32@2x.png",   64),
    ("icon_128x128.png",   128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png",   256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png",   512),
    ("icon_512x512@2x.png", 1024),
]

for (filename, pixels) in sizes {
    if let data = renderIcon(pixels: pixels) {
        let url = URL(fileURLWithPath: destDir).appendingPathComponent(filename)
        try! data.write(to: url)
        print("✓  \(filename)  (\(pixels)px)")
    } else {
        print("✗  Failed: \(filename)")
    }
}
print("Done.")
