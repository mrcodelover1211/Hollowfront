/// Rolling FPS / frame-time stats for the debug overlay.
public struct FrameStats: Sendable {
    private var samples: [Double] = []
    private let capacity: Int
    public init(capacity: Int = 60) { self.capacity = max(1, capacity) }
    public mutating func add(frameTime dt: Double) {
        guard dt > 0, dt.isFinite else { return }
        samples.append(dt)
        if samples.count > capacity { samples.removeFirst(samples.count - capacity) }
    }
    public var averageFrameTime: Double { samples.isEmpty ? 0 : samples.reduce(0, +) / Double(samples.count) }
    public var fps: Double { averageFrameTime > 0 ? 1 / averageFrameTime : 0 }
    public var worstFrameTime: Double { samples.max() ?? 0 }
}
