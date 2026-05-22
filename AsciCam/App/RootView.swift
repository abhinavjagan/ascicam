import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var camera = CameraController()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var showGallery = false
    @State private var showFormatSheet = false
    @State private var showAdjustments = false
    @State private var lastCapturedAsset: CapturedAsset?

    var body: some View {
        ZStack {
            // Layer 1 — full-bleed live ASCII camera preview.
            CameraView(camera: camera)
                .ignoresSafeArea()

            // Layer 2 — top and bottom legibility scrims.
            ScrimGradients()
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // Layer 3 — corner pills (status badges and preset name).
            CornerPills(camera: camera)
                .padding(.top, 80)
                .padding(.horizontal, 20)
                .allowsHitTesting(false)

            // Layer 4 — UI chrome: brand header, preset carousel, controls bar.
            VStack(spacing: 0) {
                BrandHeader(
                    showSettings: $showSettings,
                    showGallery: $showGallery
                )
                .padding(.horizontal, 18)
                .padding(.top, 8)

                if camera.isRecording {
                    RecordingPill()
                        .padding(.top, 8)
                        .transition(.scale.combined(with: .opacity))
                }

                Spacer(minLength: 0)

                VStack(spacing: 12) {
                    PresetCarousel()
                        .frame(height: 78)

                    ControlsBar(
                        camera: camera,
                        showGallery: $showGallery,
                        showFormatSheet: $showFormatSheet,
                        showAdjustments: $showAdjustments,
                        onCaptured: { asset in
                            lastCapturedAsset = asset
                        }
                    )
                    .padding(.horizontal, 22)
                    .padding(.bottom, 8)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .task {
            applyPresetSuggestions()
            await camera.start()
        }
        .onChange(of: scenePhase) { _, newPhase in
            // Release the camera/microphone when the app is not in the
            // foreground (App Store Review Guideline 2.5.4 — multitasking +
            // battery + privacy). Both calls are idempotent.
            switch newPhase {
            case .active:
                Task { await camera.start() }
            case .background, .inactive:
                camera.stop()
            @unknown default:
                break
            }
        }
        .onChange(of: appState.activePresetID) { _, _ in applyPresetSuggestions() }
        .onChange(of: appState.aspectRatio)    { _, _ in camera.applyOutputConfiguration() }
        .onChange(of: appState.resolutionTier) { _, _ in camera.applyOutputConfiguration() }
        .onChange(of: appState.frameRate)      { _, _ in camera.applyOutputConfiguration() }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .sheet(isPresented: $showGallery) {
            GalleryView()
        }
        .sheet(isPresented: $showFormatSheet) {
            FormatSheet()
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAdjustments) {
            AdjustmentsSheet()
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $lastCapturedAsset) { asset in
            DetailView(asset: asset)
        }
    }

    private func applyPresetSuggestions() {
        let preset = appState.activePreset
        appState.sourceColorMix = preset.suggestsSourceColor ? 0.65 : 0.0
        appState.edgeStrength = preset.suggestedEdgeStrength
        if !appState.customPalette {
            appState.adoptPresetColors()
        }
    }
}

// MARK: - Scrims

/// Subtle top + bottom dark gradients so the floating chrome stays legible
/// against bright camera content. Pure decoration; non-interactive.
private struct ScrimGradients: View {
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(
                colors: [Color.black.opacity(0.55), Color.black.opacity(0.0)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 170)

            Spacer()

            LinearGradient(
                colors: [Color.black.opacity(0.0), Color.black.opacity(0.65)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 280)
        }
    }
}

// MARK: - Corner pills

private struct CornerPills: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var camera: CameraController

    var body: some View {
        VStack {
            HStack {
                StatusPill(systemImage: "camera.viewfinder", text: cameraSideLabel)
                Spacer()
                StatusPill(systemImage: "wifi.slash", text: "LOCAL")
            }
            Spacer()
            HStack {
                Spacer()
                Text(appState.activePreset.name.uppercased())
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .tracking(2)
                    .foregroundStyle(appState.effectiveForeground.swiftUIColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .overlay(Capsule().stroke(appState.effectiveForeground.swiftUIColor.opacity(0.6), lineWidth: 1))
            }
            .padding(.bottom, 220)
        }
    }

    private var cameraSideLabel: String {
        #if targetEnvironment(macCatalyst)
        return "MAC"
        #else
        switch camera.session.currentPosition {
        case .back:  return "BACK"
        case .front: return "FRONT"
        }
        #endif
    }
}

// MARK: - Brand header

private struct BrandHeader: View {
    @EnvironmentObject private var appState: AppState
    @Binding var showSettings: Bool
    @Binding var showGallery: Bool

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("ASCII CAM")
                    .font(.system(size: 26, weight: .black, design: .monospaced))
                    .tracking(2.4)
                    .foregroundStyle(.white)
                Text(appState.activePreset.summary.uppercased())
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer()

            HeaderButton(systemName: "lock.shield") { showSettings = true }
            HeaderButton(systemName: "square.grid.2x2") { showGallery = true }
        }
    }
}

private struct HeaderButton: View {
    let systemName: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(Circle().fill(.white.opacity(0.06)))
                .overlay(Circle().stroke(.white.opacity(0.12), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct StatusPill: View {
    let systemImage: String
    let text: String

    var body: some View {
        Label {
            Text(text)
                .font(.system(size: 10, weight: .heavy, design: .monospaced))
                .tracking(1.2)
        } icon: {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .heavy))
        }
        .foregroundStyle(.white.opacity(0.9))
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(.black.opacity(0.55)))
        .overlay(Capsule().stroke(.white.opacity(0.16), lineWidth: 1))
    }
}

// MARK: - Recording pill

private struct RecordingPill: View {
    @State private var startedAt: Date = Date()
    @State private var elapsed: TimeInterval = 0
    @State private var blinking = false

    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(.red)
                .frame(width: 10, height: 10)
                .opacity(blinking ? 0.35 : 1.0)
                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: blinking)
            Text("REC \(formatted(elapsed))")
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .tracking(1.5)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(.black.opacity(0.55)))
        .overlay(Capsule().stroke(.white.opacity(0.18), lineWidth: 1))
        .onAppear { blinking = true }
        .onReceive(tick) { _ in
            elapsed = Date().timeIntervalSince(startedAt)
        }
    }

    private func formatted(_ t: TimeInterval) -> String {
        let totalSeconds = Int(t)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
