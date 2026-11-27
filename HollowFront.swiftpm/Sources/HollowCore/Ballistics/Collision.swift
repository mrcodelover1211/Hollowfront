/// Axis-aligned box used for hit detection in Core (no physics engine needed).
public struct AABB: Codable, Sendable, Equatable {
    public var min: Vec3, max: Vec3
    public init(min: Vec3, max: Vec3) { self.min = min; self.max = max }
    public init(center: Vec3, size: Vec3) {
        min = center - size * 0.5; max = center + size * 0.5
    }
    public func offset(_ v: Vec3) -> AABB { AABB(min: min + v, max: max + v) }
    public func contains(_ p: Vec3) -> Bool {
        p.x >= min.x && p.x <= max.x && p.y >= min.y && p.y <= max.y && p.z >= min.z && p.z <= max.z
    }
    /// Segment intersection (slab method). Returns fraction 0...1 along the segment, or nil.
    public func intersect(from a: Vec3, to b: Vec3) -> Double? {
        var tmin = 0.0, tmax = 1.0
        let d = b - a
        for (o, dir, lo, hi) in [(a.x, d.x, min.x, max.x), (a.y, d.y, min.y, max.y), (a.z, d.z, min.z, max.z)] {
            if abs(dir) < 1e-12 { if o < lo || o > hi { return nil }; continue }
            var t1 = (lo - o) / dir, t2 = (hi - o) / dir
            if t1 > t2 { swap(&t1, &t2) }
            tmin = Swift.max(tmin, t1); tmax = Swift.min(tmax, t2)
            if tmin > tmax { return nil }
        }
        return tmin
    }
}

/// Body zones used by hit resolution and the health system.
public enum BodyPart: String, Codable, Sendable, CaseIterable {
    case head, thorax, stomach, leftArm, rightArm, leftLeg, rightLeg
}

/// A hittable thing in the world: a set of zone boxes relative to its origin.
public struct Hitbox: Sendable {
    public var id: Int
    public var origin: Vec3
    public var zones: [(part: BodyPart, box: AABB)]
    public init(id: Int, origin: Vec3, zones: [(part: BodyPart, box: AABB)]) { self.id = id; self.origin = origin; self.zones = zones }

    /// Standard 1.8 m human hitbox, origin at the feet.
    public static func human(id: Int, at origin: Vec3, crouched: Bool = false) -> Hitbox {
        let s = crouched ? 0.65 : 1.0
        func b(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double) -> AABB {
            AABB(center: Vec3(cx, cy * s, 0), size: Vec3(w, h * s, 0.3))
        }
        return Hitbox(id: id, origin: origin, zones: [
            (.head, b(0, 1.68, 0.22, 0.24)),
            (.thorax, b(0, 1.32, 0.42, 0.42)),
            (.stomach, b(0, 1.0, 0.38, 0.24)),
            (.leftArm, b(-0.3, 1.2, 0.14, 0.62)), (.rightArm, b(0.3, 1.2, 0.14, 0.62)),
            (.leftLeg, b(-0.11, 0.44, 0.17, 0.88)), (.rightLeg, b(0.11, 0.44, 0.17, 0.88)),
        ])
    }

    /// Closest zone hit by the segment.
    public func raycast(from a: Vec3, to b: Vec3) -> (part: BodyPart, t: Double)? {
        var best: (BodyPart, Double)?
        for z in zones {
            if let t = z.box.offset(origin).intersect(from: a, to: b), t < (best?.1 ?? .infinity) { best = (z.part, t) }
        }
        return best.map { (part: $0.0, t: $0.1) }
    }
}
