import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum StillExporter {

    enum ExportError: Error, Sendable {
        case writeFailed
        case unsupportedFormat
    }

    static func write(snapshot: AsciiRenderer.Snapshot, format: StillFormat, to url: URL) throws {
        switch format {
        case .png:
            try writeRaster(image: snapshot.image, url: url, type: .png)
        case .jpeg:
            try writeRaster(image: snapshot.image, url: url, type: .jpeg, quality: 0.92)
        case .txt:
            try writeTxt(snapshot: snapshot, url: url)
        case .svg:
            try writeSvg(snapshot: snapshot, url: url)
        }
    }

    // MARK: PNG / JPEG

    private static func writeRaster(image: CGImage, url: URL, type: UTType, quality: CGFloat = 1.0) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw ExportError.writeFailed
        }
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        if !CGImageDestinationFinalize(dest) {
            throw ExportError.writeFailed
        }
    }

    // MARK: TXT

    private static func writeTxt(snapshot: AsciiRenderer.Snapshot, url: URL) throws {
        var text = ""
        text.reserveCapacity((snapshot.cols + 1) * snapshot.rows)
        let chars = snapshot.charSet.characters
        let count = chars.count
        guard count > 0 else { throw ExportError.writeFailed }
        for j in 0..<snapshot.rows {
            for i in 0..<snapshot.cols {
                let idx = snapshot.glyphIndices[j * snapshot.cols + i]
                let safeIdx = min(max(idx, 0), count - 1)
                text.append(chars[safeIdx])
            }
            text.append("\n")
        }
        try text.data(using: .utf8)?.write(to: url, options: .atomic)
    }

    // MARK: SVG

    private static func writeSvg(snapshot: AsciiRenderer.Snapshot, url: URL) throws {
        let cols = snapshot.cols
        let rows = snapshot.rows
        let chars = snapshot.charSet.characters
        let count = chars.count
        guard count > 0 else { throw ExportError.writeFailed }
        let cellPx: Int = 16
        let width = cols * cellPx
        let height = rows * cellPx
        var svg = ""
        svg.reserveCapacity(cols * rows * 80)
        svg += #"<?xml version="1.0" encoding="UTF-8"?>"#
        svg += "\n"
        svg += #"<svg xmlns="http://www.w3.org/2000/svg" width="\#(width)" height="\#(height)" "#
        svg += #"viewBox="0 0 \#(width) \#(height)" font-family="Menlo, Consolas, monospace" font-weight="bold">"#
        svg += "\n"
        svg += "<rect width=\"100%\" height=\"100%\" fill=\"#000000\"/>"
        svg += "\n"

        for j in 0..<rows {
            for i in 0..<cols {
                let pos = j * cols + i
                let idx = snapshot.glyphIndices[pos]
                let safeIdx = min(max(idx, 0), count - 1)
                let ch = chars[safeIdx]
                guard ch != " " else { continue }
                let escaped = escape(ch)
                let cx = i * cellPx + cellPx / 2
                let cy = j * cellPx + cellPx - 3
                let color = snapshot.cellHexColors[pos]
                svg += #"<text x="\#(cx)" y="\#(cy)" fill="\#(color)" font-size="\#(cellPx)" text-anchor="middle">\#(escaped)</text>"#
                svg += "\n"
            }
        }
        svg += "</svg>\n"
        try svg.data(using: .utf8)?.write(to: url, options: .atomic)
    }

    private static func escape(_ ch: Character) -> String {
        switch ch {
        case "&": return "&amp;"
        case "<": return "&lt;"
        case ">": return "&gt;"
        case "\"": return "&quot;"
        case "'": return "&#39;"
        default:  return String(ch)
        }
    }
}
