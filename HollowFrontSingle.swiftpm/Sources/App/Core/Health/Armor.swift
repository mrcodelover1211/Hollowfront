/// A worn armor piece with live durability.
public struct ArmorPiece: Codable, Sendable, Equatable {
    public var def: ArmorDefinition
    public var durability: Double
    public init(def: ArmorDefinition, durability: Double? = nil) {
        self.def = def; self.durability = min(def.maxDurability, max(0, durability ?? def.maxDurability))
    }
    public var durabilityFraction: Double { def.maxDurability > 0 ? durability / def.maxDurability : 0 }
    public func covers(_ part: BodyPart) -> Bool {
        switch part {
        case .head: return def.zones.contains(.head)
        case .thorax: return def.zones.contains(.thorax)
        case .stomach: return def.zones.contains(.stomach)
        case .leftArm, .rightArm: return def.zones.contains(.arms)
        case .leftLeg, .rightLeg: return false
        }
    }
}

public enum HitOutcome: String, Sendable, Codable { case penetrated, blocked, unarmored }

public struct HitResult: Sendable, Equatable {
    public var outcome: HitOutcome
    public var fleshDamage: Double
    public var armorDamage: Double
}

/// Penetration math. Pure function of inputs + RNG, fully unit tested.
public enum ArmorResolver {
    /// Material multiplier for durability lost per hit.
    public static func destructibility(_ m: ArmorDefinition.Material) -> Double {
        switch m { case .aramid: 0.25; case .steel: 0.7; case .ceramic: 0.8; case .polyethylene: 0.45; case .titanium: 0.5 }
    }

    /// Chance (0...1) that a round of `penetration` (1–6) goes through armor of `armorClass` at a durability fraction.
    /// Worn armor behaves like a lower class (down to ~half its class at 0 durability).
    public static func penetrationChance(penetration: Int, armorClass: Int, durabilityFraction: Double) -> Double {
        if armorClass <= 0 { return 1 }
        let effective = Double(armorClass) * (0.5 + 0.5 * clamp(durabilityFraction, 0, 1))
        let gap = Double(penetration) - effective
        if gap >= 0 { return clamp(0.8 + 0.1 * gap, 0, 0.98) }
        return clamp(0.8 + 0.4 * gap, 0, 0.8)   // each class short costs 40 %; ≥2 classes short ≈ never
    }

    public static func resolve(ammo: AmmoDefinition, armor: inout ArmorPiece?, part: BodyPart, rng: inout SeededRNG) -> HitResult {
        guard var piece = armor, piece.covers(part), piece.durability > 0 else {
            return HitResult(outcome: .unarmored, fleshDamage: ammo.damage, armorDamage: 0)
        }
        let p = penetrationChance(penetration: ammo.penetration, armorClass: piece.def.armorClass,
                                  durabilityFraction: piece.durabilityFraction)
        let penetrated = rng.chance(p)
        let loss = ammo.armorDamage * destructibility(piece.def.material) * (penetrated ? 1 : 0.6) * 0.5
        piece.durability = max(0, piece.durability - loss)
        armor = piece
        if penetrated {
            // Armor still soaks some energy, more when in good condition.
            let soak = 0.1 * piece.durabilityFraction
            return HitResult(outcome: .penetrated, fleshDamage: ammo.damage * (1 - soak), armorDamage: loss)
        }
        return HitResult(outcome: .blocked, fleshDamage: ammo.damage * 0.08 + 2, armorDamage: loss)
    }
}
