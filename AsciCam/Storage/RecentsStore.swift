import Combine
import Foundation
import os.log

@MainActor
final class RecentsStore: ObservableObject {

    static let shared = RecentsStore()
    private let log = Logger(subsystem: "com.abhinav.ascicam", category: "recents")

    @Published private(set) var assets: [CapturedAsset] = []

    let documentsRoot: URL
    private let indexURL: URL

    private init() {
        let fm = FileManager.default
        let docs = (try? fm.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let captures = docs.appendingPathComponent("Captures", isDirectory: true)
        try? fm.createDirectory(at: captures, withIntermediateDirectories: true)
        self.documentsRoot = captures
        self.indexURL = captures.appendingPathComponent("index.json")
        load()
    }

    var mostRecent: CapturedAsset? { assets.first }

    func register(_ asset: CapturedAsset) {
        assets.insert(asset, at: 0)
        // Keep at most 200 recents to avoid runaway storage; older items remain
        // in Photos library if the user accepted save permission.
        if assets.count > 200 {
            let removed = assets.suffix(from: 200)
            for old in removed { try? FileManager.default.removeItem(at: old.url) }
            assets = Array(assets.prefix(200))
        }
        persist()
    }

    func delete(_ asset: CapturedAsset) {
        assets.removeAll { $0.id == asset.id }
        try? FileManager.default.removeItem(at: asset.url)
        persist()
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let stored = try decoder.decode([StoredAsset].self, from: data)
            let fm = FileManager.default
            self.assets = stored
                .compactMap { s -> CapturedAsset? in
                    let url = documentsRoot.appendingPathComponent(s.filename)
                    guard fm.fileExists(atPath: url.path) else { return nil }
                    return CapturedAsset(
                        id: s.id,
                        url: url,
                        kind: s.kind,
                        createdAt: s.createdAt,
                        presetName: s.presetName,
                        format: s.format
                    )
                }
                .sorted { $0.createdAt > $1.createdAt }
        } catch {
            log.error("recents load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func persist() {
        let stored = assets.map {
            StoredAsset(
                id: $0.id,
                filename: $0.url.lastPathComponent,
                kind: $0.kind,
                createdAt: $0.createdAt,
                presetName: $0.presetName,
                format: $0.format
            )
        }
        do {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(stored)
            try data.write(to: indexURL, options: .atomic)
        } catch {
            log.error("recents persist failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private struct StoredAsset: Codable, Sendable {
        let id: UUID
        let filename: String
        let kind: CapturedAsset.Kind
        let createdAt: Date
        let presetName: String
        let format: String
    }
}

extension CapturedAsset.Kind: Codable {}
