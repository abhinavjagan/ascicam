# AsciCam — Architecture

This document describes how AsciCam is wired together internally: the threading model, the three‑pass Metal render pipeline, the capture and recording flow, persistence, and a complete file‑by‑file walkthrough.

If you want a setup or build guide instead, see [README.md](README.md). For an exhaustive list of every framework and tool the app uses, see [TECH_STACK.md](TECH_STACK.md).

---

## 1. High-level data flow

```mermaid
flowchart TD
    AVSession["AVCaptureSession (video + audio)"]
    PixelBuffer["CVPixelBuffer (BGRA, ascicam.video queue)"]
    Latch["FrameLatch (single-slot, NSLock)"]
    Renderer["AsciiRenderer (MTKViewDelegate, main thread)"]
    Pass1["Pass 1 - downsampleKernel<br/>source -> 1 px per char cell"]
    Pass2["Pass 2 - asciiKernel<br/>luminance -> glyph -> FX"]
    Pass3["Pass 3 - motionTrailKernel (optional)"]
    Output["MTLTexture (output, .private, BGRA)"]
    MTKView["MTKView drawable<br/>(blit copy)"]
    Recorder["VideoRecorder<br/>(AVAssetWriter + adaptor)"]
    GIF["GifExporter (post-process MP4 to GIF)"]
    File["MP4 / MOV / GIF on disk"]

    AVSession --> PixelBuffer
    PixelBuffer --> Latch
    Latch --> Renderer
    Renderer --> Pass1 --> Pass2 --> Pass3 --> Output
    Output --> MTKView
    Output --> Recorder
    Recorder --> File
    Recorder --> GIF --> File
```

The render output that the user sees is the **same texture** that the video recorder records, so "what you see is what you save" is guaranteed by construction. Photo capture takes a parallel path that re‑runs the same two compute kernels at the user‑selected output resolution rather than at preview resolution.

---

## 2. Threading and concurrency model

The project is compiled with `SWIFT_STRICT_CONCURRENCY=complete` ([project.yml](project.yml) line 19), which means actor isolation must be explicit everywhere.

### Main actor

Anything that drives SwiftUI lives on `@MainActor`:

- [`AppState`](AsciCam/AsciCamApp.swift) — the single observable source of truth for the active preset, capture mode, format, aspect, resolution, frame rate, and slider values.
- [`CameraController`](AsciCam/Camera/CameraController.swift) — bridges the AVFoundation session to SwiftUI, owns the `AsciiRenderer`, and exposes `Status` and `isRecording` as `@Published` properties.
- [`CaptureCoordinator`](AsciCam/Export/CaptureCoordinator.swift) — orchestrates the photo and video capture flows and holds the active recorder.
- [`RecentsStore`](AsciCam/Storage/RecentsStore.swift) — persisted FileManager‑backed gallery, capped at 200 assets.

### Capture queues

`CameraSession` ([AsciCam/Camera/CameraSession.swift](AsciCam/Camera/CameraSession.swift)) owns three serial queues:

| Queue | Label | Purpose |
|-------|-------|---------|
| Session | `ascicam.session` (`.userInitiated`) | All `AVCaptureSession` mutation (`beginConfiguration` / `commitConfiguration`, input swap, audio attach/detach). |
| Video   | `ascicam.video` (`.userInteractive`)  | Sample‑buffer delivery for video frames. |
| Audio   | `ascicam.audio` (`.userInteractive`)  | Sample‑buffer delivery for the mic. |

The class is `@unchecked Sendable` because all its mutable state is funneled through `sessionQueue`.

### Bridging capture queues to the main actor

The capture callbacks must not touch `@MainActor` state. The flow is:

1. `captureOutput(_:didOutput:from:)` runs on `videoQueue` or `audioQueue`.
2. It calls into [`CameraController`](AsciCam/Camera/CameraController.swift) through `nonisolated` callbacks (`Self.rendererForCaptureCallbacks`, `Self.recorderRef()`).
3. The video frame is handed to `AsciiRenderer.submitFrame(_:)`, which pushes it through the lock‑guarded `FrameLatch` ([AsciCam/ASCII/FrameLatch.swift](AsciCam/ASCII/FrameLatch.swift)).
4. Audio sample buffers go directly to `VideoRecorder.consumeIfRunning(audio:sampleBuffer:)`.

The `RecorderHolder` enum at the bottom of [`CameraController.swift`](AsciCam/Camera/CameraController.swift) is a `nonisolated(unsafe)` static slot guarded by an `NSLock`. It exists because the recorder is set from `@MainActor` but read from non‑isolated capture queues, and Swift 6 strict concurrency wouldn't let us reach across actor boundaries any other way.

### Single-slot frame latch

The producer/consumer hand‑off uses a [single‑slot latch](AsciCam/ASCII/FrameLatch.swift):

```12:21:AsciCam/ASCII/FrameLatch.swift
final class FrameLatch: @unchecked Sendable {
    private let lock = NSLock()
    private var current: CVPixelBuffer?

    func submit(_ buffer: CVPixelBuffer) {
        lock.lock()
        current = buffer
        lock.unlock()
    }
```

The capture queue overwrites the latch on every frame. The render thread peeks the latest pixel buffer in `AsciiRenderer.draw(in:)`. There is no queue, no buffer pool to drain, and no chance of frame backlog — if the GPU falls behind, the oldest unconsumed frame is silently dropped. This is the right policy for a live preview: latency wins over completeness.

### GPU work

`AsciiRenderer` is `final ... NSObject, MTKViewDelegate, @unchecked Sendable`. It is constructed on the main thread and never reassigned. All `MTKView` callbacks (`mtkView(_:drawableSizeWillChange:)` and `draw(in:)`) run on the `MTKView` draw thread. The recording sink is reached through an `NSLock` so the main thread can install or remove it safely.

---

## 3. Three-pass Metal render pipeline

The two compute kernels are defined in [AsciCam/ASCII/AsciiKernel.metal](AsciCam/ASCII/AsciiKernel.metal). The Swift parameter structs that mirror the Metal structs live at the bottom of [AsciCam/ASCII/AsciiRenderer.swift](AsciCam/ASCII/AsciiRenderer.swift) and **must stay byte‑compatible** — they are uploaded with `setBytes(_:length:index:)` in `MemoryLayout<...>.size`.

### Pass 1 — `downsampleKernel`

- Each thread is responsible for one cell in a `cols × rows` output grid.
- Maps the cell back to a rectangle in the source pixel buffer using the `cropOriginX/Y/Width/Height` rectangle (which encodes the active aspect crop).
- Takes four bilinear samples in a 2×2 pattern and averages them. This is much cheaper than a full box filter and visibly noise‑free given how small the cells are (typically 8–32 px).
- Writes RGBA8 to a private `MTLTexture` of size `cols × rows`.

The crop rectangle is computed in `AsciiRenderer.computeOutputGeometry(source:drawable:)` for the live preview, and inline in `captureSnapshot(longEdgePixels:)` for the still‑photo path.

### Pass 2 — `asciiKernel`

For each output pixel, the kernel:

1. Looks up the cell color and luminance from the downsample texture.
2. Optionally amplifies edges by sampling neighbours (`edgeStrength > 0.001`).
3. Optionally adds spatiotemporal noise to the luminance pre‑quantization (`grainStrength > 0.001`).
4. Applies brightness, contrast, and gamma.
5. Maps luminance to a glyph index in the ramp.
6. Samples the [`GlyphAtlas`](AsciCam/ASCII/GlyphAtlas.swift) at the right sub‑cell coordinate.
7. Composites the glyph alpha over `bgColor`/`fgColor` (with optional source‑color blending via `colorMix`).
8. Layers the FX bits encoded in `fxFlags`:
   - `FX_INVERT` (1 << 7) — inverts the composite.
   - `FX_CHROMATIC` (1 << 3) — small per‑channel offset.
   - `FX_SCANLINES` (1 << 0) — luminance modulation by `sin(y * pi)`.
   - `FX_BLOOM` (1 << 1) — accent‑colored highlights via `smoothstep(0.5, 1.0, lum)`.
   - `FX_GRAIN` (1 << 2) — additive noise.
   - `FX_FLICKER` (1 << 5) — multiplicative jitter driven by `time` and a hash.
   - `FX_VIGNETTE` (1 << 4) — radial darkening.

The `FX_INVERT` bit is special: it is added to or removed from the preset's static flag set at runtime in `AsciiRenderer.effectiveFXFlags` based on the `appState.invert` toggle.

### Pass 3 — `motionTrailKernel` (optional)

When the active preset includes `FX_MOTION_TRAIL` (1 << 6), the renderer:

1. Allocates a private history texture matching the output texture.
2. Blends `current = max(current, history * decay)` (with `decay = 0.88`).
3. Blits the new output into the history texture for the next frame.

This is implemented by the `motionTrailKernel` plus a `MTLBlitCommandEncoder` in `AsciiRenderer.draw(in:)`. Only the **Code Rain** preset opts in by default, but any preset can enable it via the `fxFlags` field on [`Preset`](AsciCam/ASCII/Preset.swift).

### Final blit + recording

After the three passes, the renderer:

1. Blits the output texture into the `MTKView` drawable. The blit is sized to `min(outTex.size, drawableTex.size)`, so when the preview aspect doesn't fully cover the screen the remaining drawable area shows through with the `MTLClearColor` (black).
2. If a recording sink is installed, fetches a `CVPixelBuffer` from a private `CVPixelBufferPool`, blits the same output texture into it, and registers a `commandBuffer.addCompletedHandler` that calls the sink with the buffer and a host‑clock presentation time.

The `SendableFrame` struct ([AsciCam/ASCII/AsciiRenderer.swift](AsciCam/ASCII/AsciiRenderer.swift)) is the closure payload — it is `@unchecked Sendable` because `CVPixelBuffer` lifetime is managed by the recording pool, not by Swift.

---

## 4. Glyph atlas

[`GlyphAtlas`](AsciCam/ASCII/GlyphAtlas.swift) generates a single‑channel (`r8Unorm`) `MTLTexture` containing every glyph in a `CharSet` packed in a `cols × rows` grid (16 columns max).

- Base font: `Menlo-Bold` at 90% of the cell size.
- Cascade fallback list: `AppleSymbols`, `ArialUnicodeMS`, `STIXTwoMath-Regular`, `HiraginoSans-W3`, `PingFangSC-Regular`. This is what makes the Math, Greek, Katakana, Braille, and Hex character sets render correctly even when Menlo lacks the glyph.
- Each glyph is centered in its cell using `CTLineGetBoundsWithOptions(.useGlyphPathBounds)`.
- The atlas is rebuilt only when the active preset's `charSet.id` changes (`AsciiRenderer.ensureAtlas(for:)`).

The eleven character ramps are defined in [AsciCam/ASCII/CharSet.swift](AsciCam/ASCII/CharSet.swift): `classic`, `codeSyms`, `mathSyms`, `greekSyms`, `braille`, `katakanaCode`, `hexDump`, `binary`, `blockShade`, `dense`. The unit test `testCharRampsAreUsableLengths` in [AsciCamTests/AsciCamTests.swift](AsciCamTests/AsciCamTests.swift) asserts that each ramp has 2–512 glyphs.

---

## 5. Capture flows

### Photo capture

```mermaid
flowchart LR
    Tap["ShutterButton (photo mode)"]
    Coord["CaptureCoordinator.capturePhoto"]
    Snap["AsciiRenderer.captureSnapshot(longEdgePixels:)"]
    Export["StillExporter.write(snapshot:format:to:)"]
    Photos["PhotoLibraryWriter.saveImage(at:)"]
    Recents["RecentsStore.register(_:)"]

    Tap --> Coord --> Snap --> Export --> Photos
    Coord --> Recents
```

`AsciiRenderer.captureSnapshot(longEdgePixels:)`:

1. Re‑computes the crop rectangle for the active aspect at `longEdgePixels` long edge.
2. Runs the **same** two compute kernels as the live preview, but at the target output resolution.
3. Reads the output texture back to host memory with `MTLTexture.getBytes(...)`.
4. Reads the downsample texture back as well so the TXT and SVG exporters can recover the per‑cell glyph index and color.
5. Returns an `AsciiRenderer.Snapshot` containing a `CGImage`, the cols/rows, the glyph indices, the per‑cell `SIMD3<Float>` colors, and `#RRGGBB` color strings.

`StillExporter.write(snapshot:format:to:)`:

| Format | Path |
|--------|------|
| PNG    | `CGImageDestination` with `UTType.png`. |
| JPEG   | `CGImageDestination` with `UTType.jpeg` and quality 0.92. |
| TXT    | UTF‑8 grid of `snapshot.charSet.characters[snapshot.glyphIndices[...]]`, newline‑terminated rows. |
| SVG    | One `<text>` element per non‑space glyph at a 16‑px logical cell, with per‑cell `fill="#RRGGBB"` from `snapshot.cellHexColors`. Always wrapped in a black `<rect>` background. |

`PhotoLibraryWriter.saveImage(at:)` adds the file to the Camera Roll using `PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL:)` after `PermissionGate.ensurePhotoLibraryAddOnly()` returns either `.authorized` or `.limited`.

### Video capture

```mermaid
flowchart LR
    Start["CaptureCoordinator.startRecording"]
    Audio["camera.enableAudioForRecording (only if format != gif)"]
    Prep["VideoRecorder.prepare(Options)"]
    StartW["VideoRecorder.start"]
    Sink["renderer.setRecordingSink"]
    Append["appendRenderedFrame (GPU completion)"]
    Stop["CaptureCoordinator.stopRecording"]
    Finish["AVAssetWriter.finishWriting"]

    Start --> Audio --> Prep --> StartW --> Sink --> Append --> Stop --> Finish
```

[`VideoRecorder`](AsciCam/Camera/VideoRecorder.swift) wraps an `AVAssetWriter`. The video input is paired with an `AVAssetWriterInputPixelBufferAdaptor` configured for `kCVPixelFormatType_32BGRA` and `kCVPixelBufferMetalCompatibilityKey: true`, so it can ingest the renderer's output texture without an extra copy.

State transitions are guarded by `stateLock` so the `consumeIfRunning(audio:sampleBuffer:)` fast path on capture queues is race‑free.

The bitrate heuristic is intentionally simple:

```swift
let bpp: Double = (pixels >= 3840 * 2160) ? 0.10 : (pixels >= 1920 * 1080) ? 0.12 : 0.16
return Int(Double(pixels) * Double(fps) * bpp)
```

Bits per pixel decreases at higher resolutions because perceived quality scales sub‑linearly with pixel count, and ASCII content is far less detailed than a typical photographic frame.

### GIF post-processing

When the user picks GIF, the recorder writes a temporary MP4 to `FileManager.default.temporaryDirectory`. After the user stops recording, `CaptureCoordinator.stopRecording` calls [`GifExporter.convertMP4ToGIF`](AsciCam/Export/GifExporter.swift) which:

1. Loads the asset duration.
2. Caps the GIF at 6 seconds, 8–15 fps, and 480 px on the long edge.
3. Pulls each frame via `AVAssetImageGenerator.image(at:)` (zero tolerance).
4. Encodes each frame into a GIF via `CGImageDestination` with `kCGImagePropertyGIFDelayTime` and `kCGImagePropertyGIFLoopCount = 0` (loop forever).
5. Moves the result into `Documents/Captures/`, deletes the intermediate MP4.

These caps exist purely so the GIF stays within sane sizes for a chat or social share; users who want HQ should pick MP4 or MOV.

---

## 6. Persistence and gallery

### `RecentsStore`

[`RecentsStore`](AsciCam/Storage/RecentsStore.swift) lives at `Documents/Captures/`:

- Each capture is written to `Documents/Captures/ascicam_<timestamp>_<presetID>.<ext>`.
- An `index.json` (JSON, ISO 8601 dates) lists the files with `id`, `filename`, `kind`, `createdAt`, `presetName`, and `format`.
- Capped at **200** entries; older items are deleted from disk and dropped from the index.
- All mutation runs on `@MainActor`; deletions remove the file via `FileManager`.
- Files saved into `Photos` via `PHAssetCreationRequest` are independent — deleting from AsciCam does not touch the Photos library.

### `ThumbnailLoader`

[`ThumbnailLoader`](AsciCam/Storage/ThumbnailLoader.swift) is an `actor` with a 64‑entry LRU cache keyed by `CapturedAsset.id`:

- Photos: `CGImageSourceCreateThumbnailAtIndex` at `max(width, height) × 3` pixels (covers Retina@3x).
- Videos: `AVAssetImageGenerator.image(at: 0.1s)`.
- TXT and SVG: a stylized placeholder tile (`UIGraphicsImageRenderer`) is drawn off‑main on `Task.detached(priority: .utility)` because the formats have no native raster preview.

The cache is invalidated explicitly via `invalidate(_:)` when the user deletes an asset from `DetailView`.

---

## 7. Permissions state machine

[`PermissionGate`](AsciCam/Camera/PermissionGate.swift) is a thin `@MainActor` wrapper around the three permission APIs:

| Permission | API |
|------------|-----|
| Camera     | `AVCaptureDevice.authorizationStatus(for: .video)` + `AVCaptureDevice.requestAccess(for: .video)` |
| Microphone | `AVCaptureDevice.authorizationStatus(for: .audio)` + `AVCaptureDevice.requestAccess(for: .audio)` |
| Photos (add only) | `PHPhotoLibrary.authorizationStatus(for: .addOnly)` + `PHPhotoLibrary.requestAuthorization(for: .addOnly)` |

The flows:

- **Camera** is requested in `CameraController.start()` (called from `RootView.task`). On `.denied` the UI swaps to `DeniedView` ([AsciCam/UI/CameraView.swift](AsciCam/UI/CameraView.swift)) with a deep link to `UIApplication.openSettingsURLString`.
- **Microphone** is requested only when `CaptureCoordinator.startRecording` is about to record an MP4 or MOV (GIF flow skips it).
- **Photos add‑only** is requested by `PhotoLibraryWriter.saveImage` / `saveVideo` the first time a capture is saved.

This staggered, lazy request pattern is deliberate: it satisfies App Store Review Guideline 5.1.1(ii) (justify each permission at the moment of need, not all up‑front).

---

## 8. Aspect, resolution, and frame rate math

[`AspectRatio`](AsciCam/App/Types.swift) supports `9:16`, `1:1`, `4:5`, `4:3`, and `16:9`. Its `widthOverHeight` property feeds:

- The preview crop rectangle (`AsciiRenderer.computeOutputGeometry`).
- The snapshot crop (`AsciiRenderer.captureSnapshot`).
- The video recording dimensions (`CaptureCoordinator.videoDimensions(longEdge:aspect:)`).

[`ResolutionTier`](AsciCam/App/Types.swift) maps `720p`, `1080p`, `4K` to long‑edge pixel counts (1280, 1920, 3840). This is the long edge of whichever side is longer for the chosen aspect, so a `4K` 9:16 capture is `2160 × 3840` and a `4K` 16:9 capture is `3840 × 2160`.

[`FrameRate`](AsciCam/App/Types.swift) is `24 / 30 / 60` fps. The recorder applies it via `AVVideoExpectedSourceFrameRateKey` and `AVVideoMaxKeyFrameIntervalKey`, but the GPU‑side capture rate is always whatever `MTKView` is producing (typically 60 fps on modern iPhones).

The full output dimensions are recomputed every recording — `CaptureCoordinator.startRecording` rounds the longer edge down to the nearest multiple of the active glyph cell size so the recorder's output texture aligns cleanly with the ASCII grid.

---

## 9. Module inventory

| Area     | File | Role |
|----------|------|------|
| App      | [AsciCam/AsciCamApp.swift](AsciCam/AsciCamApp.swift) | `@main`, `AppState`, `Color.asRGBColor` helper. |
| App      | [AsciCam/App/RootView.swift](AsciCam/App/RootView.swift) | Main camera screen layout; corner pills; brand header; recording pill. |
| App      | [AsciCam/App/Theme.swift](AsciCam/App/Theme.swift) | App surface color (only). |
| App      | [AsciCam/App/Types.swift](AsciCam/App/Types.swift) | `CaptureMode`, `StillFormat`, `VideoFormat`, `AspectRatio`, `ResolutionTier`, `FrameRate`, `CapturedAsset`. |
| Camera   | [AsciCam/Camera/CameraSession.swift](AsciCam/Camera/CameraSession.swift) | `AVCaptureSession` lifecycle; back/front swap; audio attach. |
| Camera   | [AsciCam/Camera/CameraController.swift](AsciCam/Camera/CameraController.swift) | `ObservableObject` wrapping the session; renderer ownership; `RecorderHolder`. |
| Camera   | [AsciCam/Camera/PermissionGate.swift](AsciCam/Camera/PermissionGate.swift) | Camera / mic / photos permission flow. |
| Camera   | [AsciCam/Camera/VideoRecorder.swift](AsciCam/Camera/VideoRecorder.swift) | `AVAssetWriter` + pixel‑buffer adaptor; bitrate heuristic. |
| ASCII    | [AsciCam/ASCII/AsciiKernel.metal](AsciCam/ASCII/AsciiKernel.metal) | The two compute kernels + motion trail kernel. |
| ASCII    | [AsciCam/ASCII/AsciiRenderer.swift](AsciCam/ASCII/AsciiRenderer.swift) | `MTKViewDelegate` driving the pipeline; snapshot path. |
| ASCII    | [AsciCam/ASCII/GlyphAtlas.swift](AsciCam/ASCII/GlyphAtlas.swift) | Core Text → `MTLTexture` glyph atlas with cascade fallback. |
| ASCII    | [AsciCam/ASCII/CharSet.swift](AsciCam/ASCII/CharSet.swift) | The ten character ramps. |
| ASCII    | [AsciCam/ASCII/Preset.swift](AsciCam/ASCII/Preset.swift) | The eleven curated presets, `FXFlags`, `RGBColor`. |
| ASCII    | [AsciCam/ASCII/FrameLatch.swift](AsciCam/ASCII/FrameLatch.swift) | Producer/consumer single‑slot frame hand‑off. |
| UI       | [AsciCam/UI/CameraView.swift](AsciCam/UI/CameraView.swift) | `MTKView` `UIViewRepresentable` and denied / failed states. |
| UI       | [AsciCam/UI/PresetCarousel.swift](AsciCam/UI/PresetCarousel.swift) | Bottom preset picker with auto‑scroll. |
| UI       | [AsciCam/UI/ControlsBar.swift](AsciCam/UI/ControlsBar.swift) | Mode pill, shutter, gallery thumbnail, format badge. |
| UI       | [AsciCam/UI/FormatSheet.swift](AsciCam/UI/FormatSheet.swift) | Aspect / resolution / fps / file format picker. |
| UI       | [AsciCam/UI/AdjustmentsSheet.swift](AsciCam/UI/AdjustmentsSheet.swift) | Density / tone / texture / palette / preview sliders. |
| UI       | [AsciCam/UI/GalleryView.swift](AsciCam/UI/GalleryView.swift) | Recents grid. |
| UI       | [AsciCam/UI/DetailView.swift](AsciCam/UI/DetailView.swift) | Asset preview, share, delete; TXT and SVG inline rasterizer. |
| UI       | [AsciCam/UI/SettingsView.swift](AsciCam/UI/SettingsView.swift) | About / privacy / contact. |
| Export   | [AsciCam/Export/StillExporter.swift](AsciCam/Export/StillExporter.swift) | PNG / JPEG / TXT / SVG writers. |
| Export   | [AsciCam/Export/GifExporter.swift](AsciCam/Export/GifExporter.swift) | MP4 → GIF post‑processor. |
| Export   | [AsciCam/Export/PhotoLibrary.swift](AsciCam/Export/PhotoLibrary.swift) | `PHPhotoLibrary` add‑only saver. |
| Export   | [AsciCam/Export/CaptureCoordinator.swift](AsciCam/Export/CaptureCoordinator.swift) | Orchestrates photo + video flows. |
| Storage  | [AsciCam/Storage/RecentsStore.swift](AsciCam/Storage/RecentsStore.swift) | FileManager‑backed gallery, JSON index, 200‑item cap. |
| Storage  | [AsciCam/Storage/ThumbnailLoader.swift](AsciCam/Storage/ThumbnailLoader.swift) | Actor‑isolated thumbnail cache. |
| Privacy  | [AsciCam/Info.plist](AsciCam/Info.plist) | Purpose strings. |
| Privacy  | [AsciCam/PrivacyInfo.xcprivacy](AsciCam/PrivacyInfo.xcprivacy) | Privacy Manifest. |
| Resources | [AsciCam/Resources/Assets.xcassets/](AsciCam/Resources/Assets.xcassets) | App icon (Light / Dark / Tinted) + accent / launch colors. |
| Tools    | [tools/make_icons.swift](tools/make_icons.swift) | Stand‑alone Core Text icon renderer. |
| Tests    | [AsciCamTests/AsciCamTests.swift](AsciCamTests/AsciCamTests.swift) | XCTest assertions on ramps, presets, and aspect math. |
| Build    | [project.yml](project.yml) | XcodeGen project definition (generates `AsciCam.xcodeproj`). |

For per‑framework details (which APIs each file actually depends on), see [TECH_STACK.md](TECH_STACK.md).
