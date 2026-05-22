import AVFoundation
import Combine
import CoreMedia
import CoreVideo
import Foundation
import MetalKit

@MainActor
final class CameraController: ObservableObject {

    enum Status: Equatable, Sendable {
        case initial
        case requestingPermission
        case denied
        case running
        case failed(String)
    }

    @Published private(set) var status: Status = .initial
    @Published private(set) var isRecording: Bool = false

    let session: CameraSession
    let renderer: AsciiRenderer?

    private weak var appState: AppState?

    init() {
        self.session = CameraSession()
        self.renderer = AsciiRenderer(preset: Preset.defaults[0])
        self.session.delegate = self
    }

    func bind(_ appState: AppState) {
        self.appState = appState
        applyAppStateToRenderer()
    }

    func start() async {
        status = .requestingPermission
        let cameraStatus = await PermissionGate.ensureCamera()
        guard cameraStatus.isAuthorized else {
            status = .denied
            return
        }
        applyAppStateToRenderer()
        session.start()
        status = .running
    }

    func stop() {
        session.stop()
    }

    func flipCamera() {
        session.flipCamera()
    }

    func applyOutputConfiguration() {
        applyAppStateToRenderer()
    }

    func applyAppStateToRenderer() {
        guard let renderer, let appState else { return }
        renderer.preset = appState.activePreset
        renderer.density = appState.density
        renderer.brightness = appState.brightness
        renderer.contrast = appState.contrast
        renderer.gamma = appState.gamma
        renderer.grainStrength = appState.grain
        renderer.edgeStrength = appState.edgeStrength
        renderer.invert = appState.invert
        renderer.sourceColorMix = appState.sourceColorMix
        renderer.foregroundColor = appState.effectiveForeground
        renderer.backgroundColor = appState.effectiveBackground
        renderer.accentColor     = appState.effectiveAccent
        renderer.aspectRatio = appState.aspectRatio
        renderer.previewFillsScreen = appState.fullscreenPreview
    }

    func enableAudioForRecording() async -> Bool {
        let micStatus = await PermissionGate.ensureMicrophone()
        guard micStatus.isAuthorized else { return false }
        session.enableAudio()
        return true
    }

    func disableAudioAfterRecording() {
        session.disableAudio()
    }

    func setRecordingState(_ recording: Bool) {
        isRecording = recording
    }
}

extension CameraController: CameraSession.Delegate {
    nonisolated func cameraSession(_ session: CameraSession, didOutputVideo sampleBuffer: CMSampleBuffer) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // Renderer is created at init and never reassigned; safe to read.
        Self.rendererForCaptureCallbacks(controller: self)?.submitFrame(pixelBuffer)
        Self.recorderRef()?.consumeIfRunning(audio: false, sampleBuffer: sampleBuffer)
    }

    nonisolated func cameraSession(_ session: CameraSession, didOutputAudio sampleBuffer: CMSampleBuffer) {
        Self.recorderRef()?.consumeIfRunning(audio: true, sampleBuffer: sampleBuffer)
    }
}

extension CameraController {
    func attachRecorder(_ recorder: VideoRecorder?) {
        RecorderHolder.set(recorder)
    }

    nonisolated private var rendererForCallback: AsciiRenderer? { renderer }

    nonisolated static func rendererForCaptureCallbacks(controller: CameraController) -> AsciiRenderer? {
        controller.rendererForCallback
    }

    nonisolated static func recorderRef() -> VideoRecorder? {
        RecorderHolder.get()
    }
}

/// Recorder injected from the main thread but referenced from capture queues
/// via a thread-safe holder. Lives outside `CameraController` so it isn't
/// implicitly isolated to `@MainActor`.
enum RecorderHolder {
    nonisolated(unsafe) private static var _recorder: VideoRecorder?
    private static let lock = NSLock()

    static func get() -> VideoRecorder? {
        lock.lock(); defer { lock.unlock() }
        return _recorder
    }

    static func set(_ recorder: VideoRecorder?) {
        lock.lock(); _recorder = recorder; lock.unlock()
    }
}
