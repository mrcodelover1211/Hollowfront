public struct FacilityDefinition: Codable, Sendable, Identifiable, Equatable {
    public struct Level: Codable, Sendable, Equatable {
        public var level: Int
        public var credits: Int
        public var items: [TraderDefinition.BarterCost]
        public var requires: [String: Int]?
        public var minutes: Double
        public var bonus: String
    }
    public var id: String
    public var name: String
    public var description: String
    public var needsPower: Bool
    public var levels: [Level]
}

public struct RecipeDefinition: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var facility: String
    public var level: Int
    public var inputs: [TraderDefinition.BarterCost]
    public var output: String
    public var count: Int
    public var minutes: Double
}

public struct HideoutState: Codable, Sendable, Equatable {
    public struct Job: Codable, Sendable, Equatable { public var id: String; public var readyAt: Double }
    public var levels: [String: Int] = [:]
    public var building: Job?          // facility id upgrading
    public var crafts: [String: Job] = [:]   // facility id → recipe job
    public init() {}
    public func level(of id: String) -> Int { levels[id] ?? 0 }
}

public enum HideoutError: Error, Equatable { case maxLevel, missingRequirement(String), notEnoughCredits, missingItems, busy, noPower, unknown }

public enum Hideout {
    public static func powered(_ p: Profile) -> Bool { p.hideout.level(of: "generator") >= 1 }

    public static func canUpgrade(_ f: FacilityDefinition, profile: Profile) -> Result<FacilityDefinition.Level, HideoutError> {
        let cur = profile.hideout.level(of: f.id)
        guard let next = f.levels.first(where: { $0.level == cur + 1 }) else { return .failure(.maxLevel) }
        guard profile.hideout.building == nil else { return .failure(.busy) }
        for (req, lvl) in next.requires ?? [:] where profile.hideout.level(of: req) < lvl { return .failure(.missingRequirement("\(req) \(lvl)")) }
        guard profile.credits >= next.credits else { return .failure(.notEnoughCredits) }
        for i in next.items where profile.stash.count(of: i.itemId) < i.count { return .failure(.missingItems) }
        return .success(next)
    }

    public static func startUpgrade(_ f: FacilityDefinition, profile: inout Profile, now: Double) throws {
        let next = try canUpgrade(f, profile: profile).get()
        profile.credits -= next.credits
        for i in next.items { profile.stash.take(i.itemId, count: i.count) }
        profile.hideout.building = .init(id: f.id, readyAt: now + next.minutes * 60)
    }

    public static func startCraft(_ r: RecipeDefinition, facilities: [FacilityDefinition], profile: inout Profile, now: Double) throws {
        guard profile.hideout.level(of: r.facility) >= r.level else { throw HideoutError.missingRequirement(r.facility) }
        guard profile.hideout.crafts[r.facility] == nil else { throw HideoutError.busy }
        if facilities.first(where: { $0.id == r.facility })?.needsPower == true && !powered(profile) { throw HideoutError.noPower }
        for i in r.inputs where profile.stash.count(of: i.itemId) < i.count { throw HideoutError.missingItems }
        for i in r.inputs { profile.stash.take(i.itemId, count: i.count) }
        // Medical skill / intel speed things up slightly.
        let speed = 1 - 0.02 * Double(profile.skills.level(.medical))
        profile.hideout.crafts[r.facility] = .init(id: r.id, readyAt: now + r.minutes * 60 * speed)
    }

    /// Finish jobs whose time has passed (also while the app was closed). Returns finished item ids.
    @discardableResult
    public static func update(profile: inout Profile, recipes: [RecipeDefinition], content: ContentDatabase, now: Double) -> [String] {
        var out: [String] = []
        if let b = profile.hideout.building, b.readyAt <= now {
            profile.hideout.levels[b.id, default: 0] += 1
            profile.hideout.building = nil
            if b.id == "stash" { profile.applyStashLevel() }
            out.append(b.id)
        }
        for (fac, job) in profile.hideout.crafts where job.readyAt <= now {
            if let r = recipes.first(where: { $0.id == job.id }) {
                let item = ItemInstance.make(r.output, count: r.count, content: content)
                if profile.stash.add(item, content) != 0 { profile.mailbox.append(item) }
                out.append(r.output)
            }
            profile.hideout.crafts[fac] = nil
        }
        return out
    }
}
