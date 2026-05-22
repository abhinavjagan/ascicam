import MetalKit
import SwiftUI

struct CameraView: View {
    @EnvironmentObject private var appState: AppState
    @ObservedObject var camera: CameraController

    var body: some View {
        ZStack {
            Color.black
            switch camera.status {
            case .denied:
                DeniedView()
            case .failed(let message):
                FailedView(message: message)
            default:
                #if targetEnvironment(simulator)
                // The iOS Simulator has no camera, so the live preview would
                // be a black screen. Show a friendly affordance instead so a
                // reviewer who runs on Simulator first isn't confused.
                SimulatorPlaceholderView()
                #else
                MetalCameraView(camera: camera)
                #endif
            }
        }
        .onAppear { camera.bind(appState) }
        .onChange(of: appState.activePresetID)    { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.density)           { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.brightness)        { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.contrast)          { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.gamma)             { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.grain)             { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.edgeStrength)      { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.invert)            { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.sourceColorMix)    { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.customPalette)     { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.customForeground)  { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.customBackground)  { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.customAccent)      { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.fullscreenPreview) { _, _ in camera.applyAppStateToRenderer() }
        .onChange(of: appState.aspectRatio)       { _, _ in camera.applyAppStateToRenderer() }
    }
}

private struct MetalCameraView: UIViewRepresentable {
    let camera: CameraController

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView()
        if let renderer = camera.renderer {
            renderer.configure(view)
            view.delegate = renderer
        }
        view.backgroundColor = .black
        view.contentMode = .scaleAspectFit
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        // Renderer state is reactive; nothing to push here.
    }
}

private struct DeniedView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "camera.metering.unknown")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.white.opacity(0.7))
            Text("AsciCam needs camera access")
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .foregroundStyle(.white)
            Text("Open Settings to allow camera access so AsciCam can render your scene as live ASCII art. No data ever leaves your device.")
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            } label: {
                Text("OPEN SETTINGS")
                    .font(.system(.caption, design: .monospaced).weight(.heavy))
                    .tracking(2)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.white))
            }
            .buttonStyle(.plain)
        }
        .padding(32)
    }
}

private struct FailedView: View {
    let message: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 48))
                .foregroundStyle(.orange)
            Text(message)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.white.opacity(0.8))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
    }
}

#if targetEnvironment(simulator)
private struct SimulatorPlaceholderView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "iphone.gen3.slash")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.white.opacity(0.8))
            Text("Live preview unavailable on iOS Simulator.")
                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            Text("Run on a real device to see the ASCII feed.")
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.06))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        )
        .padding(.horizontal, 32)
    }
}
#endif
