/// Static world geometry. Thin, soft materials can be shot through.
public struct Collider: Sendable, Codable {
    public enum Material: String, Codable, Sendable { case concrete, metal, wood, thinMetal, glass, foliage }
    public var box: AABB
    public var material: Material
    public init(box: AABB, material: Material = .concrete) { self.box = box; self.material = material }
    /// Minimum penetration level to pass through, and damage kept afterwards.
    public var passThrough: (minPen: Int, keep: Double)? {
        switch material {
        case .concrete, .metal: return nil
        case .wood: return (3, 0.6)
        case .thinMetal: return (4, 0.5)
        case .glass: return (1, 0.85)
        case .foliage: return (1, 0.95)
        }
    }
}

public enum Faction: String, Codable, Sendable { case player, raider, directorate, operatorAI, boss, neutral }

public struct Actor: Sendable {
    public enum Kind: String, Codable, Sendable { case player, dummy, raider, directorate, rivalOperator, boss }
    public var id: Int
    public var kind: Kind
    public var faction: Faction
    public var name: String
    public var position: Vec3
    public var yaw: Double = 0
    public var crouched = false
    public var health = Health()
    public var armor: ArmorPiece?
    public var helmet: ArmorPiece?
    /// Seconds since this actor last took damage (used by extraction reset, AI, regen of dummies).
    public var sinceDamaged: Double = 999
    public var lastAttacker: Int?
    public var alive: Bool { !health.isDead }
    public var hitbox: Hitbox { Hitbox.human(id: id, at: position, crouched: crouched) }
    public var eye: Vec3 { position + Vec3(0, crouched ? 1.05 : 1.62, 0) }
    public init(id: Int, kind: Kind, faction: Faction, name: String, position: Vec3) {
        self.id = id; self.kind = kind; self.faction = faction; self.name = name; self.position = position
    }
}

public enum CombatEvent: Sendable, Equatable {
    case shot(shooter: Int, origin: Vec3, ammoId: String)
    case hit(target: Int, shooter: Int, part: BodyPart, outcome: HitOutcome, damage: Double, at: Vec3)
    case kill(target: Int, shooter: Int, part: BodyPart, ammoId: String)
    case impact(at: Vec3, material: Collider.Material)
}

public struct LiveProjectile: Sendable {
    public var p: Projectile
    public var shooter: Int
    public var damageScale: Double = 1
    public var lastPierced: Int = -1
}

/// The raid's combat simulation. Deterministic for a given seed — the app only renders it.
public struct CombatWorld: Sendable {
    public var content: ContentDatabase
    public var colliders: [Collider] = [] { didSet { grid.rebuild(colliders) } }
    public private(set) var grid = ColliderGrid()
    public private(set) var actors: [Int: Actor] = [:]
    public private(set) var projectiles: [LiveProjectile] = []
    public var events: [CombatEvent] = []
    public var rng: SeededRNG
    private var nextId = 1
    public static let playerId = 0
    /// Bullets are capped so a stuck trigger can't grow memory unbounded.
    public static let maxProjectiles = 256

    public init(content: ContentDatabase, seed: UInt64 = 1) {
        self.content = content; self.rng = SeededRNG(seed: seed)
    }

    @discardableResult
    public mutating func spawn(_ kind: Actor.Kind, faction: Faction, name: String, at pos: Vec3, id: Int? = nil) -> Int {
        let aid = id ?? { defer { nextId += 1 }; return nextId }()
        actors[aid] = Actor(id: aid, kind: kind, faction: faction, name: name, position: pos)
        return aid
    }
    public mutating func remove(_ id: Int) { actors[id] = nil }
    public mutating func update(_ id: Int, _ body: (inout Actor) -> Void) {
        guard var a = actors[id] else { return }; body(&a); actors[id] = a
    }
    public var player: Actor? { actors[Self.playerId] }

    /// Fire one round. Direction need not be normalized. Spread (radians) is applied as a random cone.
    public mutating func fire(shooter: Int, origin: Vec3, direction: Vec3, ammoId: String, muzzleVelocity: Double, spread: Double) {
        guard projectiles.count < Self.maxProjectiles else { return }
        let ammo = content.ammo[ammoId]
        var d = direction.normalized
        if spread > 0 {
            let yawJ = rng.range(-spread...spread), pitchJ = rng.range(-spread...spread)
            d = Vec3(d.x + yawJ * d.z, d.y + pitchJ, d.z - yawJ * d.x).normalized
        }
        let v = muzzleVelocity * (ammo?.speedMultiplier ?? 1)
        projectiles.append(LiveProjectile(p: Projectile(position: origin, velocity: d * v, ammoId: ammoId), shooter: shooter))
        events.append(.shot(shooter: shooter, origin: origin, ammoId: ammoId))
    }

    /// First hit along a segment: (fraction, collider index) for static geometry. Used for bullets and AI line-of-sight.
    public func firstCollider(from a: Vec3, to b: Vec3) -> (t: Double, index: Int)? {
        var best: (Double, Int)?
        for i in grid.query(segmentFrom: a, to: b) {
            if let t = colliders[i].box.intersect(from: a, to: b), t < (best?.0 ?? .infinity) { best = (t, i) }
        }
        return best.map { (t: $0.0, index: $0.1) }
    }

    /// Colliders near a point (for movement / cover queries).
    public func colliders(near p: Vec3, radius: Double) -> [Collider] { grid.query(around: p, radius: radius).map { colliders[$0] } }

    public func lineOfSight(from a: Vec3, to b: Vec3) -> Bool {
        guard let hit = firstCollider(from: a, to: b) else { return true }
        return colliders[hit.index].passThrough != nil && colliders[hit.index].material == .foliage
    }

    public mutating func step(dt: Double) {
        let dt = clamp(dt, 0, 0.1)
        let sub = 4
        for _ in 0..<sub { stepProjectiles(dt / Double(sub)) }
        for id in Array(actors.keys) {
            update(id) { a in
                a.sinceDamaged += dt
                a.health.tick(dt: dt)
            }
        }
    }

    private mutating func stepProjectiles(_ dt: Double) {
        var keep: [LiveProjectile] = []
        keep.reserveCapacity(projectiles.count)
        for var lp in projectiles {
            let seg = lp.p.step(dt: dt)
            var alive = lp.p.isAlive
            // Actors
            var actorHit: (id: Int, part: BodyPart, t: Double)?
            for (id, a) in actors where id != lp.shooter && a.alive {
                if (a.position - seg.from).horizontalLength > (seg.to - seg.from).length + 2 { continue }
                if let h = a.hitbox.raycast(from: seg.from, to: seg.to), h.t < (actorHit?.t ?? .infinity) { actorHit = (id, h.part, h.t) }
            }
            let wall = firstCollider(from: seg.from, to: seg.to)
            if let wall, wall.index != lp.lastPierced, wall.t < (actorHit?.t ?? .infinity) {
                let c = colliders[wall.index]
                let at = seg.from + (seg.to - seg.from) * wall.t
                events.append(.impact(at: at, material: c.material))
                let pen = content.ammo[lp.p.ammoId]?.penetration ?? 1
                if let pass = c.passThrough, pen >= pass.minPen {
                    lp.damageScale *= pass.keep; lp.p.velocity = lp.p.velocity * pass.keep; lp.lastPierced = wall.index
                } else { alive = false }
            } else if let hit = actorHit {
                let at = seg.from + (seg.to - seg.from) * hit.t
                applyHit(target: hit.id, shooter: lp.shooter, part: hit.part, ammoId: lp.p.ammoId, scale: lp.damageScale, at: at)
                alive = false
            }
            if alive { keep.append(lp) }
        }
        projectiles = keep
    }

    /// Resolve armor + health for one hit. Public so melee/grenades can reuse it.
    public mutating func applyHit(target: Int, shooter: Int, part: BodyPart, ammoId: String, scale: Double, at: Vec3) {
        guard var a = actors[target], a.alive else { return }
        let fallback = AmmoDefinition(id: ammoId, itemId: "", caliber: "", damage: 40, armorDamage: 30, penetration: 2,
                                      fragmentationChance: 0, speedMultiplier: 1, tracer: false)
        var ammo = content.ammo[ammoId] ?? fallback
        ammo.damage *= scale
        let result: HitResult
        if part == .head { result = ArmorResolver.resolve(ammo: ammo, armor: &a.helmet, part: part, rng: &rng) }
        else { result = ArmorResolver.resolve(ammo: ammo, armor: &a.armor, part: part, rng: &rng) }
        var dmg = result.fleshDamage
        if result.outcome != .blocked, rng.chance(ammo.fragmentationChance) { dmg *= 1.5 }
        a.health.damage(dmg, to: part, rng: &rng, canBleed: result.outcome != .blocked)
        a.sinceDamaged = 0; a.lastAttacker = shooter
        actors[target] = a
        events.append(.hit(target: target, shooter: shooter, part: part, outcome: result.outcome, damage: dmg, at: at))
        if !a.alive { events.append(.kill(target: target, shooter: shooter, part: a.health.killedBy ?? part, ammoId: ammoId)) }
    }

    public mutating func drainEvents() -> [CombatEvent] { defer { events.removeAll(keepingCapacity: true) }; return events }

    /// Training dummies heal back to full a few seconds after being shot (or killed).
    public mutating func resetDummies(after seconds: Double) {
        for (id, a) in actors where a.kind == .dummy && a.sinceDamaged > seconds && a.health.total < a.health.maxTotal {
            update(id) { $0.health = Health() }
        }
    }
}
