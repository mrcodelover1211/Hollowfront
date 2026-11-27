public enum InsuranceTier: String, Codable, Sendable, CaseIterable {
    case basic, premium
    public var rate: Double { self == .basic ? 0.08 : 0.16 }
    public var returnChance: Double { self == .basic ? 0.55 : 0.85 }
    public var delayMinutes: Double { self == .basic ? 30 : 10 }
}

public struct InsuranceClaim: Codable, Sendable, Equatable {
    public var items: [ItemInstance]
    public var readyAt: Double
}

public enum Insurance {
    /// Cost to insure an item. Intel center and Kreel relationship lower it.
    public static func cost(_ item: ItemInstance, tier: InsuranceTier, content: ContentDatabase, profile: Profile) -> Int {
        var r = tier.rate
        r *= 1 - 0.05 * Double(profile.hideout.level(of: "intel"))
        if profile.flags.contains("kreel_kept") { r *= 0.75 }        // cheaper insurance if you kept Kreel's services
        if profile.flags.contains("kreel_exposed") { r *= 1.3 }
        return max(100, Int(Double(item.value(content)) * r))
    }

    public static func insure(_ itemId: String, tier: InsuranceTier, profile: inout Profile, content: ContentDatabase) throws {
        guard let it = profile.loadout.allItems.first(where: { $0.id == itemId }) ?? profile.stash.find(itemId) else { throw TradeError.notFound }
        let c = cost(it, tier: tier, content: content, profile: profile)
        guard profile.credits >= c else { throw TradeError.notEnoughCredits }
        profile.credits -= c
        profile.insured[itemId] = tier
    }

    /// On death, roll for each insured lost item (top-level and nested). Items "picked up by enemies" don't return.
    public static func fileClaims(lost: [ItemInstance], profile: inout Profile, now: Double, rng: inout SeededRNG) {
        var byTier: [InsuranceTier: [ItemInstance]] = [:]
        for top in lost {
            for it in top.flattened {
                guard let tier = profile.insured[it.id] else { continue }
                profile.insured[it.id] = nil
                let pickedUp = rng.chance(0.2)
                if !pickedUp && rng.chance(tier.returnChance) {
                    var copy = it; copy.grid = copy.grid.map { ItemGrid(width: $0.width, height: $0.height, accepts: $0.accepts) }
                    copy.attachments = nil; copy.magazine = nil; copy.foundInRaid = false
                    byTier[tier, default: []].append(copy)
                }
            }
        }
        for (tier, items) in byTier where !items.isEmpty {
            profile.claims.append(InsuranceClaim(items: items, readyAt: now + tier.delayMinutes * 60))
        }
    }

    /// Move ready claims into the mailbox.
    public static func collect(profile: inout Profile, now: Double) -> [ItemInstance] {
        var got: [ItemInstance] = []
        profile.claims.removeAll { c in
            if c.readyAt <= now { got += c.items; return true }
            return false
        }
        profile.mailbox += got
        return got
    }
}
