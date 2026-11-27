/// A placed block in a map: drives both collision (Core) and rendering (Game). Boxes are axis-aligned;
/// `rotY` may be 0 or 90 (the size is swapped) so collision stays exact and cheap.
public struct MapBlock: Codable, Sendable, Equatable {
    public var kind: String            // "wall", "floor", "crate", "barrel", "container", "roof", "tree", "door" …
    public var pos: Vec3               // base centre (feet)
    public var size: Vec3
    public var rotY: Double?
    public var material: Collider.Material?
    public var color: String?          // hex "#RRGGBB"
    public var texture: String?        // texture asset name e.g. "red_brick_diff_1k"
    public var model: String?          // optional asset id, procedural fallback = the box
    public var solid: Bool?
    public init(kind: String, pos: Vec3, size: Vec3, rotY: Double? = nil, material: Collider.Material? = nil,
                color: String? = nil, texture: String? = nil, model: String? = nil, solid: Bool? = nil) {
        self.kind = kind; self.pos = pos; self.size = size; self.rotY = rotY; self.material = material
        self.color = color; self.texture = texture; self.model = model; self.solid = solid
    }
    public var effectiveSize: Vec3 { (rotY ?? 0).truncatingRemainder(dividingBy: 180) != 0 ? Vec3(size.z, size.y, size.x) : size }
    public var box: AABB {
        let s = effectiveSize
        return AABB(min: Vec3(pos.x - s.x / 2, pos.y, pos.z - s.z / 2), max: Vec3(pos.x + s.x / 2, pos.y + s.y, pos.z + s.z / 2))
    }
    public var collider: Collider? { (solid ?? true) ? Collider(box: box, material: material ?? .concrete) : nil }
}

public extension Array where Element == MapBlock {
    var colliders: [Collider] { compactMap(\.collider) }
}

public enum TestArena {
    /// The Milestone 1–3 shooting range / arena, deterministic.
    public static func blocks() -> [MapBlock] {
        var b: [MapBlock] = []
        for (x, z, w, d) in [(0.0, -40.0, 80.0, 0.5), (0, 40, 80, 0.5), (-40, 0, 0.5, 80), (40, 0, 0.5, 80)] {
            b.append(MapBlock(kind: "wall", pos: Vec3(x, 0, z), size: Vec3(w, 4, d), color: "#5A5C55", texture: "red_brick_diff_1k"))
        }
        var rng = SeededRNG(seed: 42)
        for i in 0..<36 {
            let barrel = i % 3 == 0
            var p = Vec3(rng.range(-34...34), 0, rng.range(-34...34))
            if abs(p.x) < 6 && p.z > -4 && p.z < 12 { p.x += 10 }   // keep spawn clear
            b.append(barrel
                ? MapBlock(kind: "barrel", pos: p, size: Vec3(0.6, 0.9, 0.6), material: .thinMetal, color: "#73331A", texture: "rusty_metal_diff_1k", model: "prop.barrel_rusty")
                : MapBlock(kind: "crate", pos: p, size: Vec3(1, 1, 1), material: .wood, color: "#6B5433", model: "prop.crate"))
        }
        // Shooting lane: cover walls and a raised platform with a ramp of steps.
        b.append(MapBlock(kind: "wall", pos: Vec3(-6, 0, -8), size: Vec3(4, 1.1, 0.4), color: "#77776F"))
        b.append(MapBlock(kind: "wall", pos: Vec3(6, 0, -8), size: Vec3(4, 1.1, 0.4), color: "#77776F"))
        for i in 0..<5 {
            b.append(MapBlock(kind: "floor", pos: Vec3(14, 0, -2 - Double(i) * 0.8), size: Vec3(3, 0.3 * Double(i + 1), 0.8), color: "#666660"))
        }
        b.append(MapBlock(kind: "floor", pos: Vec3(14, 0, -8), size: Vec3(6, 1.5, 4), color: "#666660"))
        return b
    }
    public static let dummyPositions: [Vec3] = [Vec3(-8, 0, -20), Vec3(0, 0, -25), Vec3(8, 0, -30), Vec3(0, 0, -50 + 15), Vec3(-15, 0, -32)]
}
