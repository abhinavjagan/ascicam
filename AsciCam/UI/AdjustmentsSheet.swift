import SwiftUI

struct AdjustmentsSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(header: header("Render density")) {
                    SliderRow(
                        title: "Glyph density",
                        value: $appState.density,
                        range: 0.5...2.5,
                        step: 0.05,
                        formatted: { String(format: "%.2f×", $0) }
                    )
                    .listRowBackground(Color.asciSurface)
                }

                Section(header: header("Tone")) {
                    SliderRow(
                        title: "Contrast",
                        value: $appState.contrast,
                        range: 0.5...2.0,
                        step: 0.01,
                        formatted: { String(format: "%.2f", $0) }
                    )
                    SliderRow(
                        title: "Brightness",
                        value: $appState.brightness,
                        range: -0.5...0.5,
                        step: 0.01,
                        formatted: { String(format: "%+.2f", $0) }
                    )
                    SliderRow(
                        title: "Gamma",
                        value: $appState.gamma,
                        range: 0.45...1.8,
                        step: 0.01,
                        formatted: { String(format: "%.2f", $0) }
                    )
                }
                .listRowBackground(Color.asciSurface)

                Section(header: header("Texture")) {
                    SliderRow(
                        title: "Grain",
                        value: $appState.grain,
                        range: 0...0.35,
                        step: 0.01,
                        formatted: { String(format: "%.2f", $0) }
                    )
                    SliderRow(
                        title: "Edge dither",
                        value: $appState.edgeStrength,
                        range: 0...0.65,
                        step: 0.01,
                        formatted: { String(format: "%.2f", $0) }
                    )
                    Toggle(isOn: $appState.invert) {
                        Text("INVERT LUMINANCE")
                            .font(.system(.caption, design: .monospaced).weight(.bold))
                            .tracking(1.5)
                            .foregroundStyle(.white)
                    }
                    .tint(.white)
                }
                .listRowBackground(Color.asciSurface)

                Section(header: header("Palette")) {
                    Toggle(isOn: $appState.customPalette) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CUSTOM PALETTE")
                                .font(.system(.caption, design: .monospaced).weight(.bold))
                                .tracking(1.5)
                                .foregroundStyle(.white)
                            Text("Override the preset's foreground / background / accent.")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    .tint(.white)

                    if appState.customPalette {
                        ColorPickerRow(label: "Foreground", color: $appState.customForeground)
                        ColorPickerRow(label: "Background", color: $appState.customBackground)
                        ColorPickerRow(label: "Accent",     color: $appState.customAccent)

                        Button {
                            appState.adoptPresetColors()
                        } label: {
                            HStack {
                                Image(systemName: "eyedropper.halffull")
                                Text("MATCH PRESET COLORS")
                                    .font(.system(.caption, design: .monospaced).weight(.bold))
                                    .tracking(1.5)
                            }
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.white)
                    } else {
                        PresetPaletteSwatches(preset: appState.activePreset)
                    }

                    SliderRow(
                        title: "Source color mix",
                        value: $appState.sourceColorMix,
                        range: 0...1,
                        step: 0.01,
                        formatted: { String(format: "%.2f", $0) }
                    )
                }
                .listRowBackground(Color.asciSurface)

                Section(header: header("Preview")) {
                    Toggle(isOn: $appState.fullscreenPreview) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("FULL-SCREEN PREVIEW")
                                .font(.system(.caption, design: .monospaced).weight(.bold))
                                .tracking(1.5)
                                .foregroundStyle(.white)
                            Text("Fill the entire screen with live ASCII. Capture still uses the configured aspect ratio.")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    .tint(.white)
                }
                .listRowBackground(Color.asciSurface)

                Section {
                    Button(role: .destructive) {
                        appState.resetAdjustments()
                    } label: {
                        HStack {
                            Image(systemName: "arrow.uturn.backward")
                            Text("RESET TO DEFAULTS")
                                .font(.system(.body, design: .monospaced).weight(.semibold))
                                .tracking(1.2)
                        }
                    }
                }
                .listRowBackground(Color.asciSurface)
            }
            .scrollContentBackground(.hidden)
            .background(Color.asciSurface)
            .navigationTitle("Adjustments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func header(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .monospaced).weight(.bold))
            .tracking(1.5)
            .foregroundStyle(.white.opacity(0.55))
    }
}

private struct ColorPickerRow: View {
    let label: String
    @Binding var color: Color

    var body: some View {
        HStack(spacing: 12) {
            Text(label.uppercased())
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.white)
                .frame(width: 110, alignment: .leading)
            RoundedRectangle(cornerRadius: 6)
                .fill(color)
                .frame(width: 28, height: 28)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(.white.opacity(0.25), lineWidth: 1)
                )
            Spacer()
            ColorPicker("", selection: $color, supportsOpacity: false)
                .labelsHidden()
        }
        .padding(.vertical, 2)
    }
}

private struct PresetPaletteSwatches: View {
    let preset: Preset

    var body: some View {
        HStack(spacing: 10) {
            Swatch(color: preset.foreground.swiftUIColor, label: "FG")
            Swatch(color: preset.background.swiftUIColor, label: "BG")
            Swatch(color: preset.accent.swiftUIColor,     label: "AX")
            Spacer()
            Text("PRESET DEFINED")
                .font(.system(.caption2, design: .monospaced).weight(.bold))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(.vertical, 2)
    }

    private struct Swatch: View {
        let color: Color
        let label: String

        var body: some View {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(color)
                    .frame(width: 32, height: 32)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(.white.opacity(0.2), lineWidth: 1)
                    )
                Text(label)
                    .font(.system(size: 9, weight: .heavy, design: .monospaced))
                    .tracking(1)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
    }
}

private struct SliderRow: View {
    let title: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    let step: Float
    let formatted: (Float) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text(formatted(value))
                    .font(.system(.body, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
                    .monospacedDigit()
            }
            Slider(value: $value, in: range, step: step)
                .tint(.white)
        }
        .padding(.vertical, 2)
    }
}
