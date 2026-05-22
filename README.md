# AsciCam

A native iOS / iPadOS / Mac Catalyst camera app that turns the live camera feed into ASCII art via a Metal compute pipeline, then captures stills (PNG · JPEG · TXT · SVG) and videos (MP4 · MOV · GIF) in 11 curated effect presets.

- 100% on‑device — no network requests, no analytics, no accounts, no third‑party SDKs.
- Real‑time 60 fps preview through a 2‑pass Metal compute shader.
- 11 curated presets: Phosphor, Amber Term, Rust Oxide, Math Lab, Code Rain, Glitch Punk, Mono Press, Braille Dot, Hex Dump, Binary Noise, and Edge Dither.
- Stills: **PNG · JPEG · TXT · SVG**.
- Videos: **MP4 (H.264) · MOV (HEVC) · GIF**.
- Configurable aspect ratio (9:16, 1:1, 4:5, 4:3, 16:9), resolution (720p, 1080p, 4K), and frame rate (24 / 30 / 60 fps).
- Built end‑to‑end to pass App Store review on the first submission. See [docs/AppStoreSubmission.md](docs/AppStoreSubmission.md).

## Project documentation

This repository ships three top‑level Markdown files. Read them in this order:

| File | Read it for |
|------|-------------|
| [README.md](README.md) | Setup, build, run, and ship. (You are here.) |
| [ARCHITECTURE.md](ARCHITECTURE.md) | Internals — threading model, three‑pass Metal pipeline, capture and recording flow, persistence, and a file‑by‑file walkthrough. |
| [TECH_STACK.md](TECH_STACK.md) | Every language, framework, codec, build setting, entitlement, and privacy declaration the project relies on. |

The `docs/` folder contains submission‑oriented material:

- [docs/InstallOnIPhone.md](docs/InstallOnIPhone.md) — install on your own iPhone with a free Apple ID (Personal Team).
- [docs/AppStoreSubmission.md](docs/AppStoreSubmission.md) — App Store Connect checklist and reviewer notes.
- [docs/AppStoreCopy.md](docs/AppStoreCopy.md) — App Store description, keywords, and metadata.
- [docs/PrivacyPolicy.md](docs/PrivacyPolicy.md) — privacy policy text to host alongside the App Store listing.

## Requirements

| Requirement | Version |
|-------------|---------|
| macOS host  | macOS 14.0+ |
| Xcode       | 16.0 or later |
| iOS target  | iOS 17.0 or later (real device required for the live camera preview) |
| iPadOS      | 17.0 or later (v1.0 ships portrait-only on iPad; landscape is on the v1.1 backlog) |
| Mac Catalyst | macOS 14.0 or later |
| Swift       | 5.10 (set via `SWIFT_VERSION` in [project.yml](project.yml)) |
| [XcodeGen](https://github.com/yonaskolb/XcodeGen) | 2.38+ — used to regenerate `AsciCam.xcodeproj` from [project.yml](project.yml). |

## First-time host setup

```bash
# 1. Make sure the Xcode 16 command line tools are selected.
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer

# 2. Download Apple's Metal toolchain (required to compile AsciiKernel.metal).
xcodebuild -downloadComponent MetalToolchain

# 3. Install XcodeGen (Homebrew is the easiest path).
brew install xcodegen
```

The `AsciCam.xcodeproj` directory is **not** committed to source control — it is regenerated from [project.yml](project.yml) on every checkout. The same goes for the local `build/` directory used by `xcodebuild`.

## Generate the Xcode project and open it

```bash
xcodegen generate
open AsciCam.xcodeproj
```

In Xcode, pick an iPhone or iPad target and press **Cmd+R**. The iOS Simulator can run the UI but the camera preview will be black because the Simulator has no camera — exercise the live preview on a real device.

## CLI build / test

Replace `iPhone 17 Pro` below with whatever simulator you have installed. The first build also requires the Metal toolchain (see "First-time host setup" above).

```bash
# Build for the iOS Simulator
xcodebuild -project AsciCam.xcodeproj -scheme AsciCam \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -configuration Debug -derivedDataPath build/DerivedData build

# Run the unit tests (XCTest)
xcodebuild -project AsciCam.xcodeproj -scheme AsciCam \
  -sdk iphonesimulator -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -configuration Debug -derivedDataPath build/DerivedData test

# Build for a connected iPhone / iPad
xcodebuild -project AsciCam.xcodeproj -scheme AsciCam \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -configuration Release -derivedDataPath build/DerivedData build
```

## Install on your own iPhone

For free Personal‑Team signing (no paid Developer Program required, 7‑day expiry), follow the step‑by‑step guide in [docs/InstallOnIPhone.md](docs/InstallOnIPhone.md).

For TestFlight or App Store distribution, follow [docs/AppStoreSubmission.md](docs/AppStoreSubmission.md).

## Permissions

The app requests three permissions, lazily and only when the user takes an action that needs them.

| Permission | When asked | Required for |
|------------|-----------|--------------|
| Camera | On first launch | Live ASCII preview and photo / video capture |
| Microphone | The first time the user switches to Video mode | Audio track in MP4 / MOV |
| Photos (add only) | The first time the user saves a capture | Mirroring captures to the Camera Roll |

All three purpose strings live in [AsciCam/Info.plist](AsciCam/Info.plist) and are also embedded in [project.yml](project.yml). They are deliberately user‑benefit focused and explicitly state that data is processed on‑device only.

## Privacy

AsciCam ships zero analytics, zero tracking, zero networking. The privacy manifest at [AsciCam/PrivacyInfo.xcprivacy](AsciCam/PrivacyInfo.xcprivacy) declares:

- `NSPrivacyTracking = false`
- `NSPrivacyTrackingDomains = []`
- `NSPrivacyCollectedDataTypes = []`
- Required‑reason APIs limited to file timestamps, disk space, user defaults, and system boot time — all standard local‑only uses.

See [docs/PrivacyPolicy.md](docs/PrivacyPolicy.md) for the policy text suitable for hosting on your own domain.

## Regenerating the app icon

```bash
swift tools/make_icons.swift
```

This redraws `AppIcon-1024.png` (Light), `AppIcon-1024-Dark.png` (Dark), and `AppIcon-1024-Tinted.png` (Tinted) using Core Text from [tools/make_icons.swift](tools/make_icons.swift). Re‑run after any tweaks to the colors or grid in that script.

## Repository layout

```
AsciCam/                 # App source (organized into App, ASCII, Camera, Export, Storage, UI)
AsciCamTests/            # XCTest target
docs/                    # App Store + install + privacy docs
tools/make_icons.swift   # Stand-alone icon renderer
project.yml              # XcodeGen project definition (the source of truth)
README.md                # Setup + build (this file)
ARCHITECTURE.md          # Internals deep dive
TECH_STACK.md            # Frameworks, codecs, build settings, dependencies
```

For a file‑by‑file walkthrough, see [ARCHITECTURE.md § Module inventory](ARCHITECTURE.md#module-inventory).

## License

Source code: MIT. The eleven curated presets and the app icon design are © 2026 the author.
