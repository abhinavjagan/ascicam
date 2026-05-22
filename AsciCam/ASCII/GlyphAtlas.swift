import CoreGraphics
import CoreText
import Foundation
import Metal

/// Renders an ASCII character ramp into a single `MTLTexture` atlas. The atlas
/// is a grid of cells (one glyph per cell, single-channel alpha mask). The
/// shader samples the cell that corresponds to a luminance bucket.
final class GlyphAtlas {

    let texture: MTLTexture
    let glyphCount: Int
    let atlasCols: Int
    let atlasRows: Int
    let cellSizePixels: Int

    private init(
        texture: MTLTexture,
        glyphCount: Int,
        atlasCols: Int,
        atlasRows: Int,
        cellSizePixels: Int
    ) {
        self.texture = texture
        self.glyphCount = glyphCount
        self.atlasCols = atlasCols
        self.atlasRows = atlasRows
        self.cellSizePixels = cellSizePixels
    }

    static func make(device: MTLDevice, charSet: CharSet, cellSize: Int = 32) -> GlyphAtlas? {
        let glyphs = charSet.characters
        let count = glyphs.count
        guard count > 0 else { return nil }
        let cols = min(16, max(1, count))
        let rows = Int(ceil(Double(count) / Double(cols)))
        let width = cols * cellSize
        let height = rows * cellSize

        let bytesPerRow = width
        guard let data = malloc(width * height) else { return nil }
        defer { free(data) }
        memset(data, 0, width * height)

        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: data,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else { return nil }

        // CoreGraphics defaults to origin in lower-left; we render top-down by flipping the y axis.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)

        ctx.setShouldAntialias(true)
        ctx.setShouldSmoothFonts(true)
        ctx.setAllowsFontSmoothing(true)
        ctx.setFillColor(gray: 1, alpha: 1)

        let cellF = CGFloat(cellSize)
        // 90% of cell so visually full ramp fits.
        let nominalSize = cellF * 0.90
        let baseFont = CTFontCreateWithName("Menlo-Bold" as CFString, nominalSize, nil)

        for (i, char) in glyphs.enumerated() {
            let col = i % cols
            let row = i / cols
            let originX = CGFloat(col) * cellF
            let originY = CGFloat(row) * cellF
            let str = String(char)
            let line = makeCTLineWithCascade(str: str, baseFont: baseFont)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            // Center horizontally + vertically in the cell.
            let drawX = originX + (cellF - bounds.width) / 2 - bounds.minX
            let drawY = originY + (cellF - bounds.height) / 2 - bounds.minY
            ctx.textPosition = CGPoint(x: drawX, y: drawY)
            CTLineDraw(line, ctx)
        }

        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .r8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = .shaderRead
        desc.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: desc) else { return nil }
        let region = MTLRegionMake2D(0, 0, width, height)
        texture.replace(region: region, mipmapLevel: 0, withBytes: data, bytesPerRow: bytesPerRow)

        return GlyphAtlas(
            texture: texture,
            glyphCount: count,
            atlasCols: cols,
            atlasRows: rows,
            cellSizePixels: cellSize
        )
    }

    /// Creates a CTLine for the given string using a font cascade list so that
    /// glyphs missing from Menlo (e.g. katakana, math operators, braille) fall
    /// back to a font that has them.
    private static func makeCTLineWithCascade(str: String, baseFont: CTFont) -> CTLine {
        let cascadeNames = ["AppleSymbols", "ArialUnicodeMS", "STIXTwoMath-Regular", "HiraginoSans-W3", "PingFangSC-Regular"]
        let cascadeDescriptors: [CTFontDescriptor] = cascadeNames.map {
            CTFontDescriptorCreateWithNameAndSize($0 as CFString, 0)
        }
        let attrs: [CFString: Any] = [
            kCTFontCascadeListAttribute: cascadeDescriptors as CFArray
        ]
        let baseDescriptor = CTFontCopyFontDescriptor(baseFont)
        let mergedDescriptor = CTFontDescriptorCreateCopyWithAttributes(baseDescriptor, attrs as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(mergedDescriptor, CTFontGetSize(baseFont), nil)
        let attributed: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorFromContextAttributeName: kCFBooleanTrue as Any
        ]
        let attributedString = CFAttributedStringCreate(nil, str as CFString, attributed as CFDictionary)!
        return CTLineCreateWithAttributedString(attributedString)
    }
}
