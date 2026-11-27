import Foundation

/// Tunables per AI archetype.
public struct AIProfile: Codable, Sendable, Equatable {
    public var visionRange: Double        // metres in daylight
    public var fovDegrees: Double
    public var reaction: Double           // seconds to fully notice a visible target
    public var aimError: Double           // radians of error at 50 m
    public var aggression: Double         // 0...1 (push vs hold)
    public var retreatHP: Double          // fraction of total HP that triggers retreat
    public var moveSpeed: Double
    public var burst: Int
    public var grenadeChance: Double      // per eligible second

    public static func of(_ kind: Actor.Kind) -> AIProfile {
        switch kind {
        case .raider: AIProfile(visionRange: 90, fovDegrees: 120, reaction: 0.9, aimError: 0.05, aggression: 0.45, retreatHP: 0.35, moveSpeed: 3.4, burst: 3, grenadeChance: 0.04)
        case .directorate: AIProfile(visionRange: 130, fovDegrees: 130, reaction: 0.55, aimError: 0.03, aggression: 0.6, retreatHP: 0.25, moveSpeed: 3.8, burst: 4, grenadeChance: 0.08)
        case .rivalOperator: AIProfile(visionRange: 140, fovDegrees: 120, reaction: 0.5, aimError: 0.028, aggression: 0.55, retreatHP: 0.4, moveSpeed: 4.0, burst: 3, grenadeChance: 0.05)
        case .boss: AIProfile(visionRange: 150, fovDegrees: 140, reaction: 0.35, aimError: 0.018, aggression: 0.75, retreatHP: 0.15, moveSpeed: 3.6, burst: 6, grenadeChance: 0.1)
        case .dummy, .player: AIProfile(visionRange: 0, fovDegrees: 0, reaction: 99, aimError: 1, aggression: 0, retreatHP: 0, moveSpeed: 0, burst: 0, grenadeChance: 0)
        }
    }
}

public enum AIState: String, Sendable, Codable { case patrol, idle, loot, investigate, combat, cover, search, retreat, heal, extract, guard_ }

/// Noise the AI can hear.
public struct Noise: Sendable {
    public enum Kind: Sendable { case gunshot, sprint, walk, crouchWalk, door, explosion, voice }
    public var kind: Kind
    public var pos: Vec3
    public var source: Int
    public var radius: Double {
        switch kind { case .gunshot: 320; case .explosion: 400; case .sprint: 28; case .walk: 14; case .crouchWalk: 5; case .door: 18; case .voice: 20 }
    }
}

public struct AIAgent: Sendable {
    public var actorId: Int
    public var profile: AIProfile
    public var weapon: WeaponState
    public var ammoId: String
    public var spareMags: Int
    public var state: AIState = .patrol
    public var route: [Vec3] = []
    public var routeIndex = 0
    public var home: Vec3
    public var squad: Int?
    public var squadRole = 0                       // 0 = lead / suppressor, 1+ = flankers
    public var targetId: Int?
    public var awareness: [Int: Double] = [:]      // target id → 0...1 detection
    public var lastKnown: Vec3?
    public var lastSeenTime: Double = -999
    public var goal: Vec3?
    public var stateTime: Double = 0
    public var burstLeft = 0
    public var nextShot = 0.0
    public var thinkTimer = 0.0
    public var healed = false
    public var medsLeft = 1
    public var extractPoint: Vec3?
    public var bossId: String?
    public var lastPos: Vec3 = .zero
    public var stuckTime = 0.0
    public var grenades = 1
    public var semiToggle = false
    public var inventory: [ItemInstance] = []

    public init(actorId: Int, profile: AIProfile, weapon: WeaponState, ammoId: String, home: Vec3) {
        self.actorId = actorId; self.profile = profile; self.weapon = weapon; self.ammoId = ammoId; self.home = home
        self.spareMags = 3
    }
}

/// Grenade the AI wants thrown (CombatWorld/GrenadeSystem performs it).
public struct GrenadeRequest: Sendable, Equatable { public var thrower: Int; public var from: Vec3; public var to: Vec3; public var type: String }

public struct AIContext: Sendable {
    public var time: Double
    public var light: Double                 // 0...1
    public var visibility: Double            // weather
    public var accuracyScale: Double         // raid mode / difficulty
    public var playerPos: Vec3
    public var playerMoving: Bool
    public var playerStance: Stance
    public var playerFlashlight: Bool
    public init(time: Double, light: Double = 1, visibility: Double = 1, accuracyScale: Double = 1, playerPos: Vec3 = .zero,
                playerMoving: Bool = false, playerStance: Stance = .standing, playerFlashlight: Bool = false) {
        self.time = time; self.light = light; self.visibility = visibility; self.accuracyScale = accuracyScale; self.playerPos = playerPos
        self.playerMoving = playerMoving; self.playerStance = playerStance; self.playerFlashlight = playerFlashlight
    }
}

public enum Relations {
    /// Who shoots whom. Rival operators are hostile to everyone, including each other.
    public static func hostile(_ a: Actor, _ b: Actor) -> Bool {
        if a.id == b.id || a.kind == .dummy || b.kind == .dummy { return false }
        if a.faction == .operatorAI || b.faction == .operatorAI { return true }
        if a.faction == .neutral || b.faction == .neutral { return false }
        return a.faction != b.faction
    }
}

/// Drives every AI agent against a CombatWorld. Deterministic given the world RNG.
public struct AISystem: Sendable {
    public private(set) var agents: [Int: AIAgent] = [:]
    public var pendingGrenades: [GrenadeRequest] = []
    private var noises: [Noise] = []
    public init() {}

    public mutating func add(_ a: AIAgent) { agents[a.actorId] = a }
    public mutating func remove(_ id: Int) { agents[id] = nil }
    public func agent(_ id: Int) -> AIAgent? { agents[id] }
    public mutating func emit(_ n: Noise) { noises.append(n) }
    public mutating func modify(_ id: Int, _ body: (inout AIAgent) -> Void) { if var a = agents[id] { body(&a); agents[id] = a } }

    // MARK: perception

    /// Detection gain per second for `observer` seeing `target` (0 = not visible).
    public static func visibility(observer: Actor, profile: AIProfile, target: Actor, world: CombatWorld, ctx: AIContext, alert: Bool) -> Double {
        let to = target.eye - observer.eye
        let dist = to.length
        let light = target.id == CombatWorld.playerId && ctx.playerFlashlight ? 1 : ctx.light
        var range = profile.visionRange * (0.35 + 0.65 * light) * ctx.visibility
        if target.crouched { range *= 0.7 }
        if target.id == CombatWorld.playerId {
            if ctx.playerStance == .prone { range *= 0.45 }
            if !ctx.playerMoving { range *= 0.8 }
        }
        guard dist < range else { return 0 }
        let facing = Vec3(-sin(observer.yaw), 0, -cos(observer.yaw))
        let flat = Vec3(to.x, 0, to.z).normalized
        let halfFov = (alert ? profile.fovDegrees + 60 : profile.fovDegrees) / 2 * .pi / 180
        // Very close targets are always noticed (peripheral / "felt").
        if dist > 4 && facing.dot(flat) < cos(halfFov) { return 0 }
        guard world.lineOfSight(from: observer.eye, to: target.eye) || world.lineOfSight(from: observer.eye, to: target.position + Vec3(0, 1.1, 0)) else { return 0 }
        let closeness = 1 - dist / range
        return (0.3 + 1.7 * closeness) / max(0.1, profile.reaction)
    }

    // MARK: update

    /// `dt` real frame time. Far agents think less often (AI LOD).
    public mutating func update(dt: Double, world: inout CombatWorld, ctx: AIContext) {
        let heard = noises; noises.removeAll(keepingCapacity: true)
        for id in Array(agents.keys) {
            guard var ag = agents[id], let me = world.actors[id] else { agents[id] = nil; continue }
            guard me.alive else { continue }
            let distToPlayer = (me.position - ctx.playerPos).length
            ag.thinkTimer -= dt
            let interval = distToPlayer > 200 ? 0.5 : distToPlayer > 90 ? 0.2 : 0.0
            ag.stateTime += dt
            // Weapon always ticks so firing cadence is correct.
            if ag.thinkTimer <= 0 {
                let thinkDt = max(dt, interval)
                ag.thinkTimer = interval
                think(&ag, me: me, world: &world, ctx: ctx, dt: thinkDt, heard: heard)
            }
            act(&ag, world: &world, ctx: ctx, dt: dt)
            agents[id] = ag
        }
    }

    private func hostiles(of me: Actor, in world: CombatWorld) -> [Actor] {
        world.actors.values.filter { $0.alive && Relations.hostile(me, $0) }
    }

    private mutating func think(_ ag: inout AIAgent, me: Actor, world: inout CombatWorld, ctx: AIContext, dt: Double, heard: [Noise]) {
        let alert = ag.state == .combat || ag.state == .search || ag.state == .investigate || ag.state == .cover
        // Vision: accumulate awareness on hostiles.
        var bestVisible: (Actor, Double)?
        for t in hostiles(of: me, in: world) {
            let gain = Self.visibility(observer: me, profile: ag.profile, target: t, world: world, ctx: ctx, alert: alert)
            var aw = ag.awareness[t.id] ?? 0
            aw = gain > 0 ? min(1, aw + gain * dt) : max(0, aw - dt * 0.15)
            // Being shot by someone makes you instantly aware of them.
            if me.lastAttacker == t.id && me.sinceDamaged < 1 { aw = max(aw, 0.8) }
            ag.awareness[t.id] = aw
            if gain > 0 && aw >= 0.6 {
                let d = (t.position - me.position).length
                if bestVisible == nil || d < (bestVisible!.0.position - me.position).length { bestVisible = (t, d) }
            }
        }
        if let (t, _) = bestVisible {
            ag.targetId = t.id; ag.lastKnown = t.position; ag.lastSeenTime = ctx.time
            shareWithSquad(ag, target: t.id, pos: t.position, time: ctx.time)
        } else if me.sinceDamaged < 0.5, let att = me.lastAttacker, let a = world.actors[att] {
            ag.targetId = att; ag.lastKnown = a.position; ag.lastSeenTime = ctx.time - 1
        }
        // Hearing
        if ag.state != .combat {
            for n in heard where n.source != me.id {
                let d = (n.pos - me.position).length
                var r = n.radius
                if !world.lineOfSight(from: me.eye, to: n.pos + Vec3(0, 0.5, 0)) { r *= 0.6 }   // occluded = quieter
                if d < r, let src = world.actors[n.source], Relations.hostile(me, src) || n.kind == .gunshot || n.kind == .explosion {
                    ag.lastKnown = n.pos + Vec3(world.rng.range(-4...4), 0, world.rng.range(-4...4))
                    if ag.state != .cover && ag.state != .retreat && ag.state != .heal { transition(&ag, .investigate) }
                    break
                }
            }
        }

        let hpFrac = me.health.total / max(1, me.health.maxTotal)
        let seenRecently = ctx.time - ag.lastSeenTime < 2.5
        let targetAlive = ag.targetId.flatMap { world.actors[$0]?.alive } ?? false

        // State machine with utility-style priorities.
        if me.health.bleeding && !seenRecently && ag.medsLeft > 0 || (hpFrac < ag.profile.retreatHP && !ag.healed && !seenRecently && ag.medsLeft > 0) {
            if ag.state != .heal { transition(&ag, .heal) }
        } else if hpFrac < ag.profile.retreatHP && seenRecently && ag.state != .retreat && ag.profile.aggression < 0.7 {
            transition(&ag, .retreat)
            ag.goal = coverPoint(from: ag.lastKnown ?? ctx.playerPos, near: me.position, world: world, rng: &world.rng, away: true)
        } else if seenRecently && targetAlive {
            if ag.state != .combat && ag.state != .cover && ag.state != .retreat { transition(&ag, .combat) }
            // Take cover when exposed and not aggressive, or right after being hit.
            if ag.state == .combat, (me.sinceDamaged < 0.3 || world.rng.chance((1 - ag.profile.aggression) * 0.15 * dt * 5)) {
                if let c = coverPoint(from: ag.lastKnown ?? me.position, near: me.position, world: world, rng: &world.rng, away: false) {
                    ag.goal = c; transition(&ag, .cover)
                }
            }
            // Squad flank: non-lead members circle around the target.
            if ag.squad != nil && ag.squadRole > 0 && ag.state == .combat, let lk = ag.lastKnown {
                let to = (lk - me.position)
                let side = ag.squadRole % 2 == 0 ? 1.0 : -1.0
                let perp = Vec3(-to.z, 0, to.x).normalized * side
                ag.goal = lk + perp * 15 - to.normalized * 10
            }
            // Grenade when target is behind cover at medium range.
            if ag.grenades > 0, let lk = ag.lastKnown, let tid = ag.targetId, let t = world.actors[tid] {
                let d = (lk - me.position).length
                if d > 10 && d < 35 && !world.lineOfSight(from: me.eye, to: t.eye) && world.rng.chance(ag.profile.grenadeChance * dt) {
                    pendingGrenades.append(GrenadeRequest(thrower: me.id, from: me.eye, to: lk, type: "frag")); ag.grenades -= 1
                }
            }
        } else if ag.state == .combat || ag.state == .cover {
            transition(&ag, .search)
            ag.goal = ag.lastKnown
        } else if ag.state == .search && ag.stateTime > 25 {
            transition(&ag, ag.extractPoint != nil ? .extract : .patrol)
        } else if ag.state == .investigate && ag.stateTime > 20 {
            transition(&ag, ag.extractPoint != nil ? .extract : .patrol)
        } else if ag.state == .heal && ag.stateTime > 6 {
            ag.healed = true; ag.medsLeft -= 1
            world.update(me.id) { a in
                for p in BodyPart.allCases { a.health.removeEffect(.lightBleed, p); a.health.removeEffect(.heavyBleed, p) }
                for p in BodyPart.allCases { a.health.heal(25, part: p) }
            }
            transition(&ag, .search); ag.goal = ag.lastKnown
        } else if ag.state == .retreat && ag.stateTime > 8 {
            transition(&ag, .heal)
        } else if ag.state == .patrol, ag.extractPoint != nil, ctx.time > 60 * 12 {
            transition(&ag, .extract)
        }
    }

    private mutating func shareWithSquad(_ ag: AIAgent, target: Int, pos: Vec3, time: Double) {
        guard let s = ag.squad else { return }
        for (id, var other) in agents where other.squad == s && id != ag.actorId {
            other.awareness[target] = max(other.awareness[target] ?? 0, 0.7)
            if time - other.lastSeenTime > 3 { other.lastKnown = pos }
            if other.state == .patrol || other.state == .idle || other.state == .guard_ { other.state = .investigate; other.stateTime = 0 }
            agents[id] = other
        }
    }

    private func transition(_ ag: inout AIAgent, _ s: AIState) { ag.state = s; ag.stateTime = 0; if s != .combat { ag.burstLeft = 0 } }

    /// Find a spot near `near` whose line to `threat` is blocked by geometry. `away` biases further from the threat.
    public func coverPoint(from threat: Vec3, near: Vec3, world: CombatWorld, rng: inout SeededRNG, away: Bool) -> Vec3? {
        var best: (Vec3, Double)?
        for c in world.colliders(near: near, radius: 30) where c.box.max.y >= 1.0 && c.box.max.y - c.box.min.y >= 0.9 {
            let center = Vec3((c.box.min.x + c.box.max.x) / 2, 0, (c.box.min.z + c.box.max.z) / 2)
            let d = (center - near).horizontalLength
            guard d < 30 else { continue }
            // Point on the far side of the box from the threat.
            let dir = Vec3(center.x - threat.x, 0, center.z - threat.z).normalized
            let half = max(c.box.max.x - c.box.min.x, c.box.max.z - c.box.min.z) / 2
            let spot = center + dir * (half + 0.8)
            let eye = spot + Vec3(0, 1.0, 0)
            guard !world.lineOfSight(from: threat + Vec3(0, 1.5, 0), to: eye) else { continue }
            var score = d
            if away { score -= (spot - threat).horizontalLength * 0.5 }
            if best == nil || score < best!.1 { best = (spot, score) }
        }
        return best?.0
    }

    // MARK: acting (every frame)
    private mutating func act(_ ag: inout AIAgent, world: inout CombatWorld, ctx: AIContext, dt: Double) {
        guard let me = world.actors[ag.actorId] else { return }
        var moveTarget: Vec3?
        var speed = ag.profile.moveSpeed * 0.5
        var crouch = false
        var shouldShoot = false
        var aimAt: Vec3?
        let target = ag.targetId.flatMap { world.actors[$0] }

        switch ag.state {
        case .patrol:
            if !ag.route.isEmpty {
                let wp = ag.route[ag.routeIndex % ag.route.count]
                if (wp - me.position).horizontalLength < 1.5 { ag.routeIndex += 1 }
                moveTarget = wp
            } else if ag.goal == nil || (ag.goal! - me.position).horizontalLength < 1.5 || ag.stateTime > 20 {
                ag.goal = ag.home + Vec3(world.rng.range(-12...12), 0, world.rng.range(-12...12)); ag.stateTime = 0
            } else { moveTarget = ag.goal }
        case .idle, .guard_, .loot:
            if (ag.home - me.position).horizontalLength > 3 { moveTarget = ag.home }
        case .investigate, .search:
            moveTarget = ag.goal ?? ag.lastKnown
            speed = ag.profile.moveSpeed * (ag.state == .search ? 0.6 : 0.75)
            if let m = moveTarget, (m - me.position).horizontalLength < 2 {
                ag.goal = (ag.lastKnown ?? me.position) + Vec3(world.rng.range(-10...10), 0, world.rng.range(-10...10))
            }
        case .combat:
            if let t = target, t.alive {
                let visible = world.lineOfSight(from: me.eye, to: t.eye) || world.lineOfSight(from: me.eye, to: t.position + Vec3(0, 1.1, 0))
                let d = (t.position - me.position).length
                if visible {
                    aimAt = t.position + Vec3(0, t.crouched ? 0.8 : 1.25, 0)
                    shouldShoot = d < max(40, ag.weapon.def.effectiveRange * 1.2)
                    if ag.goal != nil, ag.squadRole > 0 { moveTarget = ag.goal; speed = ag.profile.moveSpeed * 0.8 }
                    else if d > 35 * (1 - ag.profile.aggression * 0.5) { moveTarget = t.position; speed = ag.profile.moveSpeed * 0.6 }
                    else { crouch = ag.profile.aggression < 0.6 }
                } else if ctx.time - ag.lastSeenTime < 2.5, let lk = ag.lastKnown {
                    // Suppressive fire at last known position.
                    aimAt = lk + Vec3(0, 1.0, 0); shouldShoot = world.rng.chance(0.5)
                    moveTarget = ag.profile.aggression > 0.5 ? lk : nil
                } else { moveTarget = ag.lastKnown }
            }
        case .cover:
            moveTarget = ag.goal; speed = ag.profile.moveSpeed
            if let g = ag.goal, (g - me.position).horizontalLength < 1.0 {
                crouch = true; moveTarget = nil
                // Peek: stand and shoot if target visible, after a short wait.
                if ag.stateTime > 1.5, let t = target, world.lineOfSight(from: me.eye + Vec3(0, 0.6, 0), to: t.eye) {
                    crouch = false; aimAt = t.position + Vec3(0, 1.25, 0); shouldShoot = true
                }
                if ag.stateTime > 5 { ag.state = .combat; ag.stateTime = 0 }
            }
        case .retreat:
            moveTarget = ag.goal; speed = ag.profile.moveSpeed
        case .heal:
            crouch = true
        case .extract:
            moveTarget = ag.extractPoint; speed = ag.profile.moveSpeed * 0.7
            if let e = ag.extractPoint, (e - me.position).horizontalLength < 3 {
                world.remove(ag.actorId)   // extracted
                return
            }
        }

        // Reload when empty.
        if ag.weapon.roundsAvailable == 0 && !ag.weapon.isReloading && ag.spareMags > 0 {
            var m = Magazine(capacity: ag.weapon.def.magazineCapacity); m.load(ag.ammoId, count: ag.weapon.def.magazineCapacity)
            _ = ag.weapon.beginReload(with: m); ag.spareMags -= 1
        }

        // Facing
        var yaw = me.yaw
        if let a = aimAt { let v = a - me.eye; yaw = atan2(-v.x, -v.z) }
        else if let m = moveTarget, (m - me.position).horizontalLength > 0.3 { let v = m - me.position; yaw = atan2(-v.x, -v.z) }

        // Shooting with bursts, reaction gating and distance/light-based error.
        var trigger = false
        if shouldShoot, let a = aimAt, abs(angleDiff(yaw, me.yaw)) < 0.5 {
            if ag.burstLeft <= 0 && ctx.time >= ag.nextShot {
                ag.burstLeft = max(1, ag.profile.burst + world.rng.int(-1...1))
            }
            trigger = ag.burstLeft > 0
            ag.semiToggle.toggle()
            let pull = trigger && (ag.weapon.fireMode == .auto || ag.semiToggle)
            if let round = ag.weapon.update(dt: dt, triggerDown: pull) {
                let d = (a - me.eye).length
                let tgtMoving = target.map { $0.id == CombatWorld.playerId ? ctx.playerMoving : true } ?? true
                var err = ag.profile.aimError * max(0.4, d / 50) * (tgtMoving ? 1.4 : 1) / max(0.35, ctx.light) / max(0.3, ctx.accuracyScale)
                if me.health.painActive { err *= 1.5 }
                if ag.state == .combat && ctx.time - ag.lastSeenTime > 0.1 { err *= 2.5 }   // suppressive
                world.fire(shooter: me.id, origin: me.eye, direction: a - me.eye, ammoId: round, muzzleVelocity: ag.weapon.def.muzzleVelocity, spread: err)
                emit(Noise(kind: .gunshot, pos: me.eye, source: me.id))
                ag.burstLeft -= 1
                if ag.burstLeft <= 0 { ag.nextShot = ctx.time + world.rng.range(0.35...1.1) }
            }
        } else {
            _ = ag.weapon.update(dt: dt, triggerDown: false)
        }

        // Movement with simple obstacle avoidance.
        var newPos = me.position
        let nearby = world.colliders(near: me.position, radius: 4)
        if let m = moveTarget {
            let to = Vec3(m.x - me.position.x, 0, m.z - me.position.z)
            if to.length > 0.4 {
                let step = min(to.length, speed * (crouch ? 0.5 : 1) * dt)
                var dir = to.normalized
                for angle in [0.0, 0.7, -0.7, 1.4, -1.4, 2.2, -2.2] {
                    let c = cos(angle), s = sin(angle)
                    let d2 = Vec3(dir.x * c - dir.z * s, 0, dir.x * s + dir.z * c)
                    let cand = me.position + d2 * step
                    if !Self.blocked(cand, nearby) { dir = d2; newPos = cand; break }
                }
                newPos.y = Self.ground(at: newPos, nearby, current: me.position.y)
            }
            // Stuck detection → pick a new random goal.
            if (newPos - ag.lastPos).horizontalLength < 0.01 { ag.stuckTime += dt } else { ag.stuckTime = 0 }
            if ag.stuckTime > 2 { ag.goal = me.position + Vec3(world.rng.range(-8...8), 0, world.rng.range(-8...8)); ag.stuckTime = 0; ag.routeIndex += 1 }
        }
        ag.lastPos = newPos
        let turnRate = (ag.state == .combat || ag.state == .cover || aimAt != nil ? 6.0 : 2.0) * dt
        let newYaw = me.yaw + clamp(angleDiff(yaw, me.yaw), -turnRate, turnRate)
        let moving = (newPos - me.position).horizontalLength > 0.001
        world.update(ag.actorId) { a in a.position = newPos; a.yaw = newYaw; a.crouched = crouch }
        if moving && speed > 3 && world.rng.chance(dt * 2) { emit(Noise(kind: .sprint, pos: newPos, source: ag.actorId)) }
    }

    static func blocked(_ p: Vec3, _ colliders: [Collider]) -> Bool {
        colliders.contains { c in
            p.x + 0.3 > c.box.min.x && p.x - 0.3 < c.box.max.x && p.z + 0.3 > c.box.min.z && p.z - 0.3 < c.box.max.z
                && c.box.max.y > p.y + 0.45 && c.box.min.y < p.y + 1.7
        }
    }

    static func ground(at p: Vec3, _ colliders: [Collider], current: Double) -> Double {
        var g = 0.0
        for c in colliders where p.x > c.box.min.x && p.x < c.box.max.x && p.z > c.box.min.z && p.z < c.box.max.z && c.box.max.y <= current + 0.46 {
            g = max(g, c.box.max.y)
        }
        return g
    }
}

@inlinable public func angleDiff(_ a: Double, _ b: Double) -> Double {
    var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
    if d > .pi { d -= 2 * .pi } else if d < -.pi { d += 2 * .pi }
    return d
}
