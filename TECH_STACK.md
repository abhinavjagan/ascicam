# AsciCam — Technology Stack

This document is an exhaustive catalogue of every language, framework, codec, build setting, entitlement, and privacy declaration AsciCam relies on. Pair it with [ARCHITECTURE.md](ARCHITECTURE.md) for the file‑by‑file walkthrough and [README.md](README.md) for the setup and build commands.

The headline answer to "what is this app written in?" is: **Swift 5.10 + Metal Shading Language**, talking to **Apple's stock platform frameworks only**, with **zero third‑party dependencies**. Everything below expands on that.

---

## 1. Languages

| Language | Version | Files | Purpose |
|----------|---------|-------|---------|
| Swift | **5.10** (set by `SWIFT_VERSION` in [project.yml](project.yml) line 15) | All non‑shader source files in `AsciCam/`, `AsciCamTests/`, and `tools/` | Application code, UI, capture, export. |
| Metal Shading Language | Metal 3.0+ (compiled by Xcode 16's Metal toolchain) | [AsciCam/ASCII/AsciiKernel.metal](AsciCam/ASCII/AsciiKernel.metal) | The two compute kernels (`downsampleKernel`, `asciiKernel`) plus `motionTrailKernel`. |
| Property List XML (`.plist`) | — | [AsciCam/Info.plist](AsciCam/Info.plist), [AsciCam/PrivacyInfo.xcprivacy](AsciCam/PrivacyInfo.xcprivacy), [AsciCam/AsciCam-iOS.entitlements](AsciCam/AsciCam-iOS.entitlements), [AsciCam/AsciCam-Catalyst.entitlements](AsciCam/AsciCam-Catalyst.entitlements) | Bundle metadata, purpose strings, privacy manifest, entitlements. |
| YAML | — | [project.yml](project.yml) | XcodeGen project definition. |
| Markdown | — | This file plus [README.md](README.md), [ARCHITECTURE.md](ARCHITECTURE.md), and `docs/`. | Project documentation. |

Strict concurrency is enforced for the entire Swift codebase via `SWIFT_STRICT_CONCURRENCY=complete` in [project.yml](project.yml).

---

## 2. Build and tooling

| Tool | Version | Why |
|------|---------|-----|
| **Xcode** | 16.0 or later (`options.xcodeVersion: "16.0"` in [project.yml](project.yml)) | Build system, simulator, signing, debugger. |
| **Swift compiler** | Bundled with Xcode 16 | Swift 5.10 sources. |
| **Metal toolchain** | Bundled (downloaded once via `xcodebuild -downloadComponent MetalToolchain`) | Compiles `AsciiKernel.metal` into the default `.metallib`. |
| **XcodeGen** | 2.38+ | Generates `AsciCam.xcodeproj` from [project.yml](project.yml). The project file is **not** committed; it is regenerated on every checkout. |
| **xcodebuild** | Bundled | CLI build/test entry point. See [README.md § CLI build / test](README.md#cli-build--test). |
| **XCTest** | Bundled | The single unit test target [AsciCamTests](AsciCamTests). |
| **Homebrew** (recommended host setup) | Latest | `brew install xcodegen`. |

There is no `Package.swift`, no `Podfile`, no `Cartfile`, no `node_modules`. The only third‑party tool the host machine touches is XcodeGen, which is a build‑time helper and is not embedded in the shipped app.

### Build configurations

| Config | Optimization | Compilation mode | Validate product |
|--------|--------------|------------------|------------------|
| Debug   | `-Onone` (default) | Incremental | No |
| Release | `-O` (`SWIFT_OPTIMIZATION_LEVEL=-O`) | Whole module (`SWIFT_COMPILATION_MODE=wholemodule`) | `VALIDATE_PRODUCT=YES` |

Both configs share these base settings (from `settings.base` in [project.yml](project.yml)):

| Setting | Value | Why |
|---------|-------|-----|
| `SWIFT_VERSION` | `5.10` | Pin Swift dialect. |
| `MARKETING_VERSION` | `1.0.0` | App Store version string. |
| `CURRENT_PROJECT_VERSION` | `1` | Bundle build number. |
| `ENABLE_USER_SCRIPT_SANDBOXING` | `YES` | Apple’s build‑script sandboxing. |
| `SWIFT_STRICT_CONCURRENCY` | `complete` | Catch every actor/sendable hole at compile time. |
| `ENABLE_MODULE_VERIFIER` | `YES` | Detect ABI/module mismatches. |
| `CLANG_ENABLE_OBJC_ARC` | `YES` | ARC for the (small) Obj‑C interop surface. |
| `GCC_TREAT_WARNINGS_AS_ERRORS` | `NO` | Avoid warning‑driven build breakage in CI. |
| `SWIFT_TREAT_WARNINGS_AS_ERRORS` | `NO` | Same rationale. |
| `DEAD_CODE_STRIPPING` | `YES` | Smaller binary; dead symbols stripped. |

App‑target settings of note (from `targets.AsciCam.settings.base`):

| Setting | Value |
|---------|-------|
| `PRODUCT_BUNDLE_IDENTIFIER` | `com.abhinav.ascicam` |
| `TARGETED_DEVICE_FAMILY` | `1,2,6` (iPhone, iPad, Mac Catalyst) |
| `SUPPORTED_PLATFORMS` | `iphoneos iphonesimulator macosx` |
| `SUPPORTS_MACCATALYST` | `YES` |
| `SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD` | `NO` |
| `DERIVE_MACCATALYST_PRODUCT_BUNDLE_IDENTIFIER` | `NO` |
| `ASSETCATALOG_COMPILER_APPICON_NAME` | `AppIcon` |
| `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME` | `AccentColor` |
| `ENABLE_PREVIEWS` | `YES` (SwiftUI previews) |
| `ENABLE_HARDENED_RUNTIME` | `YES` (Catalyst hardening) |
| `MTL_ENABLE_DEBUG_INFO` | `NO` (release flag for Metal — suppresses shader debug info) |
| `MTL_FAST_MATH` | `YES` (relaxed floating‑point ordering — fine for the visual kernel) |
| `CODE_SIGN_STYLE` | `Automatic` |
| `CODE_SIGN_ENTITLEMENTS` | `AsciCam/AsciCam-iOS.entitlements` |
| `CODE_SIGN_ENTITLEMENTS[sdk=macosx*]` | `AsciCam/AsciCam-Catalyst.entitlements` |

---

## 3. Targets and platforms

| Target | Platform | Deployment target | Notes |
|--------|----------|-------------------|-------|
| `AsciCam` | iOS / iPadOS / Mac Catalyst | iOS 17.0 | Universal app (`TARGETED_DEVICE_FAMILY=1,2,6`). Requires `arm64` and `metal`. |
| `AsciCamTests` | iOS | iOS 17.0 | XCTest bundle, depends on the app target. |

The schemes (in [project.yml](project.yml) `schemes.AsciCam`):

- `run.config = Debug`
- `test.config = Debug`, runs `AsciCamTests`
- `archive.config = Release`

UI orientation, status bar, and scene configuration are pinned in [AsciCam/Info.plist](AsciCam/Info.plist):

- iPhone: portrait only.
- iPad: portrait + portrait‑upside‑down + landscape‑left + landscape‑right.
- `UIRequiresFullScreen = false` (Stage Manager‑friendly on iPad).
- `UIStatusBarHidden = true`, `UIUserInterfaceStyle = Dark`.
- Required device capabilities: `arm64`, `metal`.

---

## 4. Apple frameworks

Every framework AsciCam imports is part of the Apple SDK; nothing is brought in via SwiftPM, CocoaPods, or Carthage.

### SwiftUI

The entire view hierarchy is SwiftUI (no `UIHostingController` shenanigans).

- `App`, `Scene`, `WindowGroup`, `@StateObject`, `@EnvironmentObject`, `@Published`, `@Environment(\.dismiss)` — used in [AsciCam/AsciCamApp.swift](AsciCam/AsciCamApp.swift) and every view.
- `ZStack`, `VStack`, `HStack`, `LazyVGrid`, `ScrollViewReader`, `Spacer`, `Capsule`, `RoundedRectangle`, `LinearGradient`, `Image` — layout primitives in [AsciCam/UI/](AsciCam/UI).
- `NavigationStack`, `Toolbar`, `Form`, `Section`, `Picker(...).pickerStyle(.segmented)`, `Toggle`, `Slider`, `ColorPicker(supportsOpacity: false)`, `Button(role: .destructive)`, `Link`, `Label` — sheets and pickers in [AsciCam/UI/FormatSheet.swift](AsciCam/UI/FormatSheet.swift), [AsciCam/UI/AdjustmentsSheet.swift](AsciCam/UI/AdjustmentsSheet.swift), [AsciCam/UI/SettingsView.swift](AsciCam/UI/SettingsView.swift).
- `.sheet(isPresented:)`, `.sheet(item:)`, `.confirmationDialog(...)`, `.task { }`, `.onChange(of:)`, `.preferredColorScheme(.dark)`, `.persistentSystemOverlays(.hidden)`, `.statusBarHidden(true)`, `.scrollContentBackground(.hidden)` — modifiers used widely.
- `Timer.publish(...)` for the recording timer in `RecordingPill` ([AsciCam/App/RootView.swift](AsciCam/App/RootView.swift)).

### UIKit interop

UIKit is reached only where SwiftUI doesn't yet ship an equivalent or where we need a low‑level handle:

- `UIViewRepresentable` for embedding `MTKView` ([AsciCam/UI/CameraView.swift](AsciCam/UI/CameraView.swift)) and `UIActivityViewController` ([`ShareSheet` in DetailView](AsciCam/UI/DetailView.swift)).
- `UIImpactFeedbackGenerator(style: .heavy)` and `UISelectionFeedbackGenerator()` for haptics in [AsciCam/UI/ControlsBar.swift](AsciCam/UI/ControlsBar.swift) and [AsciCam/UI/PresetCarousel.swift](AsciCam/UI/PresetCarousel.swift).
- `UIApplication.openSettingsURLString` to deep‑link into the Settings app from the camera‑denied state and from the Settings sheet.
- `UIColor`, `UIFont.monospacedSystemFont(...)`, `UIGraphicsImageRenderer` for thumbnail and TXT/SVG inline rasterization ([AsciCam/Storage/ThumbnailLoader.swift](AsciCam/Storage/ThumbnailLoader.swift), [AsciCam/UI/DetailView.swift](AsciCam/UI/DetailView.swift)).

### Metal + MetalKit

The GPU pipeline is hand‑rolled in Metal compute (no `MPS`, no `CIFilter`).

- `MTLCreateSystemDefaultDevice`, `MTLDevice.makeCommandQueue`, `MTLDevice.makeDefaultLibrary`, `MTLDevice.makeTexture(descriptor:)`, `MTLDevice.makeComputePipelineState(function:)`.
- `MTLLibrary.makeFunction(name:)` for the three kernels.
- `MTLComputeCommandEncoder` for kernel dispatch (`dispatchThreadgroups(_:threadsPerThreadgroup:)`).
- `MTLBlitCommandEncoder` for copying the output texture into the drawable and into recording pixel buffers.
- `MTLTextureDescriptor.texture2DDescriptor(...)` with `.bgra8Unorm`, `.rgba8Unorm`, and `.r8Unorm` formats.
- `MTLClearColor`, `MTLRegionMake2D`, `MTLOrigin`, `MTLSize`.
- `MTKView` (with `framebufferOnly = false` so the drawable can be the destination of a blit) and `MTKViewDelegate`.

The renderer keeps a `CVMetalTextureCache` so it can wrap the camera's `CVPixelBuffer` as an `MTLTexture` zero‑copy.

### AVFoundation

- `AVCaptureSession`, `AVCaptureDevice`, `AVCaptureDevice.DiscoverySession`, `AVCaptureDeviceInput`, `AVCaptureVideoDataOutput`, `AVCaptureAudioDataOutput`, `AVCaptureConnection`, `AVCaptureSession.Preset.high`.
- `AVCaptureDevice.authorizationStatus(for:)` / `requestAccess(for:)` for camera + mic.
- `AVAssetWriter`, `AVAssetWriterInput`, `AVAssetWriterInputPixelBufferAdaptor`.
- `AVURLAsset`, `AVAssetImageGenerator` for video thumbnailing and GIF frame extraction.
- `AVPlayer` (used through `AVKit.VideoPlayer` in [AsciCam/UI/DetailView.swift](AsciCam/UI/DetailView.swift)).
- Codec keys: `AVVideoCodecType.h264`, `AVVideoCodecType.hevc`, `AVFormatIDKey: kAudioFormatMPEG4AAC`, plus `AVVideoAverageBitRateKey`, `AVVideoExpectedSourceFrameRateKey`, `AVVideoMaxKeyFrameIntervalKey`.

### AVKit

- `VideoPlayer(player:)` for the in‑app playback UI.

### Core Media and Core Video

- `CMSampleBuffer`, `CMSampleBufferGetImageBuffer`, `CMTime`, `CMTimeGetSeconds`, `CMClockGetTime(CMClockGetHostTimeClock())`.
- `CVPixelBuffer`, `CVPixelBufferPool`, `CVPixelBufferPoolCreate`, `CVPixelBufferPoolCreatePixelBuffer`, `CVPixelBufferGetWidth/Height`, pixel‑format constants `kCVPixelFormatType_32BGRA`.
- `CVMetalTextureCacheCreate`, `CVMetalTextureCacheCreateTextureFromImage`, `CVMetalTextureGetTexture` for the zero‑copy GPU bridge.

### Core Graphics + Core Text

- Core Graphics: `CGContext`, `CGColorSpace`, `CGImage`, `CGImageDestination*`, `CGDataProvider`, `CGRect`, `CGSize`, `CGPoint`, `CGGradient` (in [tools/make_icons.swift](tools/make_icons.swift)).
- Core Text: `CTFont`, `CTFontCreateWithName`, `CTFontDescriptor`, `CTFontDescriptorCreateCopyWithAttributes`, `CTLine`, `CTLineCreateWithAttributedString`, `CTLineGetBoundsWithOptions(.useGlyphPathBounds)`, `CTLineDraw`, `kCTFontCascadeListAttribute`, `kCTForegroundColorFromContextAttributeName`. The cascade list lets the glyph atlas fall back through `AppleSymbols`, `ArialUnicodeMS`, `STIXTwoMath-Regular`, `HiraginoSans-W3`, `PingFangSC-Regular`. See [AsciCam/ASCII/GlyphAtlas.swift](AsciCam/ASCII/GlyphAtlas.swift).

### Image I/O + UniformTypeIdentifiers

- `CGImageDestinationCreateWithURL`, `CGImageDestinationAddImage`, `CGImageDestinationFinalize`, `CGImageDestinationSetProperties` for raster encoding ([AsciCam/Export/StillExporter.swift](AsciCam/Export/StillExporter.swift), [AsciCam/Export/GifExporter.swift](AsciCam/Export/GifExporter.swift)).
- `CGImageSourceCreateWithURL`, `CGImageSourceCreateThumbnailAtIndex`, `kCGImageSourceThumbnailMaxPixelSize`, `kCGImageSourceCreateThumbnailFromImageAlways`, `kCGImageSourceCreateThumbnailWithTransform` for thumbnails ([AsciCam/Storage/ThumbnailLoader.swift](AsciCam/Storage/ThumbnailLoader.swift)).
- GIF properties: `kCGImagePropertyGIFDictionary`, `kCGImagePropertyGIFDelayTime`, `kCGImagePropertyGIFUnclampedDelayTime`, `kCGImagePropertyGIFLoopCount`.
- `UTType.png`, `UTType.jpeg`, `UTType.gif` for content‑type identifiers.

### Photos

- `PHPhotoLibrary.shared()`, `PHPhotoLibrary.authorizationStatus(for: .addOnly)`, `PHPhotoLibrary.requestAuthorization(for: .addOnly)`, `PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL:)`, `PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL:)`, `PHAuthorizationStatus`. See [AsciCam/Camera/PermissionGate.swift](AsciCam/Camera/PermissionGate.swift) and [AsciCam/Export/PhotoLibrary.swift](AsciCam/Export/PhotoLibrary.swift).
- The app uses **add‑only** access; it never reads existing assets.

### Logging

`os.Logger` with the subsystem `com.abhinav.ascicam`:

- Category `capture` in [AsciCam/Export/CaptureCoordinator.swift](AsciCam/Export/CaptureCoordinator.swift).
- Category `recents` in [AsciCam/Storage/RecentsStore.swift](AsciCam/Storage/RecentsStore.swift).

All logged values use `privacy: .public` only for already‑public strings (error descriptions); no PII or user content is logged.

### Foundation, Combine, simd, QuartzCore

- Foundation: `URL`, `Data`, `FileManager`, `JSONDecoder`/`JSONEncoder` (with `.iso8601` strategies), `UUID`, `Date`, `DateFormatter`, `Bundle`, `NSLock`, `Task`, `withCheckedThrowingContinuation`.
- Combine: `ObservableObject` (used heavily for `AppState`, `CameraController`, `CaptureCoordinator`, `RecentsStore`).
- simd: `SIMD3<Float>`, `SIMD4<Float>` for the kernel parameter structs and per‑cell color arrays.
- QuartzCore: `CACurrentMediaTime()` for the FX `time` value passed to the shader.

---

## 5. Entitlements

Two entitlements files cover the iOS / Catalyst split.

### iOS — [AsciCam/AsciCam-iOS.entitlements](AsciCam/AsciCam-iOS.entitlements)

```xml
<plist version="1.0">
<dict>
</dict>
</plist>
```

Empty by design: on iOS, camera, microphone, and photos access are controlled by `Info.plist` purpose strings + runtime `request` calls. There are no app groups, no iCloud containers, no push notifications, no special associated domains.

### Mac Catalyst — [AsciCam/AsciCam-Catalyst.entitlements](AsciCam/AsciCam-Catalyst.entitlements)

| Entitlement | Value | Why |
|-------------|-------|-----|
| `com.apple.security.app-sandbox` | `true` | Mac Catalyst hardened sandbox. |
| `com.apple.security.device.camera` | `true` | Camera access on macOS. |
| `com.apple.security.device.microphone` | `true` | Microphone access on macOS. |
| `com.apple.security.personal-information.photos-library` | `true` | Photos library access on macOS. |

`ENABLE_HARDENED_RUNTIME=YES` from [project.yml](project.yml) means that even on Mac Catalyst the runtime executes with the hardened protections enabled (no library validation bypass, no dyld injection unless explicitly opted in).

---

## 6. Privacy and compliance

### Purpose strings — [AsciCam/Info.plist](AsciCam/Info.plist)

| Key | Value (verbatim) |
|-----|------------------|
| `NSCameraUsageDescription` | "AsciCam uses the camera to turn what you see into live ASCII art so you can capture photos and videos in the app's retro digital style. Camera frames are processed only on your device and are never sent anywhere." |
| `NSMicrophoneUsageDescription` | "AsciCam uses the microphone to record sound for the videos you choose to capture. Audio is processed on your device only." |
| `NSPhotoLibraryAddUsageDescription` | "AsciCam saves the ASCII photos and videos you capture to your photo library so you can share or revisit them later." |

These are also embedded in [project.yml](project.yml) so the regenerated `Info.plist` keeps them.

### Privacy Manifest — [AsciCam/PrivacyInfo.xcprivacy](AsciCam/PrivacyInfo.xcprivacy)

| Key | Value | Meaning |
|-----|-------|---------|
| `NSPrivacyTracking` | `false` | We do not link user or device data to third‑party data for advertising or sharing. |
| `NSPrivacyTrackingDomains` | `[]` | No tracking domains contacted. |
| `NSPrivacyCollectedDataTypes` | `[]` | The app collects no data — period. |
| `NSPrivacyAccessedAPITypes` | (4 entries below) | Required‑reason API declarations. |

Required‑reason APIs declared:

| API category | Reason code | Why it's used here |
|--------------|-------------|---------------------|
| `NSPrivacyAccessedAPICategoryFileTimestamp` | `C617.1` | Display files (the in‑app gallery) to the user, who created them. |
| `NSPrivacyAccessedAPICategoryDiskSpace` | `E174.1` | Display free disk space when relevant for capture. |
| `NSPrivacyAccessedAPICategorySystemBootTime` | `35F9.1` | Time elapsed measurements via `mach_absolute_time` / `CACurrentMediaTime` for performance metrics and FX animation. |

### App Store privacy questionnaire

Both top‑level questions ("Do you collect data?" and "Do you use third‑party SDKs?") answer **No**. See [docs/AppStoreSubmission.md](docs/AppStoreSubmission.md) section 5 for the complete pre‑filled answers.

### App Transport Security

No ATS exceptions. The app makes no network requests at runtime; the only outbound URLs are `mailto:` and `https://` links the user explicitly taps in the Settings sheet, which open in the system Mail / browser.

---

## 7. File formats produced

| Format | Encoder | Source code | Notes |
|--------|---------|-------------|-------|
| **PNG** | `CGImageDestination` (`UTType.png`) | [AsciCam/Export/StillExporter.swift](AsciCam/Export/StillExporter.swift) | Lossless raster of the rendered ASCII frame. |
| **JPEG** | `CGImageDestination` (`UTType.jpeg`, quality `0.92`) | Same | Smaller, easier to share. |
| **TXT** | UTF‑8 string write | Same | Pure text grid, newline‑separated rows; can be pasted anywhere. |
| **SVG** | Hand‑emitted XML, one `<text>` per glyph | Same | Vector output; per‑cell `fill="#RRGGBB"` recovered from the downsample texture. Always wrapped in a black `<rect>` background. |
| **MP4** | `AVAssetWriter` with `AVVideoCodecType.h264` and AAC audio (`kAudioFormatMPEG4AAC`, 44.1 kHz, 96 kbps stereo) | [AsciCam/Camera/VideoRecorder.swift](AsciCam/Camera/VideoRecorder.swift) | Broadest playback support. |
| **MOV** | `AVAssetWriter` with `AVVideoCodecType.hevc` and AAC audio (same settings) | Same | Smaller files on devices that support HEVC. |
| **GIF** | Recorded as MP4, then frames extracted via `AVAssetImageGenerator`, then encoded with `CGImageDestination` (`UTType.gif`) | [AsciCam/Export/GifExporter.swift](AsciCam/Export/GifExporter.swift) | Capped to 6 s, 8–15 fps, 480 px on the long edge. Loops forever (`kCGImagePropertyGIFLoopCount = 0`). |

### Bitrate heuristic for video

Implemented in `VideoRecorder.estimatedBitrate(width:height:fps:)`:

- ≥ 4K (3840 × 2160): 0.10 bits per pixel × frame rate.
- ≥ 1080p (1920 × 1080): 0.12 bpp × frame rate.
- Below: 0.16 bpp × frame rate.

Bits per pixel decreases at higher resolutions because perceived quality scales sub‑linearly with pixel count and ASCII content is far less detailed than a typical photographic frame.

---

## 8. Resources

- App icon set: [AsciCam/Resources/Assets.xcassets/AppIcon.appiconset](AsciCam/Resources/Assets.xcassets/AppIcon.appiconset) with three 1024×1024 variants — Light (`AppIcon-1024.png`), Dark (`AppIcon-1024-Dark.png`), and Tinted (`AppIcon-1024-Tinted.png`). Regenerate via [tools/make_icons.swift](tools/make_icons.swift).
- Accent color: `AccentColor` (set as the global tint via `ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME`).
- Launch screen background: `LaunchBackground` (referenced from `UILaunchScreen.UIColorName` in [AsciCam/Info.plist](AsciCam/Info.plist)).

---

## 9. Testing

The single test target [AsciCamTests/AsciCamTests.swift](AsciCamTests/AsciCamTests.swift) uses **XCTest** (no Quick / Nimble / Swift Testing). The current assertions:

- `testCharRampsAreUsableLengths` — every `CharSet` has between 2 and 512 glyphs (atlas constraint).
- `testPresetIDsAreUnique` — no two presets share an `id` (so JSON persistence is unambiguous).
- `testAspectRatioInvariants` — `1:1` is square, portrait aspects are `< 1`, landscape aspects are `> 1`.

The Metal pipeline and capture flow are hard to unit‑test without a real GPU + camera, so they are validated manually on device. There are no UI tests.

---

## 10. External dependencies

**None.**

- No SwiftPM packages (`Package.resolved` is gitignored but never populated — confirm with `find . -name Package.swift`).
- No CocoaPods (`Podfile` does not exist).
- No Carthage (`Cartfile` does not exist).
- No vendored binary libraries.
- No analytics, crash reporting, or attribution SDKs (Firebase, Sentry, Bugsnag, Branch, Adjust, Mixpanel — none).
- No advertising SDKs.

The `tools/make_icons.swift` script also has zero third‑party imports — only Foundation, Core Graphics, Core Text, Image I/O, and UniformTypeIdentifiers.

The shipping `.app` bundle therefore has a fixed, auditable surface: Apple system frameworks plus the AsciCam compiled binary and its embedded `default.metallib`.

---

## 11. Quick framework cheat-sheet

| Concern | Apple framework AsciCam uses |
|---------|------------------------------|
| App lifecycle and UI | SwiftUI + UIKit (interop) |
| GPU compute and preview | Metal + MetalKit |
| Camera and audio capture | AVFoundation |
| Video container muxing | AVFoundation (`AVAssetWriter`) |
| Video playback | AVKit (`VideoPlayer`) |
| Pixel format bridging | Core Media + Core Video |
| Glyph rendering | Core Graphics + Core Text |
| Raster encoding | Image I/O + UniformTypeIdentifiers |
| GIF encoding | Image I/O |
| Photo library write | Photos (add‑only) |
| Logging | os.Logger |
| Concurrency | Swift Concurrency (actors, `@MainActor`, `Task`) + Combine `ObservableObject` |
| Time and animation | QuartzCore (`CACurrentMediaTime`) |
| Build | XcodeGen + xcodebuild + Metal toolchain |
| Tests | XCTest |

If you need a deeper trace of how these fit together at runtime, follow the data flow in [ARCHITECTURE.md](ARCHITECTURE.md).
