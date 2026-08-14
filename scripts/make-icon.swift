#!/usr/bin/env swift
// Regenerates the Switcher app icon. Renders a rounded gradient tile with the
// "AЯ" layout-switch mark into a macOS .iconset, ready for `iconutil`.
//
// Usage: swift scripts/make-icon.swift <output.iconset>
//        iconutil -c icns <output.iconset> -o Packaging/AppIcon.icns

import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write("usage: make-icon.swift <output.iconset>\n".data(using: .utf8)!)
    exit(2)
}
let outputDir = URL(fileURLWithPath: arguments[1], isDirectory: true)

// (filename, pixels)
let variants: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

func srgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [r, g, b, a])!
}

func render(pixels: Int) -> Data {
    let px = CGFloat(pixels)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil,
        width: pixels,
        height: pixels,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    // Rounded tile inset slightly so the corners read at small sizes.
    let inset = px * 0.045
    let tile = CGRect(x: inset, y: inset, width: px - inset * 2, height: px - inset * 2)
    let corner = tile.width * 0.2237
    let path = CGPath(roundedRect: tile, cornerWidth: corner, cornerHeight: corner, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let gradient = CGGradient(
        colorsSpace: space,
        colors: [srgb(0.18, 0.42, 1.0), srgb(0.42, 0.28, 0.98)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: px),
        end: CGPoint(x: px, y: 0),
        options: []
    )
    ctx.restoreGState()

    // White "AЯ" mark.
    let font = NSFont.systemFont(ofSize: px * 0.40, weight: .bold)
    let mark = NSAttributedString(string: "AЯ", attributes: [
        .font: font,
        .foregroundColor: NSColor.white,
    ])
    let size = mark.size()
    let markRect = CGRect(
        x: (px - size.width) / 2,
        y: (px - size.height) / 2,
        width: size.width,
        height: size.height
    )

    let nsContext = NSGraphicsContext(cgContext: ctx, flipped: false)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsContext
    mark.draw(in: markRect)
    NSGraphicsContext.restoreGraphicsState()

    let image = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: image)
    return rep.representation(using: .png, properties: [:])!
}

try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
for (name, pixels) in variants {
    let data = render(pixels: pixels)
    try data.write(to: outputDir.appendingPathComponent(name))
    print("wrote \(name) (\(pixels)px)")
}
