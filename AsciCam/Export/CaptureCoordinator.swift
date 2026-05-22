import AVFoundation
import Combine
import CoreGraphics
import CoreVideo
import Foundation
import os.log

@MainActor
final class CaptureCoordinator: ObservableObject {

    private let log = Logger(subsystem: "com.abhinav.ascicam", category: "capture")

    // MARK: Photo capture

    func capturePhoto(renderer: AsciiRenderer?, appState: AppState) async -> CapturedAsset? {
        guard let renderer else {
            log.error("photo capture: missing renderer")
            return nil
        }
        let format = appState.stillFormat
        let longEdge = appState.resolutionTier.longEdgePixels
        let preset = appState.activePreset
        let id = UUID()
        let filename = "ascicam_\(timestampString())_\(preset.id).\(format.fileExtension)"
        let url = RecentsStore.shared.documentsRoot.appendingPathComponent(filename)

        do {
            let snapshot = try renderer.captureSnapshot(longEdgePixels: longEdge)
            try StillExporter.write(snapshot: snapshot, format: format, to: url)
            try? await PhotoLibraryWriter.saveImage(at: url)
            return CapturedAsset(
                id: id,
                url: url,
                kind: .photo,
                createdAt: Date(),
                presetName: preset.name,
                format: format.label
            )
        } catch {
            log.error("photo capture failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    // MARK: Video capture

    private var activeRecorder: VideoRecorder?
    private var activeRecorderOptions: VideoRecorder.Options?
    private var activeUserFormat: VideoFormat?

    func startRecording(camera: CameraController, appState: AppState) async {
        guard let renderer = camera.renderer else { return }
        let aspect = appState.aspectRatio
        let longEdge = appState.resolutionTier.longEdgePixels
        let fps = appState.frameRate.rawValue
        let format = appState.videoFormat
        let preset = appState.activePreset

        let (width, height) = videoDimensions(longEdge: longEdge, aspect: aspect.widthOverHeight)
        let cellSize = max(4, Int(round(16.0 / max(appState.density, 0.5))))
        let adjustedW = max(2, (width / cellSize) * cellSize)
        let adjustedH = max(2, (height / cellSize) * cellSize)

        // Audio is required for MP4/MOV with sound; not used for GIF.
        var includeAudio = false
        if format != .gif {
            includeAudio = await camera.enableAudioForRecording()
        }

        // For GIF, write to a temp MP4 first, then convert. The final asset
        // file is written below in stopRecording.
        let intermediateFormat: VideoFormat = (format == .gif) ? .mp4 : format
        let filename = "ascicam_\(timestampString())_\(preset.id).\(intermediateFormat.fileExtension)"
        let recordingURL: URL
        if format == .gif {
            recordingURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        } else {
            recordingURL = RecentsStore.shared.documentsRoot.appendingPathComponent(filename)
        }
        let options = VideoRecorder.Options(
            outputURL: recordingURL,
            format: intermediateFormat,
            width: adjustedW,
            height: adjustedH,
            frameRate: fps,
            includeAudio: includeAudio
        )

        do {
            let recorder = VideoRecorder()
            try recorder.prepare(options)
            recorder.start()
            camera.attachRecorder(recorder)
            renderer.setRecordingSink { [weak recorder] buffer, pts in
                recorder?.appendRenderedFrame(buffer, presentationTime: pts)
            }
            self.activeRecorder = recorder
            self.activeRecorderOptions = options
            self.activeUserFormat = format
            camera.setRecordingState(true)
        } catch {
            log.error("recording start failed: \(error.localizedDescription, privacy: .public)")
            camera.disableAudioAfterRecording()
        }
    }

    func stopRecording(camera: CameraController) async -> CapturedAsset? {
        guard let recorder = activeRecorder, let options = activeRecorderOptions else { return nil }
        camera.renderer?.setRecordingSink(nil)
        let finalURL = await recorder.stop()
        camera.attachRecorder(nil)
        camera.setRecordingState(false)
        camera.disableAudioAfterRecording()
        self.activeRecorder = nil
        self.activeRecorderOptions = nil
        let userFormatCopy = self.activeUserFormat
        self.activeUserFormat = nil
        guard let outURL = finalURL else { return nil }

        // GIF conversion path: if the user picked GIF, the recorder wrote a
        // temporary MP4; convert it and move the gif into Documents.
        var resultURL = outURL
        let userFormat = userFormatCopy ?? options.format
        if userFormat == .gif {
            do {
                let gifTemp = try await GifExporter.convertMP4ToGIF(
                    source: outURL,
                    width: options.width,
                    height: options.height,
                    frameRate: min(15, options.frameRate)
                )
                let finalName = gifTemp.lastPathComponent
                let finalURL = RecentsStore.shared.documentsRoot.appendingPathComponent(finalName)
                try? FileManager.default.removeItem(at: finalURL)
                try FileManager.default.moveItem(at: gifTemp, to: finalURL)
                try? FileManager.default.removeItem(at: outURL)
                resultURL = finalURL
            } catch {
                log.error("gif conversion failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        try? await PhotoLibraryWriter.saveVideo(at: resultURL)

        return CapturedAsset(
            id: UUID(),
            url: resultURL,
            kind: .video,
            createdAt: Date(),
            presetName: "Video",
            format: userFormat.label
        )
    }

    // MARK: Helpers

    private func videoDimensions(longEdge: Int, aspect: CGFloat) -> (Int, Int) {
        if aspect >= 1 {
            return (longEdge, Int(round(CGFloat(longEdge) / aspect)))
        } else {
            return (Int(round(CGFloat(longEdge) * aspect)), longEdge)
        }
    }

    private func timestampString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        formatter.timeZone = TimeZone.current
        return formatter.string(from: Date())
    }
}
