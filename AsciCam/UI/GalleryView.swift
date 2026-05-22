import SwiftUI

struct GalleryView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recents = RecentsStore.shared
    @State private var selected: CapturedAsset?

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4),
        GridItem(.flexible(), spacing: 4)
    ]

    var body: some View {
        NavigationStack {
            Group {
                if recents.assets.isEmpty {
                    EmptyState()
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 4) {
                            ForEach(recents.assets) { asset in
                                GalleryTile(asset: asset)
                                    .onTapGesture { selected = asset }
                            }
                        }
                        .padding(4)
                    }
                    .background(Color.asciSurface)
                }
            }
            .background(Color.asciSurface.ignoresSafeArea())
            .navigationTitle("Recents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $selected) { asset in
            DetailView(asset: asset)
        }
    }
}

private struct GalleryTile: View {
    let asset: CapturedAsset

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ThumbnailImage(asset: asset)
                .aspectRatio(1, contentMode: .fill)
                .clipped()
                .background(Color.black)
            if asset.kind == .video {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(.white)
                    .padding(6)
            }
            Text(asset.format.split(separator: " ").first.map(String.init)?.uppercased() ?? "")
                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(.black.opacity(0.65))
                .foregroundStyle(.white)
                .clipShape(Capsule())
                .padding(6)
        }
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

private struct EmptyState: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.stack")
                .font(.system(size: 56, weight: .light))
                .foregroundStyle(.white.opacity(0.55))
            Text("Nothing here yet")
                .font(.system(.title3, design: .monospaced).weight(.semibold))
                .foregroundStyle(.white)
            Text("Photos and videos you capture in AsciCam will show up here.")
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.asciSurface)
    }
}
