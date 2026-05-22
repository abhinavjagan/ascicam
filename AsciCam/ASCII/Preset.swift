import Foundation
import SwiftUI
import simd

struct RGBColor: Hashable, Codable, Sendable {
    var r: Float
    var g: Float
    var b: Float
    var a: Float

    init(_ r: Float, _ g: Float, _ b: Float, _ a: Float = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    var simdRGBA: SIMD4<Float> { SIMD4(r, g, b, a) }

    var swiftUIColor: Color {
        Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b), opacity: Double(a))
    }
}

struct FXFlags: OptionSet, Hashable, Sendable, Codable {
    let rawValue: UInt32
    static let scanlines     = FXFlags(rawValue: 1 << 0)
    static let bloom         = FXFlags(rawValue: 1 << 1)
    static let grain         = FXFlags(rawValue: 1 << 2)
    static let chromatic     = FXFlags(rawValue: 1 << 3)
    static let vignette      = FXFlags(rawValue: 1 << 4)
    static let flicker       = FXFlags(rawValue: 1 << 5)
    static let motionTrail   = FXFlags(rawValue: 1 << 6)
    static let invert        = FXFlags(rawValue: 1 << 7)
}

struct Preset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let summary: String
    let charSet: CharSet
    let foreground: RGBColor
    let background: RGBColor
    let accent: RGBColor
    let fxFlags: FXFlags
    let suggestsSourceColor: Bool
    /// Optional default edge-emphasis value. Applied to the live renderer when
    /// the user picks this preset. Defaults to 0 for purely luminance-based
    /// presets.
    let suggestedEdgeStrength: Float

    init(
        id: String,
        name: String,
        summary: String,
        charSet: CharSet,
        foreground: RGBColor,
        background: RGBColor,
        accent: RGBColor,
        fxFlags: FXFlags,
        suggestsSourceColor: Bool,
        suggestedEdgeStrength: Float = 0
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.charSet = charSet
        self.foreground = foreground
        self.background = background
        self.accent = accent
        self.fxFlags = fxFlags
        self.suggestsSourceColor = suggestsSourceColor
        self.suggestedEdgeStrength = suggestedEdgeStrength
    }
}

extension Preset {
    static let phosphor = Preset(
        id: "phosphor",
        name: "Phosphor",
        summary: "Classic CRT green-on-black with soft scanlines.",
        charSet: .classic,
        foreground: RGBColor(0.20, 1.00, 0.45),
        background: RGBColor(0.00, 0.04, 0.00),
        accent:     RGBColor(0.45, 1.00, 0.55),
        fxFlags:    [.scanlines, .bloom, .vignette],
        suggestsSourceColor: false
    )

    static let amberTerm = Preset(
        id: "amber_term",
        name: "Amber Term",
        summary: "Vintage DEC VT100 amber on warm dark.",
        charSet: .classic,
        foreground: RGBColor(1.00, 0.72, 0.16),
        background: RGBColor(0.06, 0.03, 0.02),
        accent:     RGBColor(1.00, 0.84, 0.30),
        fxFlags:    [.scanlines, .vignette],
        suggestsSourceColor: false
    )

    static let rustOxide = Preset(
        id: "rust_oxide",
        name: "Rust Oxide",
        summary: "Oxidized copper palette over math + code glyphs.",
        charSet: .codeSyms,
        foreground: RGBColor(1.00, 0.50, 0.18),
        background: RGBColor(0.08, 0.04, 0.03),
        accent:     RGBColor(0.78, 0.30, 0.10),
        fxFlags:    [.grain, .chromatic, .vignette],
        suggestsSourceColor: false
    )

    static let mathLab = Preset(
        id: "math_lab",
        name: "Math Lab",
        summary: "Integrals and operators on graph-paper blue.",
        charSet: .mathSyms,
        foreground: RGBColor(0.96, 0.97, 1.00),
        background: RGBColor(0.04, 0.07, 0.12),
        accent:     RGBColor(0.40, 0.70, 1.00),
        fxFlags:    [.vignette],
        suggestsSourceColor: false
    )

    static let codeRain = Preset(
        id: "code_rain",
        name: "Code Rain",
        summary: "Katakana glyphs raining in neon green.",
        charSet: .katakanaCode,
        foreground: RGBColor(0.18, 1.00, 0.32),
        background: RGBColor(0.00, 0.02, 0.00),
        accent:     RGBColor(0.60, 1.00, 0.70),
        fxFlags:    [.motionTrail, .bloom, .vignette],
        suggestsSourceColor: false
    )

    static let glitchPunk = Preset(
        id: "glitch_punk",
        name: "Glitch Punk",
        summary: "Magenta + cyan RGB split with datamosh banding.",
        charSet: .codeSyms,
        foreground: RGBColor(1.00, 0.20, 0.70),
        background: RGBColor(0.02, 0.00, 0.04),
        accent:     RGBColor(0.10, 0.90, 1.00),
        fxFlags:    [.chromatic, .flicker, .grain],
        suggestsSourceColor: true
    )

    static let monoPress = Preset(
        id: "mono_press",
        name: "Mono Press",
        summary: "High-contrast black ink on cream paper.",
        charSet: .blockShade,
        foreground: RGBColor(0.05, 0.04, 0.03),
        background: RGBColor(0.97, 0.93, 0.82),
        accent:     RGBColor(0.20, 0.18, 0.15),
        fxFlags:    [.grain],
        suggestsSourceColor: false
    )

    static let brailleDot = Preset(
        id: "braille_dot",
        name: "Braille Dot",
        summary: "Dense braille dots in warm sepia.",
        charSet: .braille,
        foreground: RGBColor(1.00, 0.86, 0.62),
        background: RGBColor(0.05, 0.04, 0.04),
        accent:     RGBColor(0.86, 0.66, 0.40),
        fxFlags:    [.vignette],
        suggestsSourceColor: false
    )

    static let hexDump = Preset(
        id: "hex_dump",
        name: "Hex Dump",
        summary: "Hex characters on monitor green with scanlines.",
        charSet: .hexDump,
        foreground: RGBColor(0.32, 1.00, 0.40),
        background: RGBColor(0.00, 0.03, 0.00),
        accent:     RGBColor(0.60, 1.00, 0.50),
        fxFlags:    [.scanlines, .vignette],
        suggestsSourceColor: false
    )

    static let binaryNoise = Preset(
        id: "binary_noise",
        name: "Binary Noise",
        summary: "1s and 0s, slight flicker, pure monochrome.",
        charSet: .binary,
        foreground: RGBColor(1.00, 1.00, 1.00),
        background: RGBColor(0.00, 0.00, 0.00),
        accent:     RGBColor(0.85, 0.85, 0.85),
        fxFlags:    [.flicker, .grain],
        suggestsSourceColor: false
    )

    /// High-density glyph ramp with edge emphasis turned on by default. This
    /// makes outlines very sharp and gives photographs a "pen drawing" look.
    static let edgeDither = Preset(
        id: "edge_dither",
        name: "Edge Dither",
        summary: "Crisp outlines and dense halftone speckle.",
        charSet: .dense,
        foreground: RGBColor(1.00, 0.88, 0.30),
        background: RGBColor(0.04, 0.03, 0.03),
        accent:     RGBColor(0.95, 0.30, 0.10),
        fxFlags:    [.grain, .vignette],
        suggestsSourceColor: false,
        suggestedEdgeStrength: 0.45
    )

    static let defaults: [Preset] = [
        .phosphor, .amberTerm, .rustOxide, .mathLab, .codeRain,
        .glitchPunk, .monoPress, .brailleDot, .hexDump, .binaryNoise,
        .edgeDither
    ]
}
