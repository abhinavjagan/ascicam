import SwiftUI

/// Long-form privacy policy rendered entirely in-app so the Settings sheet
/// never has to link to an external URL. The text mirrors `docs/PrivacyPolicy.md`
/// and is the authoritative copy users see at runtime.
struct PrivacyPolicyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header("AsciCam — Privacy Policy")

                Text("AsciCam is designed to be a “trustless” camera app: nothing leaves your device. This page describes what data the app accesses, what it does with that data, and what it does not do.")
                    .body()

                section("TL;DR")
                bullet("AsciCam does not collect any personal data.")
                bullet("AsciCam does not send any data over the network.")
                bullet("AsciCam does not contain analytics, advertising, or tracking SDKs.")
                bullet("AsciCam does not require an account, login, or email address.")
                bullet("Captures stay on your device (and, with your permission, also in your Photos library).")

                section("What data the app accesses")
                Text("AsciCam accesses the following on-device sources only:")
                    .body()
                bullet("Camera — to render the live ASCII preview and capture stills and videos.")
                bullet("Microphone — to record audio for videos you choose to capture. The microphone is requested only when you switch to Video mode and tap the record button for the first time.")
                bullet("Photo library (add only) — to save the captures you take, so they appear in your Photos library. Asked only when you take your first capture.")
                bullet("File system (Documents directory) — to store the most recent 200 captures in an in-app gallery.")

                section("What data the app does NOT access")
                bullet("Location services (GPS, Bluetooth, Wi-Fi).")
                bullet("Contacts.")
                bullet("Calendars or reminders.")
                bullet("Health data.")
                bullet("HomeKit data.")
                bullet("Apple Music or media library.")
                bullet("Speech recognition.")
                bullet("App Tracking Transparency (we have nothing to track).")

                section("Network usage")
                Text("AsciCam does not make any network requests. App Transport Security is configured strictly with no exceptions. The only outbound interaction the app initiates is when you tap the “System Permissions” button in Settings, which opens the iOS Settings app.")
                    .body()

                section("Third-party services")
                Text("There are no third-party services, SDKs, libraries, analytics, advertising networks, or cloud backends. The app is entirely self-contained.")
                    .body()

                section("How you can revoke access")
                Text("You can revoke any permission at any time in Settings → Privacy & Security → Camera / Microphone / Photos, then find AsciCam in the list and toggle the permission off. The app will continue to launch but the preview, recording, or save features that depend on the revoked permission will be disabled with a clear in-app explanation.")
                    .body()

                section("Deletion")
                bullet("Tap any capture in the in-app Recents gallery, then tap the trash icon to permanently delete the local copy.")
                bullet("To delete everything, delete the AsciCam app from your device. This removes the app and every file it stored.")
                bullet("Photos and videos you saved to your iOS Photos library are managed by Photos and are not deleted by uninstalling AsciCam — manage them in the Photos app.")

                section("Changes to this policy")
                Text("If a future version of AsciCam ever adds any feature that involves the network, the privacy policy and the App Store privacy questionnaire will be updated before that version is submitted, and any new data collection will be disclosed and opt-in.")
                    .body()
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.asciSurface.ignoresSafeArea())
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.asciSurface, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .font(.system(.title3, design: .monospaced).weight(.bold))
            .foregroundStyle(.white)
    }

    private func section(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption, design: .monospaced).weight(.heavy))
            .tracking(1.6)
            .foregroundStyle(.white.opacity(0.55))
            .padding(.top, 6)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("·")
                .font(.system(.body, design: .monospaced).weight(.bold))
                .foregroundStyle(.white.opacity(0.7))
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension Text {
    func body() -> some View {
        self.font(.system(.callout, design: .monospaced))
            .foregroundStyle(.white.opacity(0.85))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
