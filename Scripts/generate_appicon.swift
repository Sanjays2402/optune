#!/usr/bin/env swift
// scripts/generate_appicon.swift
// Draws the Optune app icon: a white mouse with an orange wheel on graphite, inset on
// Apple's icon grid, in the ten files of an .iconset.

import AppKit
import CoreGraphics

let sizes: [(name: String, px: Int)] = [
    ("icon_16x16.png",       16),
    ("icon_16x16@2x.png",    32),
    ("icon_32x32.png",       32),
    ("icon_32x32@2x.png",    64),
    ("icon_128x128.png",    128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png",    256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png",    512),
    ("icon_512x512@2x.png", 1024),
]

let outputDir = URL(fileURLWithPath: "Resources/AppIcon.iconset")
try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func renderIcon(size px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    let s = CGFloat(px) / 1024
    func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x * s, y: y * s, width: w * s, height: h * s), cornerWidth: r * s, cornerHeight: r * s, transform: nil)
    }
    func gradient(_ path: CGPath, _ top: UInt32, _ bottom: UInt32) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let colors = [rgb(top), rgb(bottom)] as CFArray
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors, locations: nil)!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: path.boundingBox.maxY), end: CGPoint(x: 0, y: path.boundingBox.minY), options: [])
        ctx.restoreGState()
    }

    // Tile: 824 of 1024, as the system's own icons.
    gradient(box(100, 100, 824, 824, 186), 0x34373E, 0x17181B)
    // Mouse (original artwork, not an SF Symbol).
    let body = box(352, 252, 320, 520, 160)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18 * s), blur: 40 * s, color: rgb(0x000000, 0.45))
    ctx.addPath(body)
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()
    gradient(body, 0xFFFFFF, 0xDFE1E6)
    // Wheel.
    ctx.addPath(box(484, 560, 56, 126, 28))
    ctx.setFillColor(rgb(0xFF6B33))
    ctx.fillPath()
    return rep
}

for entry in sizes {
    let img = renderIcon(size: entry.px)
    let url = outputDir.appendingPathComponent(entry.name)
    try img.representation(using: .png, properties: [:])!.write(to: url)
    print("wrote \(entry.name) (\(entry.px)px)")
}

print("Run: iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns")
