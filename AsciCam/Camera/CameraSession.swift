import AVFoundation
import CoreMedia
import Foundation

/// Owns the AVCaptureSession and exposes video frames + audio buffers via a delegate.
/// All AVCaptureSession mutation happens on `sessionQueue`. Frames are delivered on
/// `videoQueue`; audio is delivered on `audioQueue`.
final class CameraSession: NSObject, @unchecked Sendable {

    enum CameraPosition: Sendable { case back, front }

    protocol Delegate: AnyObject, Sendable {
        func cameraSession(_ session: CameraSession, didOutputVideo sampleBuffer: CMSampleBuffer)
        func cameraSession(_ session: CameraSession, didOutputAudio sampleBuffer: CMSampleBuffer)
    }

    weak var delegate: Delegate?

    let sessionQueue = DispatchQueue(label: "ascicam.session", qos: .userInitiated)
    private let videoQueue  = DispatchQueue(label: "ascicam.video",  qos: .userInteractive)
    private let audioQueue  = DispatchQueue(label: "ascicam.audio",  qos: .userInteractive)

    private let session = AVCaptureSession()
    private var videoInput: AVCaptureDeviceInput?
    private var audioInput: AVCaptureDeviceInput?
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()

    private(set) var currentPosition: CameraPosition = .back
    private var audioConnected = false

    func start() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.configureIfNeeded()
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    func stop() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func flipCamera() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.currentPosition = (self.currentPosition == .back) ? .front : .back
            self.swapVideoInput(to: self.currentPosition)
        }
    }

    /// Enables audio capture for video recording. Idempotent.
    func enableAudio() {
        sessionQueue.async { [weak self] in
            guard let self, !self.audioConnected else { return }
            self.attachAudio()
        }
    }

    func disableAudio() {
        sessionQueue.async { [weak self] in
            guard let self, self.audioConnected else { return }
            self.detachAudio()
        }
    }

    private func configureIfNeeded() {
        guard videoInput == nil else { return }
        session.beginConfiguration()
        session.sessionPreset = .high

        if let device = bestDevice(for: currentPosition),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
        }

        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ]
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }

        if let conn = videoOutput.connection(with: .video) {
            if conn.isVideoStabilizationSupported {
                conn.preferredVideoStabilizationMode = .auto
            }
            applyOrientation(to: conn, for: currentPosition)
            if currentPosition == .front {
                conn.isVideoMirrored = true
            }
        }

        session.commitConfiguration()
    }

    private func swapVideoInput(to position: CameraPosition) {
        session.beginConfiguration()
        if let current = videoInput {
            session.removeInput(current)
            videoInput = nil
        }
        if let device = bestDevice(for: position),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
            videoInput = input
        }
        if let conn = videoOutput.connection(with: .video) {
            applyOrientation(to: conn, for: position)
            conn.isVideoMirrored = (position == .front)
        }
        session.commitConfiguration()
    }

    private func applyOrientation(to connection: AVCaptureConnection, for position: CameraPosition) {
        // On iOS we want portrait (90 degrees) by default. On macOS / Mac Catalyst
        // the FaceTime camera is already in landscape and there's only one device,
        // so we leave the rotation at 0.
        #if targetEnvironment(macCatalyst)
        if #available(iOS 17.0, *), connection.isVideoRotationAngleSupported(0) {
            connection.videoRotationAngle = 0
        }
        #else
        if #available(iOS 17.0, *), connection.isVideoRotationAngleSupported(90) {
            connection.videoRotationAngle = 90
        }
        #endif
    }

    private func attachAudio() {
        guard let device = AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else { return }
        session.beginConfiguration()
        session.addInput(input)
        audioInput = input
        audioOutput.setSampleBufferDelegate(self, queue: audioQueue)
        if session.canAddOutput(audioOutput) {
            session.addOutput(audioOutput)
        }
        audioConnected = true
        session.commitConfiguration()
    }

    private func detachAudio() {
        session.beginConfiguration()
        if let input = audioInput { session.removeInput(input); audioInput = nil }
        session.removeOutput(audioOutput)
        audioConnected = false
        session.commitConfiguration()
    }

    private func bestDevice(for position: CameraPosition) -> AVCaptureDevice? {
        let desired: AVCaptureDevice.Position = (position == .back) ? .back : .front
        #if targetEnvironment(macCatalyst)
        // Macs only have a single front-facing camera. Use the default device
        // and ignore the requested position.
        let types: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera]
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: types, mediaType: .video, position: .unspecified
        )
        return discovery.devices.first ?? AVCaptureDevice.default(for: .video)
        #else
        let backTypes: [AVCaptureDevice.DeviceType] = [
            .builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera
        ]
        let frontTypes: [AVCaptureDevice.DeviceType] = [.builtInTrueDepthCamera, .builtInWideAngleCamera]
        let types = (position == .back) ? backTypes : frontTypes
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: types, mediaType: .video, position: desired
        )
        return discovery.devices.first ?? AVCaptureDevice.default(for: .video)
        #endif
    }
}

extension CameraSession: AVCaptureVideoDataOutputSampleBufferDelegate,
                         AVCaptureAudioDataOutputSampleBufferDelegate {

    func captureOutput(_ output: AVCaptureOutput,
                       didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        if output === videoOutput {
            delegate?.cameraSession(self, didOutputVideo: sampleBuffer)
        } else if output === audioOutput {
            delegate?.cameraSession(self, didOutputAudio: sampleBuffer)
        }
    }
}
