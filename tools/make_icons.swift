#!/usr/bin/env swift
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

func componentBlend(_ c1: CGColor, _ c2: CGColor, _ t: CGFloat) -> CGColor {
    let a = c1.components ?? [0, 0, 0, 1]
    let b = c2.components ?? [0, 0, 0, 1]
    return CGColor(
        srgbRed: lerp(b[0], a[0], t),
        green:   lerp(b[1], a[1], t),
        blue:    lerp(b[2], a[2], t),
        alpha:   lerp(b[3], a[3], t)
    )
}

@discardableResult
func renderIcon(size: Int, mode: String, output: URL) -> Bool {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    // App Store Connect rejects 1024×1024 marketing icons that contain
    // an alpha channel. We ask Core Graphics for an opaque (RGBX, big-endian)
    // bitmap, which it treats as fully opaque end-to-end and which serializes
    // to PNG without an alpha channel.
    let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue
        | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else { return false }

    let rect = CGRect(x: 0, y: 0, width: size, height: size)

    switch mode {
    case "tinted":
        ctx.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        ctx.fill(rect)
    case "dark":
        ctx.setFillColor(CGColor(srgbRed: 0.05, green: 0.04, blue: 0.04, alpha: 1))
        ctx.fill(rect)
    default:
        let bgColors: [CGColor] = [
            CGColor(srgbRed: 0.10, green: 0.08, blue: 0.07, alpha: 1),
            CGColor(srgbRed: 0.02, green: 0.02, blue: 0.03, alpha: 1)
        ]
        let gradient = CGGradient(colorsSpace: colorSpace, colors: bgColors as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: CGFloat(size)),
            end: CGPoint(x: CGFloat(size), y: 0),
            options: []
        )
    }

    let ramp = " .:-=+*#%@"
    let chars = Array(ramp)
    let charCount = chars.count
    let gridCount = 12
    let cell = CGFloat(size) / CGFloat(gridCount)
    let fontSize = cell * 0.95
    let fontName = "Menlo-Bold" as CFString
    let font = CTFontCreateWithName(fontName, fontSize, nil)
    let center = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
    let maxRadius = CGFloat(size) * 0.42

    let coreColor: CGColor
    let edgeColor: CGColor
    switch mode {
    case "tinted":
        coreColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        edgeColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.4)
    case "dark":
        coreColor = CGColor(srgbRed: 1.0, green: 0.55, blue: 0.18, alpha: 1)
        edgeColor = CGColor(srgbRed: 0.95, green: 0.40, blue: 0.10, alpha: 0.85)
    default:
        coreColor = CGColor(srgbRed: 1.0, green: 0.60, blue: 0.22, alpha: 1)
        edgeColor = CGColor(srgbRed: 0.85, green: 0.32, blue: 0.10, alpha: 0.95)
    }

    for row in 0..<gridCount {
        for col in 0..<gridCount {
            let px = (CGFloat(col) + 0.5) * cell
            let py = (CGFloat(row) + 0.5) * cell
            let dx = px - center.x
            let dy = py - center.y
            let dist = sqrt(dx * dx + dy * dy)
            let raw = 1 - dist / maxRadius
            let t: CGFloat = min(max(raw, 0), 1)
            if t <= 0.01 { continue }
            let scaledIndex = Int(t * CGFloat(charCount - 1))
            let idx = min(max(scaledIndex, 0), charCount - 1)
            let ch = String(chars[idx])
            let color = componentBlend(coreColor, edgeColor, t)

            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorAttributeName: color
            ]
            let attr = CFAttributedStringCreate(nil, ch as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(attr)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            let drawX = px - bounds.midX
            let drawY = py - bounds.midY
            ctx.textPosition = CGPoint(x: drawX, y: drawY)
            CTLineDraw(line, ctx)
        }
    }

    guard let image = ctx.makeImage() else { return false }
    guard let dest = CGImageDestinationCreateWithURL(
        output as CFURL,
        UTType.png.identifier as CFString,
        1, nil
    ) else { return false }
    CGImageDestinationAddImage(dest, image, nil)
    return CGImageDestinationFinalize(dest)
}

let projectRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assets = projectRoot.appendingPathComponent("AsciCam/Resources/Assets.xcassets/AppIcon.appiconset")

let variants = [
    ("AppIcon-1024.png", "light"),
    ("AppIcon-1024-Dark.png", "dark"),
    ("AppIcon-1024-Tinted.png", "tinted")
]

for (name, mode) in variants {
    let url = assets.appendingPathComponent(name)
    if renderIcon(size: 1024, mode: mode, output: url) {
        print("wrote \(url.path)")
    } else {
        print("failed to write \(url.path)")
    }
}
