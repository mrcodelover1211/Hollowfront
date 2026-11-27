/// Minimal pure-Swift 3D vector (Core must not depend on simd/RealityKit so it builds on Linux).
public struct Vec3: Codable, Hashable, Sendable {
    public var x: Double, y: Double, z: Double
    public init(_ x: Double, _ y: Double, _ z: Double) { self.x = x; self.y = y; self.z = z }
    public static let zero = Vec3(0, 0, 0)
    public static let up = Vec3(0, 1, 0)
    public static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    public static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    public static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
    public static func += (a: inout Vec3, b: Vec3) { a = a + b }
    public var length: Double { (x * x + y * y + z * z).squareRoot() }
    public var horizontalLength: Double { (x * x + z * z).squareRoot() }
    public var normalized: Vec3 { let l = length; return l > 1e-9 ? self * (1 / l) : .zero }
    public func dot(_ o: Vec3) -> Double { x * o.x + y * o.y + z * o.z }
}

public struct Vec2: Codable, Hashable, Sendable {
    public var x: Double, y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
    public static let zero = Vec2(0, 0)
    public var length: Double { (x * x + y * y).squareRoot() }
    /// Clamp to unit circle (joystick input).
    public var clampedToUnit: Vec2 { let l = length; return l > 1 ? Vec2(x / l, y / l) : self }
}

@inlinable public func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
