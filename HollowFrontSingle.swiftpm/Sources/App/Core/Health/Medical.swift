public struct MedDefinition: Codable, Sendable, Hashable, Identifiable {
    public var id: String
    public var itemId: String
    /// Total HP the item can restore over its life (medkits). 0 for bandages etc.
    public var hpPool: Double
    public var uses: Int
    public var useTime: Double
    public var cures: [StatusEffect]
    public var restoresDestroyed: Bool
    /// Timed effects granted, e.g. painkiller 240 s.
    public var grants: [String: Double]
    public var energy: Double
    public var hydration: Double
    public init(id: String, itemId: String, hpPool: Double = 0, uses: Int = 1, useTime: Double = 2, cures: [StatusEffect] = [],
                restoresDestroyed: Bool = false, grants: [String: Double] = [:], energy: Double = 0, hydration: Double = 0) {
        self.id = id; self.itemId = itemId; self.hpPool = hpPool; self.uses = uses; self.useTime = useTime; self.cures = cures
        self.restoresDestroyed = restoresDestroyed; self.grants = grants; self.energy = energy; self.hydration = hydration
    }
}

/// Live med item with remaining resource.
public struct MedState: Codable, Sendable, Equatable {
    public var defId: String
    public var hpLeft: Double
    public var usesLeft: Int
    public init(def: MedDefinition) { defId = def.id; hpLeft = def.hpPool; usesLeft = def.uses }
    public var depleted: Bool { usesLeft <= 0 && hpLeft <= 0 }
}

public enum MedicalError: Error, Equatable { case nothingToTreat, depleted, cannotRestoreDestroyed }

public enum Medical {
    /// Apply a med to a body part. Order: cure status → restore destroyed → heal HP. Returns updated state.
    @discardableResult
    public static func apply(_ def: MedDefinition, state: inout MedState, to part: BodyPart, health: inout Health) throws -> Bool {
        guard !state.depleted else { throw MedicalError.depleted }
        var did = false
        // Cure one status effect: the chosen part first, otherwise any affected part.
        for cure in def.cures {
            let target = health[part].effects.contains(cure) ? part
                : BodyPart.allCases.first { health[$0].effects.contains(cure) }
            if let target {
                health.removeEffect(cure, target); did = true
                // Medkits spend part of their pool to treat effects.
                if def.hpPool > 0 { state.hpLeft -= (cure == .heavyBleed ? 35 : cure == .fracture ? 50 : 0) }
                break
            }
        }
        if !did, health[part].destroyed {
            guard def.restoresDestroyed else { throw MedicalError.cannotRestoreDestroyed }
            if var s = health.parts[part] { s.hp = 1; s.maxHP *= 0.75; s.effects.removeAll(); health.parts[part] = s; did = true }
        }
        if !did, def.hpPool > 0, state.hpLeft > 0, var s = health.parts[part], !s.destroyed, s.hp < s.maxHP {
            let heal = min(state.hpLeft, s.maxHP - s.hp)
            s.hp += heal; state.hpLeft -= heal; health.parts[part] = s; did = true
        }
        for (k, v) in def.grants { if let e = StatusEffect(rawValue: k) { health.timers[e] = max(health.timers[e] ?? 0, v); did = true } }
        if def.energy != 0 || def.hydration != 0 {
            health.energy = min(100, max(0, health.energy + def.energy))
            health.hydration = min(100, max(0, health.hydration + def.hydration)); did = true
        }
        guard did else { throw MedicalError.nothingToTreat }
        if def.hpPool <= 0 { state.usesLeft -= 1 } else if state.hpLeft <= 0 { state.usesLeft = 0 }
        return true
    }
}
