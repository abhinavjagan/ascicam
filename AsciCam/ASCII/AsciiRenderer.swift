import CoreMedia
import CoreVideo
import Foundation
import Metal
import MetalKit
import QuartzCore
import simd

/// Renders the latest camera frame as ASCII art via a Metal compute pipeline
/// (`asciiKernel`) and a final blit to the MTKView drawable. Also exposes the
/// rendered output texture so the video recorder can grab the exact same pixels
/// the user sees.
final class AsciiRenderer: NSObject, MTKViewDelegate, @unchecked Sendable {

    let device: MTLDevice
    let commandQueue: MTLCommandQueue
    let library: MTLLibrary
    let asciiPipeline: MTLComputePipelineState
    let downsamplePipeline: MTLComputePipelineState
    let trailPipeline: MTLComputePipelineState

    // Capture-side state
    let latch = FrameLatch()
    private var textureCache: CVMetalTextureCache?

    // Render-side state (all touched only from MTKView draw thread or main)
    private var lastPreset: Preset?
    private var atlas: GlyphAtlas?
    private var downsampleTexture: MTLTexture?
    private var outputTexture: MTLTexture?
    private var trailHistoryTexture: MTLTexture?

    // Recording bridge
    private let recordingLock = NSLock()
    private var _recordingSink: ((CVPixelBuffer, CMTime) -> Void)?
    private var recordingPool: CVPixelBufferPool?

    // Live parameters (mutated from main thread)
    var density: Float = 1.0
    var brightness: Float = 0.0
    var contrast: Float = 1.0
    var gamma: Float = 1.0
    var grainStrength: Float = 0.0
    var edgeStrength: Float = 0.0
    var invert: Bool = false
    var sourceColorMix: Float = 0.0
    var preset: Preset
    var foregroundColor: RGBColor
    var backgroundColor: RGBColor
    var accentColor: RGBColor
    var aspectRatio: AspectRatio = .portrait9x16
    /// When true, the live preview fills the entire drawable (ignores
    /// `aspectRatio` for the preview pass only; capture still uses the
    /// configured aspect).
    var previewFillsScreen: Bool = true

    /// Combines the preset's static FX flag set with the runtime `invert`
    /// toggle. Used everywhere we used to read `preset.fxFlags`.
    private var effectiveFXFlags: FXFlags {
        var flags = preset.fxFlags
        if invert { flags.insert(.invert) } else { flags.remove(.invert) }
        return flags
    }

    // Animation state
    private var startTimestamp: CFTimeInterval = CACurrentMediaTime()

    init?(preset: Preset) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let queue = device.makeCommandQueue() else { return nil }
        guard let library = device.makeDefaultLibrary() else { return nil }
        guard let asciiFn = library.makeFunction(name: "asciiKernel"),
              let downsampleFn = library.makeFunction(name: "downsampleKernel"),
              let trailFn = library.makeFunction(name: "motionTrailKernel") else { return nil }
        guard let asciiPS = try? device.makeComputePipelineState(function: asciiFn),
              let downsamplePS = try? device.makeComputePipelineState(function: downsampleFn),
              let trailPS = try? device.makeComputePipelineState(function: trailFn) else { return nil }

        self.device = device
        self.commandQueue = queue
        self.library = library
        self.asciiPipeline = asciiPS
        self.downsamplePipeline = downsamplePS
        self.trailPipeline = trailPS
        self.preset = preset
        self.foregroundColor = preset.foreground
        self.backgroundColor = preset.background
        self.accentColor = preset.accent
        super.init()

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, device, nil, &cache)
        self.textureCache = cache
    }

    @MainActor
    func configure(_ view: MTKView) {
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = false
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.preferredFramesPerSecond = 60
        view.clearColor = MTLClearColorMake(0, 0, 0, 1)
    }

    func submitFrame(_ buffer: CVPixelBuffer) {
        latch.submit(buffer)
    }

    /// Sets the active recording sink. Pass `nil` to stop recording.
    /// `sink` is invoked from the render thread with a copy of each rendered
    /// frame as a CVPixelBuffer plus the suggested presentation time.
    func setRecordingSink(_ sink: ((CVPixelBuffer, CMTime) -> Void)?) {
        recordingLock.lock()
        _recordingSink = sink
        recordingLock.unlock()
        if sink == nil { recordingPool = nil }
    }

    private func currentRecordingSink() -> ((CVPixelBuffer, CMTime) -> Void)? {
        recordingLock.lock()
        defer { recordingLock.unlock() }
        return _recordingSink
    }

    // MARK: MTKViewDelegate

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        outputTexture = nil
        downsampleTexture = nil
        trailHistoryTexture = nil
        recordingPool = nil
    }

    func draw(in view: MTKView) {
        guard let pixelBuffer = latch.peek() else { return }
        guard let drawable = view.currentDrawable else { return }
        guard let cache = textureCache else { return }

        let srcWidth = CVPixelBufferGetWidth(pixelBuffer)
        let srcHeight = CVPixelBufferGetHeight(pixelBuffer)
        guard srcWidth > 0, srcHeight > 0 else { return }

        var cvTextureOut: CVMetalTexture?
        let res = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, cache, pixelBuffer, nil,
            .bgra8Unorm, srcWidth, srcHeight, 0,
            &cvTextureOut
        )
        guard res == kCVReturnSuccess, let cvTexture = cvTextureOut,
              let sourceTexture = CVMetalTextureGetTexture(cvTexture) else { return }

        ensureAtlas(for: preset)
        let (cropRect, outSize) = computeOutputGeometry(
            source: CGSize(width: srcWidth, height: srcHeight),
            drawable: CGSize(width: drawable.texture.width, height: drawable.texture.height)
        )

        let cellSize = max(4, Int(round(16.0 / max(density, 0.5))))

        let cols = max(1, Int(outSize.width)  / cellSize)
        let rows = max(1, Int(outSize.height) / cellSize)
        let outW = cols * cellSize
        let outH = rows * cellSize

        ensureOutputTexture(width: outW, height: outH)
        ensureDownsampleTexture(cols: cols, rows: rows)

        guard let outTex = outputTexture,
              let downTex = downsampleTexture,
              let atlas = atlas else { return }

        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let downEncoder = commandBuffer.makeComputeCommandEncoder() else { return }

        // Pass 1: downsample source -> one pixel per character cell, with crop.
        downEncoder.setComputePipelineState(downsamplePipeline)
        downEncoder.setTexture(sourceTexture, index: 0)
        downEncoder.setTexture(downTex, index: 1)

        var downParams = DownsampleParams(
            cropOriginX: UInt32(cropRect.origin.x),
            cropOriginY: UInt32(cropRect.origin.y),
            cropWidth:   UInt32(cropRect.size.width),
            cropHeight:  UInt32(cropRect.size.height),
            outputCols:  UInt32(cols),
            outputRows:  UInt32(rows),
            mirrored:    0
        )
        downEncoder.setBytes(&downParams, length: MemoryLayout<DownsampleParams>.size, index: 0)
        let downThreadsPerGroup = MTLSize(width: 8, height: 8, depth: 1)
        let downThreadgroups = MTLSize(
            width:  (cols + 7) / 8,
            height: (rows + 7) / 8,
            depth: 1
        )
        downEncoder.dispatchThreadgroups(downThreadgroups, threadsPerThreadgroup: downThreadsPerGroup)
        downEncoder.endEncoding()

        // Pass 2: ASCII paint -> output texture.
        guard let asciiEncoder = commandBuffer.makeComputeCommandEncoder() else { return }
        asciiEncoder.setComputePipelineState(asciiPipeline)
        asciiEncoder.setTexture(downTex,        index: 0)
        asciiEncoder.setTexture(atlas.texture,  index: 1)
        asciiEncoder.setTexture(outTex,         index: 2)

        let fxFlags = effectiveFXFlags
        var asciiParams = AsciiParams(
            cellSize:      UInt32(cellSize),
            atlasCols:     UInt32(atlas.atlasCols),
            atlasRows:     UInt32(atlas.atlasRows),
            atlasCellSize: UInt32(atlas.cellSizePixels),
            charCount:     UInt32(atlas.glyphCount),
            outputWidth:   UInt32(outW),
            outputHeight:  UInt32(outH),
            fxFlags:       fxFlags.rawValue,
            time:          Float(CACurrentMediaTime() - startTimestamp),
            brightness:    brightness,
            contrast:      contrast,
            colorMix:      sourceColorMix,
            gamma:         gamma,
            grainStrength: grainStrength,
            edgeStrength:  edgeStrength,
            reserved0:     0,
            fgColor:        foregroundColor.simdRGBA,
            bgColor:        backgroundColor.simdRGBA,
            accentColor:    accentColor.simdRGBA
        )
        asciiEncoder.setBytes(&asciiParams, length: MemoryLayout<AsciiParams>.size, index: 0)
        let asciiThreadsPerGroup = MTLSize(width: 16, height: 16, depth: 1)
        let asciiThreadgroups = MTLSize(
            width:  (outW + 15) / 16,
            height: (outH + 15) / 16,
            depth:  1
        )
        asciiEncoder.dispatchThreadgroups(asciiThreadgroups, threadsPerThreadgroup: asciiThreadsPerGroup)
        asciiEncoder.endEncoding()

        // Pass 3 (optional): motion trail. Blend current output with decayed
        // history for presets that opt into the FX_MOTION_TRAIL flag.
        if effectiveFXFlags.contains(.motionTrail) {
            ensureTrailHistory(width: outW, height: outH)
            if let history = trailHistoryTexture,
               let trailEnc = commandBuffer.makeComputeCommandEncoder() {
                trailEnc.setComputePipelineState(trailPipeline)
                trailEnc.setTexture(history, index: 0)
                trailEnc.setTexture(outTex,  index: 1)
                var trailParams = TrailParams(decay: 0.88)
                trailEnc.setBytes(&trailParams, length: MemoryLayout<TrailParams>.size, index: 0)
                let trailTpg = MTLSize(width: 16, height: 16, depth: 1)
                let trailTg = MTLSize(
                    width:  (outW + 15) / 16,
                    height: (outH + 15) / 16,
                    depth: 1
                )
                trailEnc.dispatchThreadgroups(trailTg, threadsPerThreadgroup: trailTpg)
                trailEnc.endEncoding()
            }
            // Copy the new (blended) output back into history for the next frame.
            if let history = trailHistoryTexture, let blit = commandBuffer.makeBlitCommandEncoder() {
                blit.copy(
                    from: outTex,
                    sourceSlice: 0, sourceLevel: 0,
                    sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                    sourceSize: MTLSize(width: outTex.width, height: outTex.height, depth: 1),
                    to: history,
                    destinationSlice: 0, destinationLevel: 0,
                    destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
                )
                blit.endEncoding()
            }
        } else {
            trailHistoryTexture = nil
        }

        // Blit output into the drawable, letterboxed if the drawable aspect differs.
        if let blit = commandBuffer.makeBlitCommandEncoder() {
            // Clear drawable first via clear in the descriptor only works for render passes;
            // for a compute-only path we already configured clearColor. Copy our output
            // texture into the drawable region (which has the same aspect by construction).
            let drawableTex = drawable.texture
            let copyW = min(outTex.width, drawableTex.width)
            let copyH = min(outTex.height, drawableTex.height)
            blit.copy(
                from: outTex,
                sourceSlice: 0, sourceLevel: 0,
                sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                sourceSize: MTLSize(width: copyW, height: copyH, depth: 1),
                to: drawableTex,
                destinationSlice: 0, destinationLevel: 0,
                destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
            )
            blit.endEncoding()
        }

        // Pipe output to recording sink, if any.
        if let sink = currentRecordingSink() {
            if let recBuffer = makeRecordingBuffer(width: outW, height: outH) {
                if let recordBlit = commandBuffer.makeBlitCommandEncoder() {
                    copy(texture: outTex, intoCVPixelBuffer: recBuffer, blit: recordBlit)
                    recordBlit.endEncoding()
                }
                let pts = CMClockGetTime(CMClockGetHostTimeClock())
                let envelope = SendableFrame(buffer: recBuffer, time: pts, sink: sink)
                commandBuffer.addCompletedHandler { _ in
                    envelope.sink(envelope.buffer, envelope.time)
                }
            }
        }

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    // MARK: Helpers

    private func ensureAtlas(for preset: Preset) {
        if atlas != nil, lastPreset?.id == preset.id { return }
        if let new = GlyphAtlas.make(device: device, charSet: preset.charSet) {
            atlas = new
            lastPreset = preset
        }
    }

    private func ensureOutputTexture(width: Int, height: Int) {
        if let tex = outputTexture, tex.width == width, tex.height == height { return }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width, height: height, mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private
        outputTexture = device.makeTexture(descriptor: desc)
    }

    private func ensureDownsampleTexture(cols: Int, rows: Int) {
        if let tex = downsampleTexture, tex.width == cols, tex.height == rows { return }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm,
            width: cols, height: rows, mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private
        downsampleTexture = device.makeTexture(descriptor: desc)
    }

    private func ensureTrailHistory(width: Int, height: Int) {
        if let tex = trailHistoryTexture, tex.width == width, tex.height == height { return }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width, height: height, mipmapped: false
        )
        desc.usage = [.shaderRead, .shaderWrite]
        desc.storageMode = .private
        trailHistoryTexture = device.makeTexture(descriptor: desc)
    }

    private func computeOutputGeometry(source: CGSize, drawable: CGSize) -> (CGRect, CGSize) {
        // For the preview, we either:
        //   (a) Match the configured capture aspect, letterboxing inside the
        //       drawable if it doesn't match (legacy "card" behavior).
        //   (b) Fill the entire drawable, using the drawable's own aspect.
        //       Capture still uses the configured aspect via captureSnapshot().
        let targetAspect: CGFloat = previewFillsScreen
            ? drawable.width / max(1, drawable.height)
            : aspectRatio.widthOverHeight
        let srcAspect = source.width / source.height
        var cropW = source.width
        var cropH = source.height
        if srcAspect > targetAspect {
            cropW = source.height * targetAspect
        } else if srcAspect < targetAspect {
            cropH = source.width / targetAspect
        }
        let cropX = (source.width  - cropW) / 2
        let cropY = (source.height - cropH) / 2
        let crop = CGRect(x: cropX, y: cropY, width: cropW, height: cropH).integral

        let drawableAspect = drawable.width / drawable.height
        var outW = drawable.width
        var outH = drawable.height
        if drawableAspect > targetAspect {
            outW = drawable.height * targetAspect
        } else if drawableAspect < targetAspect {
            outH = drawable.width / targetAspect
        }
        return (crop, CGSize(width: round(outW), height: round(outH)))
    }

    private func makeRecordingBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        if recordingPool == nil {
            let attrs: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey  as String: width,
                kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferMetalCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:]
            ]
            var poolOut: CVPixelBufferPool?
            CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attrs as CFDictionary, &poolOut)
            recordingPool = poolOut
        }
        guard let pool = recordingPool else { return nil }
        var bufferOut: CVPixelBuffer?
        let res = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &bufferOut)
        guard res == kCVReturnSuccess else { return nil }
        return bufferOut
    }

    private func copy(texture: MTLTexture, intoCVPixelBuffer buffer: CVPixelBuffer, blit: MTLBlitCommandEncoder) {
        guard let cache = textureCache else { return }
        var cvTextureOut: CVMetalTexture?
        CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, cache, buffer, nil,
            .bgra8Unorm,
            CVPixelBufferGetWidth(buffer),
            CVPixelBufferGetHeight(buffer),
            0,
            &cvTextureOut
        )
        guard let cvTexture = cvTextureOut,
              let dstTex = CVMetalTextureGetTexture(cvTexture) else { return }
        let copyW = min(texture.width, dstTex.width)
        let copyH = min(texture.height, dstTex.height)
        blit.copy(
            from: texture,
            sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: copyW, height: copyH, depth: 1),
            to: dstTex,
            destinationSlice: 0, destinationLevel: 0,
            destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
        )
    }
}

extension AsciiRenderer {

    struct Snapshot: Sendable {
        let image: CGImage
        let cols: Int
        let rows: Int
        let glyphIndices: [Int]
        let cellColors: [SIMD3<Float>]
        let cellHexColors: [String]
        let presetName: String
        let presetID: String
        let charSet: CharSet
        let date: Date
    }

    enum SnapshotError: Error, Sendable {
        case noFrame
        case textureAllocFailed
        case commandFailed
    }

    /// Renders the current camera frame at the requested resolution using the
    /// configured preset/density and returns a snapshot suitable for export to
    /// PNG/JPEG/TXT/SVG.
    func captureSnapshot(longEdgePixels: Int) throws -> Snapshot {
        guard let source = latch.peek() else { throw SnapshotError.noFrame }
        guard let cache = textureCache else { throw SnapshotError.commandFailed }

        let srcW = CVPixelBufferGetWidth(source)
        let srcH = CVPixelBufferGetHeight(source)
        guard srcW > 0, srcH > 0 else { throw SnapshotError.noFrame }

        var cvTextureOut: CVMetalTexture?
        let res = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, cache, source, nil,
            .bgra8Unorm, srcW, srcH, 0, &cvTextureOut
        )
        guard res == kCVReturnSuccess, let cvTex = cvTextureOut,
              let sourceTexture = CVMetalTextureGetTexture(cvTex) else {
            throw SnapshotError.commandFailed
        }

        // Compute target size (long edge = longEdgePixels) with the active aspect.
        let aspect = aspectRatio.widthOverHeight
        var outW: Int
        var outH: Int
        if aspect >= 1 {
            outW = longEdgePixels
            outH = Int(round(CGFloat(longEdgePixels) / aspect))
        } else {
            outH = longEdgePixels
            outW = Int(round(CGFloat(longEdgePixels) * aspect))
        }

        ensureAtlas(for: preset)
        guard let atlas = atlas else { throw SnapshotError.commandFailed }

        let cellSize = max(4, Int(round(16.0 / max(density, 0.5))))
        let cols = max(1, outW / cellSize)
        let rows = max(1, outH / cellSize)
        let snapW = cols * cellSize
        let snapH = rows * cellSize

        // Center-crop the source to the target aspect.
        let srcAspect = CGFloat(srcW) / CGFloat(srcH)
        var cropW = CGFloat(srcW)
        var cropH = CGFloat(srcH)
        if srcAspect > aspect {
            cropW = CGFloat(srcH) * aspect
        } else if srcAspect < aspect {
            cropH = CGFloat(srcW) / aspect
        }
        let cropX = (CGFloat(srcW) - cropW) / 2
        let cropY = (CGFloat(srcH) - cropH) / 2

        let downDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: cols, height: rows, mipmapped: false
        )
        downDesc.usage = [.shaderRead, .shaderWrite]
        downDesc.storageMode = .shared

        let outDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: snapW, height: snapH, mipmapped: false
        )
        outDesc.usage = [.shaderRead, .shaderWrite]
        outDesc.storageMode = .shared

        guard let snapDownTex = device.makeTexture(descriptor: downDesc),
              let snapOutTex = device.makeTexture(descriptor: outDesc),
              let cb = commandQueue.makeCommandBuffer(),
              let downEnc = cb.makeComputeCommandEncoder() else {
            throw SnapshotError.textureAllocFailed
        }

        downEnc.setComputePipelineState(downsamplePipeline)
        downEnc.setTexture(sourceTexture, index: 0)
        downEnc.setTexture(snapDownTex,   index: 1)
        var dParams = SnapshotDownsampleParams(
            cropOriginX: UInt32(cropX),
            cropOriginY: UInt32(cropY),
            cropWidth:   UInt32(cropW),
            cropHeight:  UInt32(cropH),
            outputCols:  UInt32(cols),
            outputRows:  UInt32(rows),
            mirrored:    0
        )
        downEnc.setBytes(&dParams, length: MemoryLayout<SnapshotDownsampleParams>.size, index: 0)
        let dTpg = MTLSize(width: 8, height: 8, depth: 1)
        let dTg = MTLSize(width: (cols + 7) / 8, height: (rows + 7) / 8, depth: 1)
        downEnc.dispatchThreadgroups(dTg, threadsPerThreadgroup: dTpg)
        downEnc.endEncoding()

        guard let asciiEnc = cb.makeComputeCommandEncoder() else {
            throw SnapshotError.commandFailed
        }
        asciiEnc.setComputePipelineState(asciiPipeline)
        asciiEnc.setTexture(snapDownTex,    index: 0)
        asciiEnc.setTexture(atlas.texture,  index: 1)
        asciiEnc.setTexture(snapOutTex,     index: 2)
        var aParams = SnapshotAsciiParams(
            cellSize:      UInt32(cellSize),
            atlasCols:     UInt32(atlas.atlasCols),
            atlasRows:     UInt32(atlas.atlasRows),
            atlasCellSize: UInt32(atlas.cellSizePixels),
            charCount:     UInt32(atlas.glyphCount),
            outputWidth:   UInt32(snapW),
            outputHeight:  UInt32(snapH),
            fxFlags:       effectiveFXFlags.rawValue,
            time:          Float(CACurrentMediaTime() - startTimestamp),
            brightness:    brightness,
            contrast:      contrast,
            colorMix:      sourceColorMix,
            gamma:         gamma,
            grainStrength: grainStrength,
            edgeStrength:  edgeStrength,
            reserved0:     0,
            fgColor:       foregroundColor.simdRGBA,
            bgColor:       backgroundColor.simdRGBA,
            accentColor:   accentColor.simdRGBA
        )
        asciiEnc.setBytes(&aParams, length: MemoryLayout<SnapshotAsciiParams>.size, index: 0)
        let aTpg = MTLSize(width: 16, height: 16, depth: 1)
        let aTg = MTLSize(width: (snapW + 15) / 16, height: (snapH + 15) / 16, depth: 1)
        asciiEnc.dispatchThreadgroups(aTg, threadsPerThreadgroup: aTpg)
        asciiEnc.endEncoding()

        cb.commit()
        cb.waitUntilCompleted()
        if let err = cb.error { throw err }

        // Read back the output image.
        let bytesPerRow = snapW * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * snapH)
        pixels.withUnsafeMutableBytes { ptr in
            snapOutTex.getBytes(
                ptr.baseAddress!,
                bytesPerRow: bytesPerRow,
                from: MTLRegionMake2D(0, 0, snapW, snapH),
                mipmapLevel: 0
            )
        }
        let cgImage = try makeCGImage(bgraPixels: pixels, width: snapW, height: snapH, bytesPerRow: bytesPerRow)

        // Read back the cell grid for TXT/SVG export.
        let cellBytesPerRow = cols * 4
        var cellPixels = [UInt8](repeating: 0, count: cellBytesPerRow * rows)
        cellPixels.withUnsafeMutableBytes { ptr in
            snapDownTex.getBytes(
                ptr.baseAddress!,
                bytesPerRow: cellBytesPerRow,
                from: MTLRegionMake2D(0, 0, cols, rows),
                mipmapLevel: 0
            )
        }
        var glyphIndices = [Int](repeating: 0, count: cols * rows)
        var cellColors = [SIMD3<Float>](repeating: .zero, count: cols * rows)
        var cellHexColors = [String](repeating: "#000000", count: cols * rows)
        let charCount = max(1, atlas.glyphCount)
        for j in 0..<rows {
            for i in 0..<cols {
                let off = (j * cols + i) * 4
                let r = Float(cellPixels[off + 0]) / 255.0
                let g = Float(cellPixels[off + 1]) / 255.0
                let b = Float(cellPixels[off + 2]) / 255.0
                let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
                let adjusted = min(max((lum - 0.5) * contrast + 0.5 + brightness, 0), 1)
                let idx = min(charCount - 1, max(0, Int(adjusted * Float(charCount - 1))))
                glyphIndices[j * cols + i] = idx
                cellColors[j * cols + i] = SIMD3(r, g, b)
                cellHexColors[j * cols + i] = String(
                    format: "#%02X%02X%02X",
                    Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255))
                )
            }
        }

        return Snapshot(
            image: cgImage,
            cols: cols,
            rows: rows,
            glyphIndices: glyphIndices,
            cellColors: cellColors,
            cellHexColors: cellHexColors,
            presetName: preset.name,
            presetID: preset.id,
            charSet: preset.charSet,
            date: Date()
        )
    }

    private func makeCGImage(bgraPixels: [UInt8], width: Int, height: Int, bytesPerRow: Int) throws -> CGImage {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo: UInt32 = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let provider = CGDataProvider(data: Data(bgraPixels) as CFData) else {
            throw SnapshotError.commandFailed
        }
        guard let cg = CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: cs,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        ) else { throw SnapshotError.commandFailed }
        return cg
    }
}

private struct TrailParams {
    var decay: Float
}

private struct SnapshotDownsampleParams {
    var cropOriginX: UInt32
    var cropOriginY: UInt32
    var cropWidth:   UInt32
    var cropHeight:  UInt32
    var outputCols:  UInt32
    var outputRows:  UInt32
    var mirrored:    UInt32
}

private struct SnapshotAsciiParams {
    var cellSize:      UInt32
    var atlasCols:     UInt32
    var atlasRows:     UInt32
    var atlasCellSize: UInt32
    var charCount:     UInt32
    var outputWidth:   UInt32
    var outputHeight:  UInt32
    var fxFlags:       UInt32
    var time:          Float
    var brightness:    Float
    var contrast:      Float
    var colorMix:      Float
    var gamma:         Float
    var grainStrength: Float
    var edgeStrength:  Float
    var reserved0:     Float
    var fgColor:       SIMD4<Float>
    var bgColor:       SIMD4<Float>
    var accentColor:   SIMD4<Float>
}

private struct DownsampleParams {
    var cropOriginX: UInt32
    var cropOriginY: UInt32
    var cropWidth:   UInt32
    var cropHeight:  UInt32
    var outputCols:  UInt32
    var outputRows:  UInt32
    var mirrored:    UInt32
}

/// Holds the per-frame recording payload across the GPU completion handler.
/// Marked `@unchecked Sendable` because we manage the CVPixelBuffer lifetime
/// manually (it lives in our private CVPixelBufferPool until the frame is
/// muxed into the asset writer).
private struct SendableFrame: @unchecked Sendable {
    let buffer: CVPixelBuffer
    let time: CMTime
    let sink: (CVPixelBuffer, CMTime) -> Void
}

private struct AsciiParams {
    var cellSize:      UInt32
    var atlasCols:     UInt32
    var atlasRows:     UInt32
    var atlasCellSize: UInt32
    var charCount:     UInt32
    var outputWidth:   UInt32
    var outputHeight:  UInt32
    var fxFlags:       UInt32
    var time:          Float
    var brightness:    Float
    var contrast:      Float
    var colorMix:      Float
    var gamma:         Float
    var grainStrength: Float
    var edgeStrength:  Float
    var reserved0:     Float
    var fgColor:       SIMD4<Float>
    var bgColor:       SIMD4<Float>
    var accentColor:   SIMD4<Float>
}
