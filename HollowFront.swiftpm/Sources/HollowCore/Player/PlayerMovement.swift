import Foundation
/// Input for one simulation step, produced by touch / controller / keyboard adapters.
public struct MovementInput: Sendable, Equatable {
    /// x = strafe (right +), y = forward (+). Magnitude 0...1; ≥ 0.95 from the touch stick = sprint request.
    public var move: Vec2
    public var lookDelta: Vec2       // radians this step (yaw, pitch)
    public var sprint: Bool
    public var crouchToggled: Bool
    public var jump: Bool
    public var slowWalk: Bool
    public init(move: Vec2 = .zero, lookDelta: Vec2 = .zero, sprint: Bool = false,
                crouchToggled: Bool = false, jump: Bool = false, slowWalk: Bool = false) {
        self.move = move; self.lookDelta = lookDelta; self.sprint = sprint
        self.crouchToggled = crouchToggled; self.jump = jump; self.slowWalk = slowWalk
    }
}

public enum Stance: String, Codable, Sendable { case standing, crouching, prone }

public struct MovementTuning: Codable, Sendable {
    public var walkSpeed = 3.2, sprintSpeed = 5.8, crouchSpeed = 1.6, slowWalkFactor = 0.45
    public var standEyeHeight = 1.65, crouchEyeHeight = 1.05
    public var acceleration = 18.0, gravity = 9.81, jumpVelocity = 4.2
    public var maxStamina = 100.0, sprintDrainPerSec = 12.0, regenPerSec = 9.0, jumpCost = 12.0
    public var maxPitch = 1.45   // radians
    public init() {}
}

/// Pure first-person movement model — deterministic, no rendering. The RealityKit layer only
/// copies `position`, `yaw`, `pitch` and `eyeHeight` into the camera each frame.
public struct PlayerMovement: Sendable {
    public var tuning: MovementTuning
    public private(set) var position: Vec3
    public private(set) var velocity: Vec3 = .zero
    public private(set) var yaw: Double = 0
    public private(set) var pitch: Double = 0
    public private(set) var stance: Stance = .standing
    public private(set) var stamina: Double
    public private(set) var isSprinting = false
    public private(set) var onGround = true
    /// Latched when stamina hits 0; cleared once it regenerates past 30 %. Prevents sprint flicker.
    public private(set) var exhausted = false
    /// Carried weight in kg — scales speed and stamina drain (inventory sets this later).
    public var carriedWeightKg: Double = 0
    /// Simple arena bounds: half extents on X/Z around the origin.
    public var bounds: Double = 40

    public init(position: Vec3 = .zero, tuning: MovementTuning = MovementTuning()) {
        self.position = position; self.tuning = tuning; self.stamina = tuning.maxStamina
    }

    public var eyeHeight: Double { stance == .standing ? tuning.standEyeHeight : tuning.crouchEyeHeight }

    /// 1.0 up to 25 kg, dropping linearly to 0.55 at 60 kg.
    public var weightFactor: Double { 1 - clamp((carriedWeightKg - 25) / 35, 0, 1) * 0.45 }

    /// Forward vector in world space (−Z is forward at yaw 0, matching RealityKit).
    public var forward: Vec3 { Vec3(-sin(yaw), 0, -cos(yaw)) }
    public var right: Vec3 { Vec3(cos(yaw), 0, -sin(yaw)) }

    public static let radius = 0.35
    public static let stepHeight = 0.45

    /// Teleport (spawns, extraction, map load).
    public mutating func place(at p: Vec3, yaw newYaw: Double = 0) { position = p; velocity = .zero; yaw = newYaw; pitch = 0; onGround = true }
    public mutating func setStance(_ s: Stance) { stance = s }
    /// External speed multiplier from injuries (fractures etc.), 0...1.
    public var injurySpeedFactor = 1.0
    public var canSprint = true

    public mutating func step(_ input: MovementInput, dt rawDt: Double, colliders: [Collider] = []) {
        let dt = clamp(rawDt, 0, 0.1)   // avoid huge jumps after a hitch / background
        yaw = (yaw - input.lookDelta.x).truncatingRemainder(dividingBy: 2 * .pi)
        pitch = clamp(pitch - input.lookDelta.y, -tuning.maxPitch, tuning.maxPitch)
        if input.crouchToggled { stance = (stance == .standing) ? .crouching : .standing }

        let move = input.move.clampedToUnit
        let wantsSprint = (input.sprint || move.length >= 0.95) && move.y > 0.3 && stance == .standing && canSprint
        if stamina <= 0 { exhausted = true } else if stamina > tuning.maxStamina * 0.3 { exhausted = false }
        isSprinting = wantsSprint && !exhausted && onGround

        var speed: Double
        switch stance {
        case .standing: speed = isSprinting ? tuning.sprintSpeed : tuning.walkSpeed
        case .crouching, .prone: speed = tuning.crouchSpeed
        }
        if input.slowWalk && !isSprinting { speed *= tuning.slowWalkFactor }
        speed *= weightFactor * injurySpeedFactor

        let wish = (forward * move.y + right * move.x) * speed
        // Accelerate horizontal velocity toward wish velocity.
        let horiz = Vec3(velocity.x, 0, velocity.z)
        let diff = wish - horiz
        let maxDelta = tuning.acceleration * dt
        let applied = diff.length > maxDelta ? diff.normalized * maxDelta : diff
        velocity.x += applied.x; velocity.z += applied.z

        // Stamina
        if isSprinting { stamina -= tuning.sprintDrainPerSec * (2 - weightFactor) * dt }
        else { stamina += tuning.regenPerSec * dt }
        if input.jump && onGround && stamina >= tuning.jumpCost && stance == .standing {
            velocity.y = tuning.jumpVelocity; onGround = false; stamina -= tuning.jumpCost
        }
        stamina = clamp(stamina, 0, tuning.maxStamina)

        // Gravity, then move per-axis and resolve against boxes (slide along walls, step up low ledges).
        if !onGround || velocity.y > 0 { velocity.y -= tuning.gravity * dt }
        let height = stance == .standing ? 1.8 : 1.2
        for axis in 0..<2 {
            var next = position
            if axis == 0 { next.x += velocity.x * dt } else { next.z += velocity.z * dt }
            if let blocker = colliders.first(where: { Self.overlaps($0.box, next, height, stepUp: true) }) {
                // Step onto it if low enough, else block this axis.
                if blocker.box.max.y - position.y <= Self.stepHeight && onGround,
                   !colliders.contains(where: { Self.overlaps($0.box, Vec3(next.x, blocker.box.max.y + 0.01, next.z), height, stepUp: false) }) {
                    next.y = blocker.box.max.y; position = next
                } else if axis == 0 { velocity.x = 0 } else { velocity.z = 0 }
            } else { position = next }
        }
        position.y += velocity.y * dt
        let ground = groundHeight(at: position, colliders: colliders)
        if position.y <= ground { position.y = ground; if velocity.y < 0 { velocity.y = 0 }; onGround = true }
        else { onGround = position.y - ground < 0.05 && velocity.y <= 0 }
        // Head bump
        if velocity.y > 0, colliders.contains(where: { Self.overlaps($0.box, position, height, stepUp: false) }) { velocity.y = 0 }
        position.x = clamp(position.x, -bounds, bounds)
        position.z = clamp(position.z, -bounds, bounds)
    }

    static func overlaps(_ b: AABB, _ p: Vec3, _ height: Double, stepUp: Bool) -> Bool {
        let feet = p.y + (stepUp ? 0.02 : 0)
        return p.x + radius > b.min.x && p.x - radius < b.max.x && p.z + radius > b.min.z && p.z - radius < b.max.z
            && feet < b.max.y && p.y + height > b.min.y
    }

    /// Highest walkable surface under the player's footprint that is not above them (+ step tolerance).
    public func groundHeight(at p: Vec3, colliders: [Collider]) -> Double {
        var g = 0.0
        for c in colliders {
            let b = c.box
            guard p.x + Self.radius * 0.7 > b.min.x, p.x - Self.radius * 0.7 < b.max.x,
                  p.z + Self.radius * 0.7 > b.min.z, p.z - Self.radius * 0.7 < b.max.z else { continue }
            if b.max.y <= p.y + 0.05 { g = max(g, b.max.y) }
        }
        return g
    }
}
