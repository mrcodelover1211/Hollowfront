import Foundation

/// Glue between raids and the persistent profile.
public enum MetaGame {
    public struct BootReport: Sendable, Equatable {
        public var crafted: [String] = []
        public var fleaSold: Int = 0
        public var fleaExpired: Int = 0
        public var insuranceReturned: Int = 0
    }

    /// Catch up on everything that happened while the app was closed.
    public static func boot(_ p: inout Profile, content: ContentDatabase, now: Double) -> BootReport {
        var r = BootReport()
        Economy.restockIfNeeded(&p, traders: Array(content.traders.values), now: now)
        r.crafted = Hideout.update(profile: &p, recipes: Array(content.recipes.values), content: content, now: now)
        var rng = SeededRNG(seed: UInt64(max(0, now)))
        let (sold, expired) = FleaMarket.resolve(profile: &p, content: content, now: now, rng: &rng)
        r.fleaSold = sold.count; r.fleaExpired = expired.count
        r.insuranceReturned = Insurance.collect(profile: &p, now: now).count
        p.pouchLevel = p.hideout.level(of: "pouch")
        upgradePouch(&p)
        QuestEngine.refresh(&p, quests: Array(content.quests.values))
        _ = Achievements.update(&p)
        return r
    }

    static func upgradePouch(_ p: inout Profile) {
        let (w, h) = PlayerInventory.pouchSizes[clamp(p.pouchLevel, 0, PlayerInventory.pouchSizes.count - 1)]
        guard var pouch = p.loadout.equipment[.pouch], var g = pouch.grid, g.width * g.height < w * h else { return }
        g.width = w; g.height = h; pouch.grid = g; p.loadout.equipment[.pouch] = pouch
    }

    /// Apply a finished raid. Returns new achievement ids.
    @discardableResult
    public static func applyRaid(result: RaidResult, kept: PlayerInventory, lost: [ItemInstance], questEvents: [QuestEvent], creditsSpent: Int,
                                 skills: SkillsState, profile p: inout Profile, content: ContentDatabase, now: Double) -> [String] {
        let quests = Array(content.quests.values)
        p.credits = max(0, p.credits - creditsSpent)
        p.skills = skills
        if result.mode != .training {
            p.stats.raids += 1
            p.stats.kills += result.kills
            p.stats.bossKills += result.bossesKilled.count
            p.stats.operatorKills += result.killsByKind["rivalOperator"] ?? 0
            p.stats.headshots += result.hitLog.filter { $0.outgoing && $0.part == .head }.count > 0 ? min(result.kills, result.hitLog.filter { $0.outgoing && $0.part == .head }.count) : 0
            p.stats.timeInRaid += result.duration
            p.stats.damageDealt += result.damageDealt
            p.stats.healed += result.healed
            switch result.outcome {
            case .extracted:
                p.stats.survived += 1; p.streak += 1
                p.stats.mostValuableExtraction = max(p.stats.mostValuableExtraction, result.lootValue)
            case .killed: p.stats.deaths += 1; p.streak = 0
            default: p.stats.mia += 1; p.streak = 0
            }
            for b in result.bossesKilled { p.flags.insert("boss_\(b)") }
            p.addXP(result.xp)
            // Only extraction counts quest kills/visits — dying loses progress made that raid except kills (like most extraction shooters).
            for e in questEvents {
                switch e {
                case .kill, .switchUsed: QuestEngine.apply(e, profile: &p, quests: quests)
                default: if result.survived { QuestEngine.apply(e, profile: &p, quests: quests) }
                }
            }
            var rng = SeededRNG(seed: UInt64(max(0, now)) ^ 0xA5A5)
            if !lost.isEmpty { Insurance.fileClaims(lost: lost, profile: &p, now: now, rng: &rng) }
        }
        p.loadout = kept
        if p.loadout.equipment[.pouch] == nil { p.loadout.equipment[.pouch] = PlayerInventory(pouchLevel: p.pouchLevel).equipment[.pouch] }
        p.lastRaid = result
        QuestEngine.refresh(&p, quests: quests)
        return Achievements.update(&p)
    }

    /// Move an item from the stash into an equipment slot (swapping the old one back to the stash).
    public static func equipFromStash(_ itemId: String, slot: EquipmentSlot, profile p: inout Profile, content: ContentDatabase) -> Bool {
        guard let item = p.stash.find(itemId), p.loadout.canEquip(item, in: slot, content) else { return false }
        p.stash.remove(itemId)
        if let old = p.loadout.equip(item, in: slot, content) {
            if p.stash.add(old, content) != 0 { p.loadout.equip(old, in: slot, content); p.stash.add(item, content); return false }
        }
        return true
    }

    public static func unequip(_ slot: EquipmentSlot, profile p: inout Profile, content: ContentDatabase) -> Bool {
        guard slot != .pouch, let item = p.loadout.equipment[slot], p.stash.firstFit(item, content) != nil else { return false }
        p.loadout.equipment[slot] = nil
        p.stash.add(item, content)
        return true
    }

    /// Move loose items from stash to the loadout (rig → pockets → backpack → pouch).
    public static func moveToLoadout(_ itemId: String, profile p: inout Profile, content: ContentDatabase, pouch: Bool = false) -> Bool {
        guard let item = p.stash.find(itemId) else { return false }
        if pouch {
            guard p.loadout.equipment[.pouch]?.grid?.firstFit(item, content) != nil else { return false }
            p.stash.remove(itemId); p.loadout.equipment[.pouch]!.grid!.add(item, content); return true
        }
        var trial = p.loadout
        guard trial.quickAdd(item, content) else { return false }
        p.loadout = trial; p.stash.remove(itemId); return true
    }

    public static func moveToStash(_ itemId: String, profile p: inout Profile, content: ContentDatabase) -> Bool {
        guard let item = p.loadout.allItems.first(where: { $0.id == itemId }), p.stash.firstFit(item, content) != nil,
              let removed = p.loadout.removeAnywhere(itemId) else { return false }
        p.stash.add(removed, content); return true
    }

    /// Quest markers for a map from active visit objectives.
    public static func questMarkers(for mapId: String, profile p: Profile, content: ContentDatabase) -> [(id: String, pos: Vec3, radius: Double)] {
        content.quests.values.filter { p.quests[$0.id]?.state == .active }.flatMap { q in
            q.objectives.filter { $0.kind == .visit && $0.map == mapId && $0.pos != nil }.map { (id: $0.target ?? "", pos: $0.pos!, radius: $0.radius ?? 8) }
        }
    }

    public static func gearValue(_ inv: PlayerInventory, content: ContentDatabase) -> Int { inv.totalValue(content) }

    /// Map availability by level and story act.
    public static func mapUnlocked(_ m: MapDefinition, profile p: Profile) -> Bool {
        p.level >= (m.minLevel ?? 1) || p.act >= (m.storyAct ?? 1)
    }
}
