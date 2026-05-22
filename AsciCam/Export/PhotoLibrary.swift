import Foundation
import Photos

enum PhotoLibraryWriter {

    enum WriteError: Error, Sendable {
        case notAuthorized
        case failed(String)
    }

    static func saveImage(at url: URL) async throws {
        let status = await PermissionGate.ensurePhotoLibraryAddOnly()
        guard status.canSave else { throw WriteError.notAuthorized }
        try await performChanges { req in
            PHAssetCreationRequest.creationRequestForAssetFromImage(atFileURL: url)
        }
    }

    static func saveVideo(at url: URL) async throws {
        let status = await PermissionGate.ensurePhotoLibraryAddOnly()
        guard status.canSave else { throw WriteError.notAuthorized }
        try await performChanges { req in
            PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }

    private static func performChanges(_ work: @escaping (PHPhotoLibrary) -> Void) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                work(PHPhotoLibrary.shared())
            }, completionHandler: { success, error in
                if success {
                    cont.resume(returning: ())
                } else {
                    cont.resume(throwing: WriteError.failed(error?.localizedDescription ?? "unknown"))
                }
            })
        }
    }
}
