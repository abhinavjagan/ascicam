import CoreGraphics
import Foundation
import SwiftUI

enum CaptureMode: String, CaseIterable, Hashable, Sendable {
    case photo
    case video
}

enum StillFormat: String, CaseIterable, Identifiable, Hashable, Sendable {
    case png
    case jpeg
    case txt
    case svg

    var id: String { rawValue }
    var label: String {
        switch self {
        case .png:  return "PNG"
        case .jpeg: return "JPEG"
        case .txt:  return "TXT"
        case .svg:  return "SVG"
        }
    }
    var fileExtension: String {
        switch self {
        case .png:  return "png"
        case .jpeg: return "jpg"
        case .txt:  return "txt"
        case .svg:  return "svg"
        }
    }
}

enum VideoFormat: String, CaseIterable, Identifiable, Hashable, Sendable {
    case mp4
    case mov
    case gif

    var id: String { rawValue }
    var label: String {
        switch self {
        case .mp4: return "MP4 / H.264"
        case .mov: return "MOV / HEVC"
        case .gif: return "GIF"
        }
    }
    var fileExtension: String { rawValue }
}

enum AspectRatio: String, CaseIterable, Identifiable, Hashable, Sendable {
    case portrait9x16
    case square1x1
    case portrait4x5
    case landscape4x3
    case landscape16x9

    var id: String { rawValue }
    var label: String {
        switch self {
        case .portrait9x16:  return "9:16"
        case .square1x1:     return "1:1"
        case .portrait4x5:   return "4:5"
        case .landscape4x3:  return "4:3"
        case .landscape16x9: return "16:9"
        }
    }
    var widthOverHeight: CGFloat {
        switch self {
        case .portrait9x16:  return 9.0  / 16.0
        case .square1x1:     return 1.0
        case .portrait4x5:   return 4.0  / 5.0
        case .landscape4x3:  return 4.0  / 3.0
        case .landscape16x9: return 16.0 / 9.0
        }
    }
}

enum ResolutionTier: String, CaseIterable, Identifiable, Hashable, Sendable {
    case hd720
    case hd1080
    case uhd4k

    var id: String { rawValue }
    var label: String {
        switch self {
        case .hd720:  return "720p"
        case .hd1080: return "1080p"
        case .uhd4k:  return "4K"
        }
    }

    /// Long-edge pixel count.
    var longEdgePixels: Int {
        switch self {
        case .hd720:  return 1280
        case .hd1080: return 1920
        case .uhd4k:  return 3840
        }
    }
}

enum FrameRate: Int, CaseIterable, Identifiable, Hashable, Sendable {
    case fps24 = 24
    case fps30 = 30
    case fps60 = 60

    var id: Int { rawValue }
    var label: String { "\(rawValue) fps" }
}

struct CapturedAsset: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable { case photo, video }
    let id: UUID
    let url: URL
    let kind: Kind
    let createdAt: Date
    let presetName: String
    let format: String
}
