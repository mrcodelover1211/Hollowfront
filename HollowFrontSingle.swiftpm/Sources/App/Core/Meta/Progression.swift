public enum Skill: String, Codable, Sendable, CaseIterable {
    case endurance, strength, recoilControl, ammoHandling, medical, search, stealth
    public var title: String {
        switch self {
        case .endurance: "Endurance"; case .strength: "Strength"; case .recoilControl: "Recoil Control"
        case .ammoHandling: "Ammo Handling"; case .medical: "Medical"; case .search: "Search"; case .stealth: "Stealth"
        }
    }
    public var effect: String {
        switch self {
        case .endurance: "+2% max stamina per level"; case .strength: "+0.5 kg carry limit per level"
        case .recoilControl: "−1.5% recoil per level"; case .ammoHandling: "−2% reload time per level"
        case .medical: "−2% med use & craft time per level"; case .search: "−3% search time per level"
        case .stealth: "−2% footstep noise per level"
        }
    }
}

public struct SkillsState: Codable, Sendable, Equatable {
    public var xp: [Skill: Double] = [:]
    public init() {}
    public static let maxLevel = 20
    public func level(_ s: Skill) -> Int { min(Self.maxLevel, Int((xp[s] ?? 0) / 100).squareRootFloor) }
    public mutating func add(_ s: Skill, _ amount: Double) { xp[s, default: 0] += max(0, amount) }
    public func progress(_ s: Skill) -> Double {
        let l = level(s); if l >= Self.maxLevel { return 1 }
        let cur = Double(l * l) * 100, next = Double((l + 1) * (l + 1)) * 100
        return ((xp[s] ?? 0) - cur) / (next - cur)
    }
}

extension Int {
    var squareRootFloor: Int { Int(Double(self).squareRoot()) }
}

public struct PlayerStats: Codable, Sendable, Equatable {
    public var raids = 0, survived = 0, deaths = 0, mia = 0, kills = 0, headshots = 0, bossKills = 0, operatorKills = 0
    public var mostValuableExtraction = 0, totalEarned = 0, purchases = 0, questsCompleted = 0, crafts = 0
    public var timeInRaid = 0.0, damageDealt = 0.0, healed = 0.0
    public init() {}
    public var survivalRate: Double { raids == 0 ? 0 : Double(survived) / Double(raids) }
    public var kd: Double { Double(kills) / Double(max(1, deaths)) }
}

public struct AchievementDefinition: Sendable, Identifiable {
    public var id: String
    public var title: String
    public var description: String
    public var check: @Sendable (Profile) -> Bool
}

public enum Achievements {
    public static let all: [AchievementDefinition] = [
        .init(id: "first_extract", title: "Ghost Out", description: "Extract from a raid.") { $0.stats.survived >= 1 },
        .init(id: "ten_extracts", title: "Regular", description: "Extract 10 times.") { $0.stats.survived >= 10 },
        .init(id: "first_blood", title: "First Blood", description: "Get a kill.") { $0.stats.kills >= 1 },
        .init(id: "hundred_kills", title: "Zone Reaper", description: "Get 100 kills.") { $0.stats.kills >= 100 },
        .init(id: "headhunter", title: "Headhunter", description: "25 headshot kills.") { $0.stats.headshots >= 25 },
        .init(id: "boss_slayer", title: "Kingslayer", description: "Kill a boss.") { $0.stats.bossKills >= 1 },
        .init(id: "all_bosses", title: "Decapitation", description: "Kill all three bosses.") { p in ["ferryman", "wolfhound", "ostrova"].allSatisfy { p.flags.contains("boss_\($0)") } },
        .init(id: "rich", title: "Million Club", description: "Hold 1,000,000 VC.") { $0.credits >= 1_000_000 },
        .init(id: "big_haul", title: "Big Haul", description: "Extract with 500,000 VC of loot.") { $0.stats.mostValuableExtraction >= 500_000 },
        .init(id: "level10", title: "Veteran", description: "Reach level 10.") { $0.level >= 10 },
        .init(id: "level30", title: "Legend of Varask", description: "Reach level 30.") { $0.level >= 30 },
        .init(id: "act3", title: "The Tower", description: "Reach Act 3.") { $0.flags.contains("act3") },
        .init(id: "ending_broadcast", title: "Signal Fire", description: "Broadcast the evidence.") { $0.flags.contains("ending_broadcast") },
        .init(id: "ending_power", title: "New Order", description: "Sell the evidence.") { $0.flags.contains("ending_power") },
        .init(id: "hideout_max", title: "Home Sweet Home", description: "Upgrade 5 facilities to level 2+.") { p in p.hideout.levels.values.filter { $0 >= 2 }.count >= 5 },
        .init(id: "survivor", title: "Iron Lungs", description: "Survive 5 raids in a row.") { $0.streak >= 5 },
    ]

    /// Newly unlocked achievement ids.
    public static func update(_ p: inout Profile) -> [String] {
        var new: [String] = []
        for a in all where !p.achievements.contains(a.id) && a.check(p) { p.achievements.insert(a.id); new.append(a.id) }
        return new
    }
}

public enum Leveling {
    /// Cumulative XP needed to reach `level` (level 1 = 0).
    public static func xpFor(level: Int) -> Int { level <= 1 ? 0 : Int(1000 * pow(Double(level - 1), 1.6)) }
    public static func level(forXP xp: Int) -> Int {
        var l = 1; while l < 60 && xp >= xpFor(level: l + 1) { l += 1 }; return l
    }
}

import Foundation
