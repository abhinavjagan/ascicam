# AsciCam — Privacy Policy

_Last updated: May 22, 2026_

AsciCam is designed to be a "trustless" camera app: nothing leaves your device. This document describes what data the app accesses, what it does with that data, and what it does **not** do.

## TL;DR

- AsciCam does **not** collect any personal data.
- AsciCam does **not** send any data over the network.
- AsciCam does **not** contain analytics, advertising, or tracking SDKs.
- AsciCam does **not** require an account, login, or email address.
- Captures stay on your device (and, with your permission, also in your Photos library).

## What data the app accesses

| Source | Purpose | Leaves your device? |
|--------|---------|----------------------|
| Camera | Render the live ASCII preview and capture still photos and videos. | No |
| Microphone | Record audio for videos you choose to capture. Asked only when you tap the record button for the first time. | No |
| Photo library (add only) | Save the captures you take, so they appear in your Photos library. Asked only when you take your first capture. | No |
| File system (Documents directory) | Store the most recent 200 captures in an in-app gallery. | No |

The microphone is requested only when you switch to **Video** mode and tap the record button for the first time. If you only use **Photo** mode, the microphone is never accessed and never asked for.

The app ships **11 curated effect presets** (Phosphor, Amber Term, Rust Oxide, Math Lab, Code Rain, Glitch Punk, Mono Press, Braille Dot, Hex Dump, Binary Noise, Edge Dither). All eleven run entirely on the GPU on your device.

## What data the app does NOT access

- Location services (GPS, Bluetooth, Wi-Fi).
- Contacts.
- Calendars or reminders.
- Health data.
- HomeKit data.
- Apple Music or media library.
- Speech recognition.
- App Tracking Transparency (we have nothing to track).

## Network usage

AsciCam does not make any network requests. App Transport Security is configured strictly (no exceptions). The only outbound interaction the app initiates is when you tap the **System Permissions** button in Settings, which opens the iOS Settings app on your device.

## Third-party services

There are no third-party services, SDKs, libraries, analytics, advertising networks, or cloud backends. The app is entirely self-contained.

## How you can revoke access

You can revoke any permission at any time in **Settings → Privacy & Security → Camera / Microphone / Photos**, then find AsciCam in the list and toggle the permission off. The app will continue to launch but the preview/recording/save features that depend on the revoked permission will be disabled with a clear explanation in-app.

## Deletion

- Tap any capture in the in-app Recents gallery, then tap the trash icon to permanently delete the local copy.
- To delete everything, delete the AsciCam app from your device. This removes the app and every file it stored, including the Recents gallery.
- Photos and videos you saved to your iOS Photos library are managed by Photos and are not deleted by uninstalling AsciCam — manage them in the Photos app.

## Changes to this policy

If a future version of AsciCam ever adds any feature that involves the network (e.g., optional cloud backup), the privacy policy and the App Store privacy questionnaire will be updated **before** that version is submitted, and any new data collection will be disclosed and opt-in.
