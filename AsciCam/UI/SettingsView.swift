import SwiftUI
import UIKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: header("About")) {
                    Row(label: "Version", value: appVersion)
                    Row(label: "Built with", value: "Swift · Metal · AVFoundation")
                }

                Section(header: header("Privacy")) {
                    Text("AsciCam processes every camera frame entirely on your device. No camera or microphone data ever leaves your phone, and AsciCam contains no analytics, advertising, or trackers.")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.7))
                        .listRowBackground(Color.asciSurface)

                    NavigationLink {
                        PrivacyPolicyView()
                    } label: {
                        SettingsRow(systemImage: "lock.shield", title: "Privacy Policy", trailingIcon: "chevron.right")
                    }
                    .listRowBackground(Color.asciSurface)

                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        SettingsRow(systemImage: "gear", title: "System Permissions", trailingIcon: "arrow.up.right")
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.asciSurface)
                }

                Section(header: header("Credits")) {
                    Text("Glyphs use Menlo by Jim Lyles. Math, Greek and Katakana fall back to system fonts. Inspired by classic CRT terminals and text-mode demoscenes.")
                        .font(.system(.footnote, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                        .listRowBackground(Color.asciSurface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.asciSurface)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func header(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(.caption2, design: .monospaced).weight(.bold))
            .tracking(1.5)
            .foregroundStyle(.white.opacity(0.55))
    }
}

private struct Row: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.white)
            Spacer()
            Text(value)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))
        }
        .listRowBackground(Color.asciSurface)
    }
}

private struct SettingsRow: View {
    let systemImage: String
    let title: String
    let trailingIcon: String?

    var body: some View {
        HStack {
            Image(systemName: systemImage)
                .foregroundStyle(.white.opacity(0.8))
                .frame(width: 24)
            Text(title)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.white)
            Spacer()
            if let trailingIcon {
                Image(systemName: trailingIcon)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}
