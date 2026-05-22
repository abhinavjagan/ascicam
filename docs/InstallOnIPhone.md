# Install AsciCam on your iPhone (free Personal Team)

This is the free path — no paid Apple Developer Program needed. You can sign and install AsciCam on **your own** iPhone using just your Apple ID. The signed build lasts 7 days before iOS forces a re-sign.

## What you need

- A Mac with Xcode 16+ (already set up).
- An iPhone running iOS 17.0 or later (the deployment target).
- A USB-C / Lightning cable to the iPhone (first install). Wireless works after the first pairing.
- Any Apple ID (the one you use for iCloud is fine).

## One-time iPhone setup: enable Developer Mode

iOS 16+ requires Developer Mode to be turned on before any Xcode-signed app will launch.

1. Plug the iPhone into the Mac with a cable.
2. On the iPhone: Settings → Privacy & Security → scroll down → **Developer Mode** → toggle **On**.
3. iPhone will ask to restart. Restart it.
4. After reboot, iOS will ask one more time to confirm Developer Mode — confirm with the passcode.

(If you don't see "Developer Mode" in Settings yet, leave the iPhone plugged in and open Xcode at least once with the device selected — Xcode adds the entry on first contact.)

## Xcode steps (every time you want to install)

1. Open `AsciCam.xcodeproj` (already opening for you).
2. In the project navigator (top-left), click the `AsciCam` project at the very top.
3. Pick the **AsciCam** target in the middle pane.
4. Open the **Signing & Capabilities** tab.
5. Under "Signing":
   - Tick **"Automatically manage signing"**.
   - In **Team**, click the dropdown and pick **"Add an Account..."** if your Apple ID isn't there. Sign in with your Apple ID. After you sign in, your name will appear as **"<your name> (Personal Team)"** — pick that.
   - Xcode may complain that the bundle ID `com.abhinav.ascicam` is taken. If so, change **Bundle Identifier** to something unique, e.g. `com.<your-name>.ascicam`. Lowercase, no spaces, dots between segments.
6. At the top of Xcode, click the **Run Destination** dropdown (next to the play button). You should see your iPhone listed by name. Pick it. (If it shows a yellow exclamation, click your iPhone, accept the "Trust this Mac?" prompt on the device, and wait ~30 seconds for Xcode to finish preparing the device.)
7. Press **Cmd+R** (or click the play button). Xcode will build, sign, and install AsciCam onto your iPhone.

## First launch on iPhone: trust the developer

Free Personal Team apps need one extra trust step on the device the first time:

1. After Xcode installs the app, tap the AsciCam icon on the iPhone. It will refuse to launch and say "Untrusted Developer".
2. On the iPhone: Settings → General → **VPN & Device Management** → under "Developer App" tap your Apple ID → **Trust "<your Apple ID>"**.
3. Go back to the home screen, tap AsciCam, and it will launch.

iOS will then prompt for **Camera**, **Microphone** (when you switch to Video mode), and **Photos** (when you save your first capture). Each prompt shows our purpose string explaining why.

## Wireless development (optional, after first install)

1. Plug the iPhone in with cable once.
2. In Xcode: Window → **Devices and Simulators** (Shift+Cmd+2).
3. Pick your iPhone in the left list, tick **"Connect via network"**.
4. Unplug the cable. The iPhone now shows up in the Run Destination dropdown as long as both devices are on the same Wi-Fi.

## Expiry & re-install

The free Personal Team signing certificate expires 7 days after install. Symptoms: AsciCam refuses to open and shows a "developer no longer trusted" message. Fix: plug the iPhone in, re-run from Xcode. That re-signs the bundle for another 7 days.

If you'd rather not deal with weekly re-signing, that's what a paid Apple Developer Program ($99/year) buys you — your signing certs last 12 months and TestFlight builds last 90 days at a time.

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| Run destination shows "device locked" | Unlock your iPhone and tap "Trust" on the Mac-pairing prompt. |
| "Failed to register bundle identifier" | The bundle ID is already taken by another developer. Change it in Signing & Capabilities to something unique like `com.<your-name>.ascicam`. |
| "Could not find Developer Disk Image" | iPhone OS is newer than Xcode's bundled disk images. Xcode → Settings → Components → install the latest iOS device support, or update Xcode. |
| "Provisioning profile doesn't include the currently selected device" | In Signing & Capabilities, click "Try Again" or toggle "Automatically manage signing" off and back on. |
| App installs but black screen on launch | Camera permission was denied. Long-press AsciCam icon → App Info → Camera → Allow. |
| 7 days later: "developer cannot be verified" | Re-run from Xcode while iPhone is connected. That re-signs for another 7 days. |
| Personal Team has 10 apps / week limit | Don't change the bundle ID frequently. Each new bundle ID counts as a new App ID. |

## When you're ready to share with friends (paid path)

Once you're happy with the build, the next step up is **TestFlight**:

1. Enroll in the [Apple Developer Program](https://developer.apple.com/programs/) ($99/year).
2. In Xcode: Product → Archive (with **Any iOS Device** as the destination).
3. In the Organizer that opens, click **Distribute App → TestFlight & App Store**.
4. Upload, then in App Store Connect invite testers by email or generate a public link (up to 10,000 external testers).

Builds on TestFlight last 90 days and don't require the tester to be a developer or do any of the "trust" dance — they just install the TestFlight app and tap a link.
