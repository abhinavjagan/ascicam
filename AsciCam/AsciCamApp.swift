import SwiftUI
import UIKit

@main
struct AsciCamApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var activePresetID: Preset.ID = Preset.defaults.first!.id
    @Published var captureMode: CaptureMode = .photo
    @Published var stillFormat: StillFormat = .png
    @Published var videoFormat: VideoFormat = .mp4
    @Published var aspectRatio: AspectRatio = .portrait9x16
    @Published var resolutionTier: ResolutionTier = .hd1080
    @Published var frameRate: FrameRate = .fps30
    @Published var density: Float = 1.0
    @Published var brightness: Float = 0.0
    @Published var contrast: Float = 1.0
    @Published var gamma: Float = 1.0
    @Published var grain: Float = 0.0
    @Published var edgeStrength: Float = 0.0
    @Published var invert: Bool = false
    @Published var sourceColorMix: Float = 0.0

    // Custom palette
    @Published var customPalette: Bool = false
    @Published var customForeground: Color = Preset.defaults[0].foreground.swiftUIColor
    @Published var customBackground: Color = Preset.defaults[0].background.swiftUIColor
    @Published var customAccent:     Color = Preset.defaults[0].accent.swiftUIColor

    // Preview chrome
    @Published var fullscreenPreview: Bool = true

    var activePreset: Preset {
        Preset.defaults.first(where: { $0.id == activePresetID }) ?? Preset.defaults[0]
    }

    /// Effective foreground color — preset color unless the user enabled a
    /// custom palette.
    var effectiveForeground: RGBColor {
        customPalette ? customForeground.asRGBColor : activePreset.foreground
    }

    var effectiveBackground: RGBColor {
        customPalette ? customBackground.asRGBColor : activePreset.background
    }

    var effectiveAccent: RGBColor {
        customPalette ? customAccent.asRGBColor : activePreset.accent
    }

    func resetAdjustments() {
        density = 1.0
        brightness = 0.0
        contrast = 1.0
        gamma = 1.0
        grain = 0.0
        edgeStrength = 0.0
        invert = false
        sourceColorMix = 0.0
    }

    /// Snapshots the current preset's colors into the custom palette slots.
    /// Useful as a starting point before the user tweaks the color pickers.
    func adoptPresetColors() {
        customForeground = activePreset.foreground.swiftUIColor
        customBackground = activePreset.background.swiftUIColor
        customAccent     = activePreset.accent.swiftUIColor
    }
}

extension Color {
    /// Converts a SwiftUI Color into the app's linear RGBColor (used to feed
    /// the Metal shader uniforms). Goes through UIColor so it works on both
    /// iOS and Mac Catalyst.
    var asRGBColor: RGBColor {
        let ui = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return RGBColor(Float(r), Float(g), Float(b), Float(a))
    }
}
