import SwiftUI
import UIKit

struct ControlsBar: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var camera: CameraController
    @Binding var showGallery: Bool
    @Binding var showFormatSheet: Bool
    @Binding var showAdjustments: Bool
    var onCaptured: (CapturedAsset) -> Void

    @StateObject private var capture = CaptureCoordinator()
    @StateObject private var recents = RecentsStore.shared

    var body: some View {
        VStack(spacing: 14) {
            ModePill()

            HStack(alignment: .center, spacing: 18) {
                CircleControl(systemName: "arrow.triangle.2.circlepath.camera") {
                    camera.flipCamera()
                }
                .accessibilityLabel("Switch camera")

                GalleryThumbnail(asset: recents.mostRecent)
                    .frame(width: 50, height: 50)
                    .onTapGesture { showGallery = true }

                ShutterButton(
                    isRecording: camera.isRecording,
                    mode: appState.captureMode,
                    tint: appState.activePreset.foreground.swiftUIColor,
                    action: triggerShutter
                )

                FormatBadge(
                    stillFormat: appState.stillFormat,
                    videoFormat: appState.videoFormat,
                    aspectRatio: appState.aspectRatio,
                    resolutionTier: appState.resolutionTier,
                    mode: appState.captureMode
                )
                .frame(width: 50, height: 50)
                .onTapGesture { showFormatSheet = true }

                CircleControl(systemName: "slider.horizontal.3") {
                    showAdjustments = true
                }
                .accessibilityLabel("Adjustments")
            }
        }
    }

    private func triggerShutter() {
        let generator = UIImpactFeedbackGenerator(style: .heavy)
        generator.impactOccurred()

        switch appState.captureMode {
        case .photo:
            Task {
                if let asset = await capture.capturePhoto(
                    renderer: camera.renderer,
                    appState: appState
                ) {
                    await MainActor.run {
                        recents.register(asset)
                        onCaptured(asset)
                    }
                }
            }
        case .video:
            Task {
                if camera.isRecording {
                    if let asset = await capture.stopRecording(camera: camera) {
                        await MainActor.run {
                            recents.register(asset)
                            onCaptured(asset)
                        }
                    }
                } else {
                    await capture.startRecording(camera: camera, appState: appState)
                }
            }
        }
    }
}

private struct ModePill: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        HStack(spacing: 4) {
            ModeButton(title: "PHOTO", mode: .photo)
            ModeButton(title: "VIDEO", mode: .video)
        }
        .padding(4)
        .background(Capsule().fill(.white.opacity(0.10)))
        .overlay(Capsule().stroke(.white.opacity(0.12), lineWidth: 1))
    }
}

private struct ModeButton: View {
    @EnvironmentObject private var appState: AppState
    let title: String
    let mode: CaptureMode

    var body: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                appState.captureMode = mode
            }
        } label: {
            Text(title)
                .font(.system(.caption2, design: .monospaced).weight(.heavy))
                .tracking(1.5)
                .foregroundStyle(appState.captureMode == mode ? .black : .white)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(appState.captureMode == mode ? Color.white : .clear)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct CircleControl: View {
    let systemName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 50, height: 50)
                .background(Circle().fill(.white.opacity(0.08)))
                .overlay(Circle().stroke(.white.opacity(0.16), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct ShutterButton: View {
    let isRecording: Bool
    let mode: CaptureMode
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(isRecording ? Color.red.opacity(0.20) : Color.white.opacity(0.05))
                    .frame(width: 86, height: 86)
                Circle()
                    .stroke(isRecording ? Color.red : tint, lineWidth: 3)
                    .frame(width: 76, height: 76)

                if mode == .photo {
                    Circle()
                        .fill(tint)
                        .frame(width: 60, height: 60)
                } else if isRecording {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.red)
                        .frame(width: 28, height: 28)
                } else {
                    Circle()
                        .fill(.red)
                        .frame(width: 60, height: 60)
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(mode == .photo ? "Capture photo" : (isRecording ? "Stop recording" : "Start recording"))
    }
}

private struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct GalleryThumbnail: View {
    let asset: CapturedAsset?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(.white.opacity(0.06))
            if let asset {
                ThumbnailImage(asset: asset)
                    .aspectRatio(contentMode: .fill)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(.white.opacity(0.18), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct ThumbnailImage: View {
    let asset: CapturedAsset

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable()
            } else {
                Color.clear
            }
        }
        .task(id: asset.id) {
            image = await ThumbnailLoader.shared.thumbnail(for: asset, size: CGSize(width: 200, height: 200))
        }
    }
}

private struct FormatBadge: View {
    let stillFormat: StillFormat
    let videoFormat: VideoFormat
    let aspectRatio: AspectRatio
    let resolutionTier: ResolutionTier
    let mode: CaptureMode

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.white.opacity(0.18), lineWidth: 1)
                )

            VStack(spacing: 2) {
                Text(primaryLabel)
                    .font(.system(size: 11, weight: .heavy, design: .monospaced))
                    .tracking(1)
                Text("\(aspectRatio.label) · \(resolutionTier.label)")
                    .font(.system(size: 8, weight: .semibold, design: .monospaced))
                    .tracking(0.5)
                    .opacity(0.75)
            }
            .foregroundStyle(.white)
        }
    }

    private var primaryLabel: String {
        mode == .photo ? stillFormat.label : videoFormat.label.replacingOccurrences(of: " / ", with: "/")
    }
}
