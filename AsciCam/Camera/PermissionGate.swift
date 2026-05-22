import AVFoundation
import Photos

@MainActor
enum PermissionGate {
    static func ensureCamera() async -> AVAuthorizationStatus {
        let current = AVCaptureDevice.authorizationStatus(for: .video)
        if current == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        return AVCaptureDevice.authorizationStatus(for: .video)
    }

    static func ensureMicrophone() async -> AVAuthorizationStatus {
        let current = AVCaptureDevice.authorizationStatus(for: .audio)
        if current == .notDetermined {
            _ = await AVCaptureDevice.requestAccess(for: .audio)
        }
        return AVCaptureDevice.authorizationStatus(for: .audio)
    }

    static func ensurePhotoLibraryAddOnly() async -> PHAuthorizationStatus {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if current == .notDetermined {
            return await withCheckedContinuation { cont in
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                    cont.resume(returning: status)
                }
            }
        }
        return current
    }
}

extension AVAuthorizationStatus {
    var isAuthorized: Bool { self == .authorized }
}

extension PHAuthorizationStatus {
    var canSave: Bool { self == .authorized || self == .limited }
}
