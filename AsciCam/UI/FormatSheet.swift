import SwiftUI

struct FormatSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                modeSection
                aspectSection
                if appState.captureMode == .photo {
                    photoFormatSection
                } else {
                    videoFormatSection
                    frameRateSection
                }
                resolutionSection
            }
            .scrollContentBackground(.hidden)
            .background(Color.asciSurface)
            .navigationTitle("Capture Format")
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

    private var modeSection: some View {
        Section(header: sectionHeader("Mode")) {
            Picker("Capture Mode", selection: $appState.captureMode) {
                Text("Photo").tag(CaptureMode.photo)
                Text("Video").tag(CaptureMode.video)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.asciSurface)
        }
    }

    private var aspectSection: some View {
        Section(header: sectionHeader("Aspect Ratio")) {
            Picker("Aspect", selection: $appState.aspectRatio) {
                ForEach(AspectRatio.allCases) { ratio in
                    Text(ratio.label).tag(ratio)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.asciSurface)
        }
    }

    private var photoFormatSection: some View {
        Section(header: sectionHeader("Photo Format")) {
            ForEach(StillFormat.allCases) { f in
                FormatRow(label: f.label, sublabel: photoSubLabel(for: f), selected: appState.stillFormat == f) {
                    appState.stillFormat = f
                }
            }
            .listRowBackground(Color.asciSurface)
        }
    }

    private var videoFormatSection: some View {
        Section(header: sectionHeader("Video Format")) {
            ForEach(VideoFormat.allCases) { f in
                FormatRow(label: f.label, sublabel: videoSubLabel(for: f), selected: appState.videoFormat == f) {
                    appState.videoFormat = f
                }
            }
            .listRowBackground(Color.asciSurface)
        }
    }

    private var frameRateSection: some View {
        Section(header: sectionHeader("Frame Rate")) {
            Picker("FPS", selection: $appState.frameRate) {
                ForEach(FrameRate.allCases) { f in
                    Text(f.label).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.asciSurface)
        }
    }

    private var resolutionSection: some View {
        Section(header: sectionHeader("Resolution")) {
            Picker("Resolution", selection: $appState.resolutionTier) {
                ForEach(ResolutionTier.allCases) { r in
                    Text(r.label).tag(r)
                }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.asciSurface)
            Text(resolutionDescription)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .listRowBackground(Color.asciSurface)
        }
    }

    private var resolutionDescription: String {
        let long = appState.resolutionTier.longEdgePixels
        let aspect = appState.aspectRatio.widthOverHeight
        let w: Int
        let h: Int
        if aspect >= 1 { w = long; h = Int(round(CGFloat(long) / aspect)) }
        else           { h = long; w = Int(round(CGFloat(long) * aspect)) }
        return "Output: \(w) × \(h) px"
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .monospaced).weight(.bold))
            .tracking(1.5)
            .foregroundStyle(.white.opacity(0.55))
    }

    private func photoSubLabel(for format: StillFormat) -> String {
        switch format {
        case .png:  return "Lossless raster"
        case .jpeg: return "Smaller raster, easy to share"
        case .txt:  return "Pure text art (tiny)"
        case .svg:  return "Vector, scales to any size"
        }
    }

    private func videoSubLabel(for format: VideoFormat) -> String {
        switch format {
        case .mp4: return "H.264, broadest playback support"
        case .mov: return "HEVC, smaller files (newer devices)"
        case .gif: return "Animated, capped to 6s · 480p"
        }
    }
}

private struct FormatRow: View {
    let label: String
    let sublabel: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.white)
                    Text(sublabel)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.white)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
