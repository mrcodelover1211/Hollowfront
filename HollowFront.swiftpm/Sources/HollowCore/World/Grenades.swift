import Foundation

public struct GrenadeDefinition: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable { case frag, flash, smoke, impact }
    public var id: String
    public var itemId: String
    public var kind: Kind
    public var fuse: Double
    public var radius: Double
    public var damage: Double
}

public struct LiveGrenade: Sendable {
    public var def: GrenadeDefinition
    public var position: Vec3
    public var velocity: Vec3
    public var fuse: Double
    public var thrower: Int
    public var bounced = false
}

public struct SmokeCloud: Sendable { public var center: Vec3; public var radius: Double; public var remaining: Double }

public enum GrenadeEvent: Sendable, Equatable {
    case exploded(at: Vec3, kind: GrenadeDefinition.Kind, thrower: Int)
    case blinded(actor: Int, seconds: Double)
}

/// Grenade physics (gravity + bounces) and effects. Kept separate from CombatWorld so it stays small.
public struct GrenadeSystem: Sendable {
    public private(set) var live: [LiveGrenade] = []
    public private(set) var smokes: [SmokeCloud] = []
    public var events: [GrenadeEvent] = []
    public init() {}

    /// Throw with an initial velocity aimed to land near `target` (simple ballistic arc), or along `direction` if no target.
    public mutating func throwGrenade(_ def: GrenadeDefinition, from: Vec3, toward target: Vec3, thrower: Int, cooked: Double = 0) {
        let flat = Vec3(target.x - from.x, 0, target.z - from.z)
        let d = min(35, max(3, flat.length))
        let t = max(0.6, d / 14)                      // flight time
        let v = flat.normalized * (d / t) + Vec3(0, (target.y - from.y) / t + 0.5 * 9.81 * t, 0)
        live.append(LiveGrenade(def: def, position: from, velocity: v, fuse: max(0.05, def.fuse - cooked), thrower: thrower))
    }

    public func smokeBlocks(from a: Vec3, to b: Vec3) -> Bool {
        smokes.contains { s in
            // distance from smoke centre to segment
            let ab = b - a, ap = s.center - a
            let t = clamp(ap.dot(ab) / max(1e-9, ab.dot(ab)), 0, 1)
            return ((a + ab * t) - s.center).length < s.radius
        }
    }

    public mutating func step(dt: Double, world: inout CombatWorld) {
        for i in smokes.indices { smokes[i].remaining -= dt }
        smokes.removeAll { $0.remaining <= 0 }
        var keep: [LiveGrenade] = []
        for var g in live {
            g.fuse -= dt
            g.velocity.y -= 9.81 * dt
            var next = g.position + g.velocity * dt
            if let hit = world.firstCollider(from: g.position, to: next) {
                // Reflect off the dominant axis of the box face we hit, losing energy.
                let b = world.colliders[hit.index].box
                let p = g.position + (next - g.position) * hit.t
                let dx = min(abs(p.x - b.min.x), abs(p.x - b.max.x)), dz = min(abs(p.z - b.min.z), abs(p.z - b.max.z)), dy = abs(p.y - b.max.y)
                if dy < dx && dy < dz { g.velocity.y = -g.velocity.y * 0.35 } else if dx < dz { g.velocity.x = -g.velocity.x * 0.4 } else { g.velocity.z = -g.velocity.z * 0.4 }
                g.velocity = g.velocity * 0.7; next = p; g.bounced = true
            }
            if next.y <= 0.05 { next.y = 0.05; g.velocity.y = abs(g.velocity.y) * 0.3; g.velocity.x *= 0.6; g.velocity.z *= 0.6; g.bounced = true }
            g.position = next
            if g.fuse <= 0 || (g.def.kind == .impact && g.bounced) { explode(g, world: &world) } else { keep.append(g) }
        }
        live = keep
    }

    private mutating func explode(_ g: LiveGrenade, world: inout CombatWorld) {
        events.append(.exploded(at: g.position, kind: g.def.kind, thrower: g.thrower))
        switch g.def.kind {
        case .frag, .impact:
            for (id, a) in world.actors where a.alive {
                let d = (a.position + Vec3(0, 1, 0) - g.position).length
                guard d < g.def.radius, world.lineOfSight(from: g.position + Vec3(0, 0.3, 0), to: a.position + Vec3(0, 1, 0)) else { continue }
                let falloff = 1 - d / g.def.radius
                let frags = max(1, Int(6 * falloff))
                for _ in 0..<frags {
                    let part = BodyPart.allCases[world.rng.int(0...6)]
                    world.applyHit(target: id, shooter: g.thrower, part: part, ammoId: "ammo.fragment", scale: g.def.damage / 40 * falloff, at: a.position)
                }
            }
        case .flash:
            for (id, a) in world.actors where a.alive {
                let d = (a.eye - g.position).length
                guard d < g.def.radius, world.lineOfSight(from: g.position + Vec3(0, 0.3, 0), to: a.eye) else { continue }
                let facing = Vec3(-sin(a.yaw), 0, -cos(a.yaw)).dot((g.position - a.eye).normalized)
                events.append(.blinded(actor: id, seconds: (facing > 0.2 ? 6 : 2.5) * (1 - d / g.def.radius) + 1))
            }
        case .smoke:
            smokes.append(SmokeCloud(center: g.position + Vec3(0, 1.2, 0), radius: g.def.radius, remaining: 40))
        }
    }

    public mutating func drainEvents() -> [GrenadeEvent] { defer { events.removeAll() }; return events }
}
