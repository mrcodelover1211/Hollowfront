/// A building expanded at load time into walls with door gaps, floors and a roof.
public struct BuildingSpec: Codable, Sendable, Equatable {
    public var pos: Vec3
    public var size: Vec3            // footprint w × (storey height) × d
    public var floors: Int?
    public var doors: [String]?      // "n","s","e","w" — sides with a doorway on the ground floor
    public var wallTexture: String?
    public var color: String?
    public var material: Collider.Material?
    public var name: String?
    public var interiorWalls: Bool?
    public init(pos: Vec3, size: Vec3, floors: Int? = nil, doors: [String]? = nil, wallTexture: String? = nil,
                color: String? = nil, material: Collider.Material? = nil, name: String? = nil, interiorWalls: Bool? = nil) {
        self.pos = pos; self.size = size; self.floors = floors; self.doors = doors; self.wallTexture = wallTexture
        self.color = color; self.material = material; self.name = name; self.interiorWalls = interiorWalls
    }

    /// Expand to blocks. Each storey has a slab; ground-floor doorways are 1.4 m wide × 2.2 m tall; upper floors
    /// are reached by a stair of step blocks along the west wall.
    public func blocks() -> [MapBlock] {
        let t = 0.25, h = size.y, n = max(1, floors ?? 1)
        let mat = material ?? .concrete
        var out: [MapBlock] = []
        func wall(_ p: Vec3, _ s: Vec3) {
            out.append(MapBlock(kind: "wall", pos: p, size: s, material: mat, color: color ?? "#6E6A60", texture: wallTexture))
        }
        for f in 0..<n {
            let y = pos.y + Double(f) * h
            let doorsHere = f == 0 ? Set(doors ?? ["s"]) : []
            // North/south walls run along X, east/west along Z.
            for side in ["n", "s", "e", "w"] {
                let alongX = side == "n" || side == "s"
                let len = alongX ? size.x : size.z
                let off: Vec3 = switch side {
                case "n": Vec3(0, 0, -size.z / 2 + t / 2)
                case "s": Vec3(0, 0, size.z / 2 - t / 2)
                case "e": Vec3(size.x / 2 - t / 2, 0, 0)
                default: Vec3(-size.x / 2 + t / 2, 0, 0)
                }
                let base = Vec3(pos.x + off.x, y, pos.z + off.z)
                if doorsHere.contains(side) {
                    let gap = 1.4, seg = (len - gap) / 2
                    for sgn in [-1.0, 1.0] {
                        let c = sgn * (gap / 2 + seg / 2)
                        wall(alongX ? Vec3(base.x + c, y, base.z) : Vec3(base.x, y, base.z + c),
                             alongX ? Vec3(seg, h, t) : Vec3(t, h, seg))
                    }
                    wall(Vec3(base.x, y + 2.2, base.z), alongX ? Vec3(gap, h - 2.2, t) : Vec3(t, h - 2.2, gap))
                } else {
                    // Windows: leave a band gap on upper floors for sightlines (two wall strips).
                    if f > 0 && len > 5 {
                        wall(base, alongX ? Vec3(len, 1.0, t) : Vec3(t, 1.0, len))
                        wall(Vec3(base.x, y + 2.0, base.z), alongX ? Vec3(len, h - 2.0, t) : Vec3(t, h - 2.0, len))
                        // Window frames: pillars every 3 m
                        var c = -len / 2 + 1.5
                        while c < len / 2 - 1 {
                            wall(alongX ? Vec3(base.x + c, y + 1.0, base.z) : Vec3(base.x, y + 1.0, base.z + c),
                                 alongX ? Vec3(0.4, 1.0, t) : Vec3(t, 1.0, 0.4))
                            c += 3
                        }
                    } else { wall(base, alongX ? Vec3(len, h, t) : Vec3(t, h, len)) }
                }
            }
            if f > 0 {   // slab with a stairwell hole along the west side (2 m wide)
                out.append(MapBlock(kind: "floor", pos: Vec3(pos.x + 1, y - 0.2, pos.z), size: Vec3(size.x - 2, 0.2, size.z), material: mat, color: "#55524C"))
                out.append(MapBlock(kind: "floor", pos: Vec3(pos.x - size.x / 2 + 1, y - 0.2, pos.z - size.z / 2 + 1), size: Vec3(2, 0.2, 2), material: mat, color: "#55524C"))
                // Stair: steps rising toward the north along the west wall
                let steps = Int(h / 0.3)
                let run = min(size.z - 3, Double(steps) * 0.3)
                for s in 0..<steps {
                    let sz = pos.z + size.z / 2 - 0.5 - Double(s) * (run / Double(steps))
                    out.append(MapBlock(kind: "floor", pos: Vec3(pos.x - size.x / 2 + 1, y - h, sz), size: Vec3(1.6, 0.3 * Double(s + 1), run / Double(steps) + 0.02), material: mat, color: "#4E4B45"))
                }
            }
            if interiorWalls == true && size.x > 8 {
                let gapZ = 1.4, seg = (size.z - gapZ) / 2
                wall(Vec3(pos.x + size.x * 0.15, y, pos.z - gapZ / 2 - seg / 2), Vec3(t, h, seg))
                wall(Vec3(pos.x + size.x * 0.15, y, pos.z + gapZ / 2 + seg / 2 - 1.2), Vec3(t, h, seg - 1.2))
            }
        }
        out.append(MapBlock(kind: "roof", pos: Vec3(pos.x, pos.y + Double(n) * h, pos.z), size: Vec3(size.x + 0.4, 0.25, size.z + 0.4), material: mat, color: "#3F3D39"))
        return out
    }
}

public struct ExtractDefinition: Codable, Sendable, Equatable, Identifiable {
    public enum Kind: String, Codable, Sendable { case alwaysOpen, random, paid, conditional, vehicle }
    public var id: String
    public var name: String
    public var kind: Kind
    public var pos: Vec3
    public var radius: Double
    public var sides: [String]?          // spawn sides that see/use it; nil = all
    public var seconds: Double?          // countdown (default 8)
    public var chance: Double?           // random: chance it's open
    public var cost: Int?                // paid / vehicle
    public var requiresItem: String?     // conditional: key / explosive
    public var requiresSwitch: String?   // conditional: switch id turned on
    public var noBackpack: Bool?         // conditional
    public var departsAt: Double?        // vehicle: leaves at this raid second
    public var storyOnly: Bool?
}

public struct LootPoint: Codable, Sendable, Equatable {
    public var pos: Vec3
    public var container: String          // "jacket","weapon_crate","medbox","safe","filing","body","pc","loose","duffle"
    public var table: String
    public var locked: String?            // key item id
}

public struct SpawnPoint: Codable, Sendable, Equatable {
    public var pos: Vec3
    public var side: String
    public var yaw: Double?
}

public struct AISpawn: Codable, Sendable, Equatable {
    public var pos: Vec3
    public var kind: Actor.Kind
    public var count: Int?
    public var route: String?
    public var boss: String?              // boss id when kind == .boss
    public var zone: String?
}

public struct MapZone: Codable, Sendable, Equatable {
    public var id: String
    public var name: String
    public var center: Vec3
    public var radius: Double
    public var hot: Bool?
    public var gasMask: Bool?             // Halden chemical zone
}

public struct SwitchDefinition: Codable, Sendable, Equatable { public var id: String; public var name: String; public var pos: Vec3 }

public struct MapDefinition: Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var description: String
    public var size: Vec2
    public var raidMinutes: Double
    public var groundTexture: String?
    public var groundColor: String?
    public var fogColor: String?
    public var blocks: [MapBlock]?
    public var buildings: [BuildingSpec]?
    public var zones: [MapZone]?
    public var spawns: [SpawnPoint]
    public var extracts: [ExtractDefinition]
    public var lootPoints: [LootPoint]?
    public var aiSpawns: [AISpawn]?
    public var routes: [String: [Vec3]]?
    public var switches: [SwitchDefinition]?
    public var minLevel: Int?
    public var storyAct: Int?

    /// All blocks: explicit + expanded buildings + boundary walls.
    public func allBlocks() -> [MapBlock] {
        var b = blocks ?? []
        for s in buildings ?? [] { b += s.blocks() }
        let hx = size.x / 2, hz = size.y / 2
        for (x, z, w, d) in [(0.0, -hz, size.x, 1.0), (0, hz, size.x, 1), (-hx, 0, 1, size.y), (hx, 0, 1, size.y)] {
            b.append(MapBlock(kind: "boundary", pos: Vec3(x, 0, z), size: Vec3(w, 6, d), color: "#2E3029"))
        }
        return b
    }
}
