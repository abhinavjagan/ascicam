import CoreVideo
import Foundation

/// Thread-safe single-slot latch for the most recent camera frame.
/// Producer thread (capture queue) calls `submit`; consumer (Metal draw on
/// main) calls `peek` or `take`.
final class FrameLatch: @unchecked Sendable {
    private let lock = NSLock()
    private var current: CVPixelBuffer?

    func submit(_ buffer: CVPixelBuffer) {
        lock.lock()
        current = buffer
        lock.unlock()
    }

    func peek() -> CVPixelBuffer? {
        lock.lock()
        defer { lock.unlock() }
        return current
    }
}
