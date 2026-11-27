public enum StatusEffect: String, Codable, Sendable, CaseIterable {
    case lightBleed, heavyBleed, fracture, pain, concussion, tremor, dehydration, hunger, exhaustion, painkiller, stimulant
}

public struct BodyPartState: Codable, Sendable, Equatable {
    public var hp: Double
    public var maxHP: Double
    public var effects: Set<StatusEffect> = []
    public var destroyed: Bool { hp <= 0 }
    public init(maxHP: Double) { self.hp = maxHP; self.maxHP = maxHP }
}

/// Per-body-part health with bleeds, fractures, pain and survival needs.
public struct Health: Codable, Sendable {
    public static let defaultMax: [BodyPart: Double] = [
        .head: 35, .thorax: 85, .stomach: 70, .leftArm: 60, .rightArm: 60, .leftLeg: 65, .rightLeg: 65,
    ]
    public var parts: [BodyPart: BodyPartState]
    public var energy: Double = 100
    public var hydration: Double = 100
    /// Remaining seconds of timed global effects (pain, painkiller, stimulant, concussion, tremor).
    public var timers: [StatusEffect: Double] = [:]
    public private(set) var isDead = false
    public private(set) var killedBy: BodyPart?

    public init() {
        parts = Dictionary(uniqueKeysWithValues: Self.defaultMax.map { ($0.key, BodyPartState(maxHP: $0.value)) })
    }

    public subscript(_ p: BodyPart) -> BodyPartState { parts[p] ?? BodyPartState(maxHP: 1) }
    public var total: Double { parts.values.reduce(0) { $0 + max(0, $1.hp) } }
    public var maxTotal: Double { parts.values.reduce(0) { $0 + $1.maxHP } }
    public func has(_ e: StatusEffect) -> Bool { parts.values.contains { $0.effects.contains(e) } || (timers[e] ?? 0) > 0 }

    /// Apply damage to a part; destroyed limbs spread damage (×0.7) evenly to the remaining parts.
    public mutating func damage(_ amount: Double, to part: BodyPart, rng: inout SeededRNG, canBleed: Bool = true) {
        guard !isDead, amount > 0, var s = parts[part] else { return }
        if s.destroyed && part != .head && part != .thorax {
            let others = parts.keys.filter { $0 != part && !(parts[$0]?.destroyed ?? true) }
            let share = amount * 0.7 / Double(max(1, others.count))
            for o in others { applyRaw(share, to: o) }
        } else {
            s.hp -= amount
            parts[part] = s
        }
        if canBleed && amount >= 8 {
            if rng.chance(min(0.6, amount / 120)) { addEffect(.heavyBleed, part) }
            else if rng.chance(min(0.8, amount / 60)) { addEffect(.lightBleed, part) }
        }
        if [.leftArm, .rightArm, .leftLeg, .rightLeg].contains(part), amount >= 20, rng.chance(0.25) { addEffect(.fracture, part) }
        if amount >= 10 { timers[.pain] = max(timers[.pain] ?? 0, 30) }
        if part == .head && amount >= 15 { timers[.concussion] = 8 }
        checkDeath(lastHit: part)
    }

    private mutating func applyRaw(_ amount: Double, to part: BodyPart) {
        guard var s = parts[part] else { return }
        s.hp -= amount; parts[part] = s
        checkDeath(lastHit: part)
    }

    private mutating func checkDeath(lastHit: BodyPart) {
        if self[.head].hp <= 0 || self[.thorax].hp <= 0 || total <= 0 {
            isDead = true; killedBy = killedBy ?? lastHit
            for k in Array(parts.keys) { if let v = parts[k]?.hp { parts[k]?.hp = max(0, v) } }
        } else {
            for k in Array(parts.keys) where (parts[k]?.hp ?? 0) < 0 { parts[k]?.hp = 0 }
        }
    }

    /// Restore HP on a living (non-destroyed) part.
    public mutating func heal(_ amount: Double, part: BodyPart) {
        guard var s = parts[part], !s.destroyed, amount > 0 else { return }
        s.hp = min(s.maxHP, s.hp + amount); parts[part] = s
    }

    public mutating func addEffect(_ e: StatusEffect, _ part: BodyPart) { parts[part]?.effects.insert(e) }
    public mutating func removeEffect(_ e: StatusEffect, _ part: BodyPart) { parts[part]?.effects.remove(e) }

    /// Advance bleeds, needs and timers. `exertion` 0...1 (sprinting = 1) speeds up energy/water drain.
    public mutating func tick(dt: Double, exertion: Double = 0) {
        guard !isDead, dt > 0 else { return }
        for (p, s) in parts {
            if s.effects.contains(.heavyBleed) { applyRaw(3.5 * dt, to: s.destroyed ? .thorax : p) }
            else if s.effects.contains(.lightBleed) { applyRaw(0.8 * dt, to: s.destroyed ? .thorax : p) }
            if isDead { return }
        }
        energy = max(0, energy - dt * (0.012 + 0.03 * exertion))
        hydration = max(0, hydration - dt * (0.018 + 0.05 * exertion))
        if energy <= 0 { applyRaw(0.05 * dt, to: .stomach) }
        if hydration <= 0 { applyRaw(0.1 * dt, to: .thorax) }
        for (k, v) in timers { timers[k] = v - dt <= 0 ? nil : v - dt }
    }

    // MARK: derived gameplay modifiers
    public var painActive: Bool { (timers[.pain] ?? 0) > 0 && (timers[.painkiller] ?? 0) <= 0 }
    public var canSprint: Bool {
        let legFracture = self[.leftLeg].effects.contains(.fracture) || self[.rightLeg].effects.contains(.fracture)
        let legGone = self[.leftLeg].destroyed || self[.rightLeg].destroyed
        return !((legFracture || legGone) && (timers[.painkiller] ?? 0) <= 0)
    }
    /// Multiplier on aim sway (1 = normal).
    public var swayMultiplier: Double {
        var m = 1.0
        for a in [BodyPart.leftArm, .rightArm] {
            if self[a].destroyed { m += 0.8 } else if self[a].effects.contains(.fracture) { m += 0.5 }
        }
        if painActive { m += 0.4 }
        if (timers[.tremor] ?? 0) > 0 { m += 0.6 }
        return m
    }
    public var reloadMultiplier: Double { self[.leftArm].destroyed || self[.rightArm].destroyed ? 1.6 : 1 }
    public var bleeding: Bool { has(.lightBleed) || has(.heavyBleed) }
}
