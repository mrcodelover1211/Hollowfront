import Foundation

/// The whole saveable player state.
public struct Profile: Codable, Sendable, Equatable {
    public var name = "Ghostline"
    public var credits = 75_000
    public var xp = 0
    public var level = 1
    public var stash = ItemGrid(width: 10, height: 28)
    public var loadout = PlayerInventory()
    public var pouchLevel = 0
    public var mailbox: [ItemInstance] = []
    public var traderRep: [String: Double] = [:]
    public var traderSpent: [String: Int] = [:]
    public var boughtThisRestock: [String: [String: Int]] = [:]
    public var lastRestock: [String: Double] = [:]
    public var flea = FleaMarket()
    public var insured: [String: InsuranceTier] = [:]
    public var claims: [InsuranceClaim] = []
    public var quests: [String: QuestProgress] = [:]
    public var hideout = HideoutState()
    public var skills = SkillsState()
    public var stats = PlayerStats()
    public var achievements: Set<String> = []
    public var flags: Set<String> = []
    public var presets: [String: ItemInstance] = [:]     // gunsmith presets by name
    public var seenCutscenes: Set<String> = []
    public var streak = 0
    public var lastRaid: RaidResult?

    public init() {}

    enum CodingKeys: String, CodingKey { case name, credits, xp, level, stash, loadout, pouchLevel, mailbox, traderRep, traderSpent, boughtThisRestock, lastRestock, flea, insured, claims, quests, hideout, skills, stats, achievements, flags, presets, seenCutscenes, streak, lastRaid }

    /// Tolerant decoding: missing keys (older saves) fall back to defaults instead of failing.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Profile()
        name = (try? c.decodeIfPresent(type(of: d.name), forKey: .name)) ?? d.name
        credits = (try? c.decodeIfPresent(type(of: d.credits), forKey: .credits)) ?? d.credits
        xp = (try? c.decodeIfPresent(type(of: d.xp), forKey: .xp)) ?? d.xp
        level = (try? c.decodeIfPresent(type(of: d.level), forKey: .level)) ?? d.level
        stash = (try? c.decodeIfPresent(type(of: d.stash), forKey: .stash)) ?? d.stash
        loadout = (try? c.decodeIfPresent(type(of: d.loadout), forKey: .loadout)) ?? d.loadout
        pouchLevel = (try? c.decodeIfPresent(type(of: d.pouchLevel), forKey: .pouchLevel)) ?? d.pouchLevel
        mailbox = (try? c.decodeIfPresent(type(of: d.mailbox), forKey: .mailbox)) ?? d.mailbox
        traderRep = (try? c.decodeIfPresent(type(of: d.traderRep), forKey: .traderRep)) ?? d.traderRep
        traderSpent = (try? c.decodeIfPresent(type(of: d.traderSpent), forKey: .traderSpent)) ?? d.traderSpent
        boughtThisRestock = (try? c.decodeIfPresent(type(of: d.boughtThisRestock), forKey: .boughtThisRestock)) ?? d.boughtThisRestock
        lastRestock = (try? c.decodeIfPresent(type(of: d.lastRestock), forKey: .lastRestock)) ?? d.lastRestock
        flea = (try? c.decodeIfPresent(type(of: d.flea), forKey: .flea)) ?? d.flea
        insured = (try? c.decodeIfPresent(type(of: d.insured), forKey: .insured)) ?? d.insured
        claims = (try? c.decodeIfPresent(type(of: d.claims), forKey: .claims)) ?? d.claims
        quests = (try? c.decodeIfPresent(type(of: d.quests), forKey: .quests)) ?? d.quests
        hideout = (try? c.decodeIfPresent(type(of: d.hideout), forKey: .hideout)) ?? d.hideout
        skills = (try? c.decodeIfPresent(type(of: d.skills), forKey: .skills)) ?? d.skills
        stats = (try? c.decodeIfPresent(type(of: d.stats), forKey: .stats)) ?? d.stats
        achievements = (try? c.decodeIfPresent(type(of: d.achievements), forKey: .achievements)) ?? d.achievements
        flags = (try? c.decodeIfPresent(type(of: d.flags), forKey: .flags)) ?? d.flags
        presets = (try? c.decodeIfPresent(type(of: d.presets), forKey: .presets)) ?? d.presets
        seenCutscenes = (try? c.decodeIfPresent(type(of: d.seenCutscenes), forKey: .seenCutscenes)) ?? d.seenCutscenes
        streak = (try? c.decodeIfPresent(type(of: d.streak), forKey: .streak)) ?? d.streak
        lastRaid = (try? c.decodeIfPresent(RaidResult.self, forKey: .lastRaid)) ?? nil
    }

    public static let stashHeights = [28, 38, 48, 60]
    public mutating func applyStashLevel() {
        let h = Self.stashHeights[clamp(hideout.level(of: "stash"), 0, Self.stashHeights.count - 1)]
        if h > stash.height { stash.height = h }
    }

    public mutating func addXP(_ n: Int) {
        xp += max(0, n)
        level = Leveling.level(forXP: xp)
    }

    public var act: Int {
        for a in (1...5).reversed() where flags.contains("act\(a)") { return a }
        return 1
    }

    /// Starter kit for a new game.
    public static func newGame(content: ContentDatabase) -> Profile {
        var p = Profile()
        p.flags.insert("act1")
        let start: [(String, Int)] = [("item.ak74n", 1), ("item.glock17", 1), ("item.545x39_ps", 120), ("item.9x19_pst", 50),
                                      ("item.bandage", 3), ("item.medkit_small", 2), ("item.painkiller", 1), ("item.rig_light", 1),
                                      ("item.backpack_small", 1), ("item.vest_aramid3", 1), ("item.helmet_basic", 1), ("item.frag", 2),
                                      ("item.water", 2), ("item.ration", 2), ("item.knife", 1), ("item.splint", 1)]
        for (id, n) in start where content.items[id] != nil {
            var left = n
            let ms = content.items[id]?.maxStack ?? 1
            while left > 0 { let c = min(left, ms); p.stash.add(ItemInstance.make(id, count: c, content: content), content); left -= c }
        }
        return p
    }
}
