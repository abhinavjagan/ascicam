import AVFoundation
import CoreMedia
import CoreVideo
import Foundation

/// Records the GPU-rendered ASCII output (delivered from the renderer's
/// recording sink) and the camera audio track to an MP4 / MOV / GIF.
///
/// `VideoRecorder` is created per recording. Lifecycle:
///   1. `prepare(options:)` configures the asset writer.
///   2. `start()` begins accepting samples.
///   3. `consumeIfRunning(audio:sampleBuffer:)` is called from capture queues.
///   4. The renderer also calls `appendRenderedFrame(_:presentationTime:)` via
///      its recording sink to provide the rendered video frames.
///   5. `stop()` finalizes the file and returns the URL.
final class VideoRecorder: @unchecked Sendable {

    struct Options: Sendable {
        let outputURL: URL
        let format: VideoFormat
        let width: Int
        let height: Int
        let frameRate: Int
        let includeAudio: Bool
    }

    enum State: Sendable, Equatable { case idle, recording, finishing, finished, failed(String) }

    private let stateLock = NSLock()
    private var _state: State = .idle
    var state: State {
        stateLock.lock(); defer { stateLock.unlock() }
        return _state
    }
    private func setState(_ new: State) {
        stateLock.lock(); _state = new; stateLock.unlock()
    }

    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var pixelAdaptor: AVAssetWriterInputPixelBufferAdaptor?
    private var sessionStartedAt: CMTime?
    private var options: Options?

    init() {}

    func prepare(_ options: Options) throws {
        self.options = options
        let fileType: AVFileType = (options.format == .mov) ? .mov : .mp4
        let writer = try AVAssetWriter(outputURL: options.outputURL, fileType: fileType)
        let codec: AVVideoCodecType = (options.format == .mov) ? .hevc : .h264
        let videoSettings: [String: Any] = [
            AVVideoCodecKey:  codec,
            AVVideoWidthKey:  options.width,
            AVVideoHeightKey: options.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: estimatedBitrate(
                    width: options.width,
                    height: options.height,
                    fps: options.frameRate
                ),
                AVVideoExpectedSourceFrameRateKey: options.frameRate,
                AVVideoMaxKeyFrameIntervalKey: max(options.frameRate, 30)
            ]
        ]
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = true
        if writer.canAdd(video) { writer.add(video) }

        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: video,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey  as String: options.width,
                kCVPixelBufferHeightKey as String: options.height,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
        )

        if options.includeAudio {
            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 2,
                AVSampleRateKey: 44100,
                AVEncoderBitRateKey: 96000
            ]
            let audio = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audio.expectsMediaDataInRealTime = true
            if writer.canAdd(audio) { writer.add(audio) }
            self.audioInput = audio
        }

        self.writer = writer
        self.videoInput = video
        self.pixelAdaptor = adaptor
    }

    func start() {
        guard let writer else { return }
        guard writer.startWriting() else {
            setState(.failed(writer.error?.localizedDescription ?? "writer failed to start"))
            return
        }
        setState(.recording)
    }

    func stop() async -> URL? {
        guard case .recording = state else { return nil }
        setState(.finishing)
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()
        await writer?.finishWriting()
        setState(.finished)
        return options?.outputURL
    }

    /// Called by `AsciiRenderer`'s recording sink for every rendered frame.
    func appendRenderedFrame(_ buffer: CVPixelBuffer, presentationTime: CMTime) {
        guard case .recording = state,
              let writer,
              let adaptor = pixelAdaptor,
              let input = videoInput else { return }

        if sessionStartedAt == nil {
            writer.startSession(atSourceTime: presentationTime)
            sessionStartedAt = presentationTime
        }
        if input.isReadyForMoreMediaData {
            adaptor.append(buffer, withPresentationTime: presentationTime)
        }
    }

    /// Called from capture queues — fast path that drops samples if not
    /// currently recording or if the input isn't ready.
    func consumeIfRunning(audio isAudio: Bool, sampleBuffer: CMSampleBuffer) {
        guard case .recording = state else { return }
        if isAudio {
            guard let input = audioInput, input.isReadyForMoreMediaData else { return }
            input.append(sampleBuffer)
        }
        // Video frames flow through `appendRenderedFrame`, not raw camera samples.
    }

    private func estimatedBitrate(width: Int, height: Int, fps: Int) -> Int {
        let pixels = width * height
        let bpp: Double = (pixels >= 3840 * 2160) ? 0.10 : (pixels >= 1920 * 1080) ? 0.12 : 0.16
        return Int(Double(pixels) * Double(fps) * bpp)
    }
}
