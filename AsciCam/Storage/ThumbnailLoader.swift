import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import UIKit

actor ThumbnailLoader {

    static let shared = ThumbnailLoader()

    private var cache: [UUID: UIImage] = [:]
    private let maxCount = 64

    func thumbnail(for asset: CapturedAsset, size: CGSize) async -> UIImage? {
        if let cached = cache[asset.id] { return cached }
        let image: UIImage?
        switch asset.kind {
        case .photo:
            image = await renderImageThumbnail(url: asset.url, size: size)
        case .video:
            image = await renderVideoThumbnail(url: asset.url, size: size)
        }
        if let image {
            cache[asset.id] = image
            if cache.count > maxCount {
                let removeCount = cache.count - maxCount
                for key in cache.keys.prefix(removeCount) { cache.removeValue(forKey: key) }
            }
        }
        return image
    }

    func invalidate(_ asset: CapturedAsset) {
        cache.removeValue(forKey: asset.id)
    }

    // MARK: Helpers

    private func renderImageThumbnail(url: URL, size: CGSize) async -> UIImage? {
        // SVG/TXT have no raster preview, render a stylized placeholder.
        let ext = url.pathExtension.lowercased()
        if ext == "svg" || ext == "txt" {
            return await renderPlaceholderTile(text: ext.uppercased(), size: size)
        }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        // 3x covers the densest iPhone screens; thumbnails are small so the
        // overhead vs 2x devices is negligible.
        let pixelSize = max(size.width, size.height) * 3.0
        let opts: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: pixelSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func renderPlaceholderTile(text: String, size: CGSize) async -> UIImage {
        await Task.detached(priority: .utility) {
            ThumbnailLoader.makePlaceholderTile(text: text, size: size)
        }.value
    }

    nonisolated static func makePlaceholderTile(text: String, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            let bg = UIColor(red: 0.06, green: 0.06, blue: 0.08, alpha: 1)
            bg.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedSystemFont(ofSize: size.width * 0.30, weight: .bold),
                .foregroundColor: UIColor(red: 1.0, green: 0.55, blue: 0.20, alpha: 1)
            ]
            let str = NSAttributedString(string: text, attributes: attrs)
            let bounds = str.size()
            str.draw(at: CGPoint(x: (size.width - bounds.width) / 2, y: (size.height - bounds.height) / 2))
        }
    }

    private func renderVideoThumbnail(url: URL, size: CGSize) async -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = size
        do {
            let (cg, _) = try await generator.image(at: CMTime(seconds: 0.1, preferredTimescale: 600))
            return UIImage(cgImage: cg)
        } catch {
            return nil
        }
    }

}
