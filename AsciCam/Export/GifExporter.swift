import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum GifExporter {

    enum ExportError: Error, Sendable {
        case readFailed
        case writeFailed
    }

    /// Converts an MP4/MOV asset to an animated GIF at the requested frame rate.
    /// Frames are extracted via AVAssetImageGenerator and encoded via ImageIO.
    /// Capped at 6 seconds and 480px on the long edge to keep file size sensible.
    static func convertMP4ToGIF(source: URL, width: Int, height: Int, frameRate: Int) async throws -> URL {
        let asset = AVURLAsset(url: source)
        let duration = try await asset.load(.duration)
        let totalSeconds = min(6.0, CMTimeGetSeconds(duration))
        let cappedFps = min(15, max(8, frameRate))
        let frameCount = max(1, Int(totalSeconds * Double(cappedFps)))

        let longEdge = max(width, height)
        let scale: CGFloat = longEdge > 480 ? CGFloat(480) / CGFloat(longEdge) : 1.0
        let outW = max(2, Int(CGFloat(width)  * scale))
        let outH = max(2, Int(CGFloat(height) * scale))

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter  = .zero
        generator.maximumSize = CGSize(width: outW, height: outH)

        var images: [CGImage] = []
        for i in 0..<frameCount {
            let t = CMTime(seconds: totalSeconds * Double(i) / Double(frameCount), preferredTimescale: 600)
            do {
                let (image, _) = try await generator.image(at: t)
                images.append(image)
            } catch {
                continue
            }
        }

        let outURL = source.deletingPathExtension().appendingPathExtension("gif")
        guard let dest = CGImageDestinationCreateWithURL(
            outURL as CFURL,
            UTType.gif.identifier as CFString,
            images.count,
            nil
        ) else { throw ExportError.writeFailed }

        let fileProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 0
            ]
        ]
        CGImageDestinationSetProperties(dest, fileProps as CFDictionary)

        let delay = 1.0 / Double(cappedFps)
        let frameProps: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: delay,
                kCGImagePropertyGIFUnclampedDelayTime: delay
            ]
        ]
        for image in images {
            CGImageDestinationAddImage(dest, image, frameProps as CFDictionary)
        }

        if !CGImageDestinationFinalize(dest) {
            throw ExportError.writeFailed
        }
        return outURL
    }
}
