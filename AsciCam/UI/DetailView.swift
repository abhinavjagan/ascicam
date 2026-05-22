import AVKit
import SwiftUI
import UIKit

struct DetailView: View {
    let asset: CapturedAsset

    @Environment(\.dismiss) private var dismiss
    @StateObject private var recents = RecentsStore.shared
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var showShare = false
    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                content
                VStack {
                    Spacer()
                    metadataBar
                        .padding()
                }
            }
            .navigationTitle(asset.kind == .video ? "Video" : "Photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                        .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        Button {
                            showShare = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(.white)
                        }
                        Button(role: .destructive) {
                            showDeleteConfirm = true
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                        }
                    }
                }
            }
            .toolbarBackground(Color.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
        .task {
            await loadContent()
        }
        .onDisappear {
            player?.pause()
        }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [asset.url])
        }
        .confirmationDialog(
            "Delete this \(asset.kind.rawValue)?",
            isPresented: $showDeleteConfirm
        ) {
            Button("Delete", role: .destructive) {
                recents.delete(asset)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes it from AsciCam. Copies already saved to Photos are not affected.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if asset.kind == .video, let player {
            VideoPlayer(player: player)
                .ignoresSafeArea(.container, edges: .horizontal)
                .onAppear { player.play() }
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(.horizontal, 8)
        } else {
            ProgressView()
                .tint(.white)
                .scaleEffect(1.2)
        }
    }

    private var metadataBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Image(systemName: asset.kind == .video ? "video" : "photo")
                Text(asset.format.uppercased())
            }
            .font(.system(.caption, design: .monospaced).weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(.black.opacity(0.55)))

            Text(asset.presetName.uppercased())
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(Capsule().fill(.black.opacity(0.55)))

            Spacer()

            Text(formatted(asset.createdAt))
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private func formatted(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f.string(from: date)
    }

    private func loadContent() async {
        switch asset.kind {
        case .photo:
            await loadImage()
        case .video:
            player = AVPlayer(url: asset.url)
        }
    }

    private func loadImage() async {
        let ext = asset.url.pathExtension.lowercased()
        if ext == "txt" {
            await loadTextAsImage()
        } else if ext == "svg" {
            await loadSvgAsImage()
        } else {
            await loadRaster()
        }
    }

    private func loadRaster() async {
        if let data = try? Data(contentsOf: asset.url),
           let ui = UIImage(data: data) {
            await MainActor.run { self.image = ui }
        }
    }

    private func loadTextAsImage() async {
        let url = asset.url
        let rendered = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            return AsciiTextPreviewRenderer.render(text)
        }.value
        await MainActor.run { self.image = rendered }
    }

    private func loadSvgAsImage() async {
        let url = asset.url
        let rendered = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
            let snippet = String(text.prefix(2000))
            return AsciiTextPreviewRenderer.render(snippet)
        }.value
        await MainActor.run { self.image = rendered }
    }

}

/// Off-main text-to-image rasterizer used to preview TXT/SVG captures inline.
/// Uses UIGraphicsImageRenderer which is thread-safe for off-main rendering.
enum AsciiTextPreviewRenderer {
    static func render(_ text: String) -> UIImage {
        let font = UIFont.monospacedSystemFont(ofSize: 6, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.white
        ]
        let attr = NSAttributedString(string: text, attributes: attrs)
        let bounding = attr.boundingRect(
            with: CGSize(width: 1200, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin],
            context: nil
        )
        let renderSize = CGSize(width: ceil(bounding.width) + 16, height: ceil(bounding.height) + 16)
        let renderer = UIGraphicsImageRenderer(size: renderSize)
        return renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: renderSize))
            attr.draw(at: CGPoint(x: 8, y: 8))
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
