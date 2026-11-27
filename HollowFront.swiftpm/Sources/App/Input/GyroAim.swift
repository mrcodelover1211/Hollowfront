import CoreMotion
import HollowCore

/// Optional gyro aiming (CoreMotion rotation rate → look delta).
@MainActor
final class GyroAim {
    private let manager = CMMotionManager()
    private var accum = Vec2.zero
    var enabled = false {
        didSet { enabled ? start() : stop() }
    }

    private func start() {
        guard manager.isGyroAvailable, !manager.isGyroActive else { return }
        manager.gyroUpdateInterval = 1.0 / 60
        manager.startGyroUpdates(to: .main) { [weak self] data, _ in
            guard let r = data?.rotationRate else { return }
            MainActor.assumeIsolated {
                // Landscape: device x-axis rotation is pitch, y-axis is yaw.
                self?.accum.x += -r.x / 60
                self?.accum.y += -r.y / 60
            }
        }
    }
    private func stop() { if manager.isGyroActive { manager.stopGyroUpdates() } }

    func consume() -> Vec2 { defer { accum = .zero }; return enabled ? accum : .zero }
}
