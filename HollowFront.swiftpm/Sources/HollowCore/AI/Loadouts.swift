/// Builds AI agents with gear appropriate to their archetype, from whatever content exists.
public enum AILoadouts {
    public static func weaponPool(_ kind: Actor.Kind) -> [WeaponDefinition.WeaponClass] {
        switch kind {
        case .raider: [.pistol, .smg, .shotgun, .assaultRifle]
        case .directorate: [.assaultRifle, .battleRifle, .smg, .lmg]
        case .rivalOperator: [.assaultRifle, .battleRifle, .dmr, .smg]
        case .boss: [.lmg, .battleRifle, .assaultRifle]
        default: [.pistol]
        }
    }

    public static func armorClassRange(_ kind: Actor.Kind) -> ClosedRange<Int> {
        switch kind { case .raider: 0...3; case .directorate: 3...5; case .rivalOperator: 2...5; case .boss: 5...6; default: 0...0 }
    }

    public struct Result: Sendable {
        public var agent: AIAgent
        public var armor: ArmorPiece?
        public var helmet: ArmorPiece?
    }

    public static func make(kind: Actor.Kind, actorId: Int, home: Vec3, content: ContentDatabase, rng: inout SeededRNG,
                            weaponOverride: String? = nil) -> Result {
        let pool = weaponPool(kind)
        let candidates = content.weapons.values.filter { pool.contains($0.weaponClass) }.sorted { $0.id < $1.id }
        let all = content.weapons.values.sorted { $0.id < $1.id }
        let def = weaponOverride.flatMap { content.weapons[$0] }
            ?? (candidates.isEmpty ? nil : candidates[rng.int(0...(candidates.count - 1))])
            ?? all.first
            ?? WeaponDefinition(id: "wpn.ai", itemId: "", weaponClass: .smg, caliber: "9x19", fireRateRPM: 700, fireModes: [.auto],
                                muzzleVelocity: 400, recoilVertical: 50, recoilHorizontal: 50, ergonomics: 60, accuracyMOA: 6, effectiveRange: 80, magazineCapacity: 30)
        let ammos = content.ammo.values.filter { $0.caliber == def.caliber }.sorted { $0.penetration < $1.penetration }
        // Better-equipped archetypes carry higher-pen ammo.
        let ammoIdx = ammos.isEmpty ? 0 : min(ammos.count - 1, kind == .raider ? 0 : kind == .boss ? ammos.count - 1 : rng.int(0...(ammos.count - 1)))
        let ammoId = ammos.isEmpty ? "ammo.unknown" : ammos[ammoIdx].id
        var mag = Magazine(capacity: def.magazineCapacity); mag.load(ammoId, count: def.magazineCapacity)
        var ws = WeaponState(def: def, magazine: mag, seed: rng.next())
        if def.fireModes.contains(.auto) { ws.fireMode = .auto }
        var agent = AIAgent(actorId: actorId, profile: AIProfile.of(kind), weapon: ws, ammoId: ammoId, home: home)
        agent.grenades = kind == .raider ? (rng.chance(0.4) ? 1 : 0) : 2

        let range = armorClassRange(kind)
        func pick(_ head: Bool) -> ArmorPiece? {
            let list = content.armor.values.filter { range.contains($0.armorClass) && $0.zones.contains(.head) == head }.sorted { $0.id < $1.id }
            guard !list.isEmpty, rng.chance(kind == .raider ? 0.5 : 0.9) else { return nil }
            let a = list[rng.int(0...(list.count - 1))]
            return ArmorPiece(def: a, durability: a.maxDurability * rng.range(0.5...1))
        }
        // Body inventory (looted from the corpse): the gun, spare ammo, some meds and valuables.
        var inv: [ItemInstance] = []
        if content.items[def.itemId] != nil {
            var gun = ItemInstance.make(def.itemId, content: content, foundInRaid: true); gun.magazine = mag; inv.append(gun)
        }
        if let a = ammos.first(where: { $0.id == ammoId }), content.items[a.itemId] != nil {
            inv.append(ItemInstance.make(a.itemId, count: rng.int(10...40), content: content, foundInRaid: true))
        }
        let extras = content.items.values.filter { [.medical, .food, .barter, .valuable, .key].contains($0.category) && $0.rarity <= (kind == .boss ? .exotic : .rare) }
            .sorted { $0.id < $1.id }
        if !extras.isEmpty { for _ in 0..<rng.int(1...(kind == .boss ? 5 : 3)) { inv.append(ItemInstance.make(extras[rng.int(0...(extras.count - 1))].id, content: content, foundInRaid: true)) } }
        agent.inventory = inv
        return Result(agent: agent, armor: pick(false), helmet: pick(true))
    }
}
