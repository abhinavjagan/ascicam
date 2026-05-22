import SwiftUI

struct PresetCarousel: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Spacer(minLength: 18)
                    ForEach(Preset.defaults) { preset in
                        PresetChip(preset: preset)
                            .id(preset.id)
                            .onTapGesture {
                                let generator = UISelectionFeedbackGenerator()
                                generator.selectionChanged()
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                    appState.activePresetID = preset.id
                                }
                                proxy.scrollTo(preset.id, anchor: .center)
                            }
                    }
                    Spacer(minLength: 18)
                }
                .padding(.vertical, 6)
            }
            .onAppear { proxy.scrollTo(appState.activePresetID, anchor: .center) }
            .onChange(of: appState.activePresetID) { _, newID in
                withAnimation { proxy.scrollTo(newID, anchor: .center) }
            }
        }
    }
}

private struct PresetChip: View {
    @EnvironmentObject private var appState: AppState
    let preset: Preset

    private var isSelected: Bool { appState.activePresetID == preset.id }
    private var tint: Color { preset.foreground.swiftUIColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(preset.name.uppercased())
                .font(.system(size: 11, weight: .heavy, design: .monospaced))
                .tracking(1.5)
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(glyphPeek)
                .font(.system(size: 13, weight: .regular, design: .monospaced))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(width: 132, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? tint.opacity(0.20) : Color.white.opacity(0.06))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? tint : .white.opacity(0.10), lineWidth: 1)
        )
        .scaleEffect(isSelected ? 1.03 : 1.0)
        .accessibilityLabel("\(preset.name). \(preset.summary)")
    }

    private var glyphPeek: String {
        let chars = preset.charSet.characters
        guard chars.count > 1 else { return chars.map(String.init).joined() }
        // Pick 10 chars spaced across the back half of the ramp (the denser
        // glyphs), like the reference's `glyphs.suffix(...)` preview.
        let count = min(10, chars.count)
        let start = max(0, chars.count - count)
        return String(chars[start..<chars.count])
    }
}
