import Foundation

/// A simulated bullet: velocity, gravity drop, drag, travel time (not hitscan).
public struct Projectile: Sendable {
    public var position: Vec3
    public var velocity: Vec3
    public var ammoId: String
    public var age: Double = 0
    public var traveled: Double = 0
    public init(position: Vec3, velocity: Vec3, ammoId: String) {
        self.position = position; self.velocity = velocity; self.ammoId = ammoId
    }
    public static let gravity = 9.81
    public static let dragK = 0.0009      // simple quadratic drag per metre
    public static let maxAge = 3.0

    public var isAlive: Bool { age < Self.maxAge && velocity.length > 80 }

    /// Advance one step; returns the segment travelled (for ray tests against colliders).
    public mutating func step(dt: Double) -> (from: Vec3, to: Vec3) {
        let from = position
        let speed = velocity.length
        velocity = velocity - velocity * (Self.dragK * speed * dt)
        velocity.y -= Self.gravity * dt
        position += velocity * dt
        age += dt; traveled += (position - from).length
        return (from, position)
    }
}

/// Magazine holding actual rounds (top of stack = last element). Mixed ammo allowed.
public struct Magazine: Codable, Sendable, Equatable {
    public var capacity: Int
    public private(set) var rounds: [String]
    public init(capacity: Int, rounds: [String] = []) {
        self.capacity = max(1, capacity); self.rounds = Array(rounds.prefix(max(1, capacity)))
    }
    public var count: Int { rounds.count }
    public var isFull: Bool { rounds.count >= capacity }
    /// Loads up to `n` rounds; returns how many were loaded.
    @discardableResult public mutating func load(_ ammoId: String, count n: Int) -> Int {
        let k = max(0, min(n, capacity - rounds.count)); rounds += Array(repeating: ammoId, count: k); return k
    }
    public mutating func pop() -> String? { rounds.popLast() }
}

/// Runtime state of a held weapon: chamber, mag, fire-rate gate, recoil accumulation, reload.
public struct WeaponState: Sendable {
    public let def: WeaponDefinition
    public var magazine: Magazine?
    public private(set) var chambered: String?
    public var fireMode: WeaponDefinition.FireMode
    public private(set) var cooldown: Double = 0
    public private(set) var reloadRemaining: Double = 0
    public private(set) var pendingMag: Magazine?
    /// Accumulated recoil offset in radians (pitch up, yaw), recovers over time.
    public private(set) var recoil: Vec2 = .zero
    private var triggerWasDown = false
    private var rng: UInt64

    public init(def: WeaponDefinition, magazine: Magazine?, seed: UInt64 = 1) {
        self.def = def; self.magazine = magazine; self.fireMode = def.fireModes.first ?? .single
        self.rng = seed | 1
        chambered = self.magazine?.pop()
    }

    public var isReloading: Bool { reloadRemaining > 0 }
    public var roundsAvailable: Int { (chambered == nil ? 0 : 1) + (magazine?.count ?? 0) }
    public var reloadTime: Double { 2.6 - def.ergonomics / 100 }

    private mutating func rand() -> Double {   // xorshift, deterministic for tests
        rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17
        return Double(rng % 10_000) / 10_000
    }

    /// Returns the ammo id fired this step (at most one shot per call), or nil.
    public mutating func update(dt: Double, triggerDown: Bool) -> String? {
        cooldown = max(0, cooldown - dt)
        let recover = min(1, dt * 6)
        recoil = Vec2(recoil.x * (1 - recover), recoil.y * (1 - recover))
        if reloadRemaining > 0 {
            reloadRemaining -= dt
            if reloadRemaining <= 0 { reloadRemaining = 0; magazine = pendingMag; pendingMag = nil
                if chambered == nil { chambered = magazine?.pop() } }
            triggerWasDown = triggerDown; return nil
        }
        let pressed = triggerDown && (fireMode == .auto || !triggerWasDown)
        triggerWasDown = triggerDown
        guard pressed, cooldown == 0, let round = chambered else { return nil }
        chambered = magazine?.pop()
        cooldown = 60 / max(1, def.fireRateRPM)
        recoil.y += def.recoilVertical / 100_000 * 2.2
        recoil.x += (rand() - 0.5) * def.recoilHorizontal / 100_000 * 2.2
        return round
    }

    /// Start a reload; returns the old (partial) magazine so it can go back to inventory.
    public mutating func beginReload(with mag: Magazine) -> Magazine? {
        guard !isReloading else { return nil }
        let old = magazine; magazine = nil; pendingMag = mag; reloadRemaining = reloadTime
        return old
    }

    /// Random spread cone half-angle in radians from MOA (1 MOA ≈ 0.000291 rad), widened when not ADS.
    public func spread(ads: Bool) -> Double { def.accuracyMOA * 0.000291 * (ads ? 1 : 6) }
}
