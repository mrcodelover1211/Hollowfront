public struct TraderDefinition: Codable, Sendable, Identifiable, Equatable {
    public struct Loyalty: Codable, Sendable, Equatable { public var level: Int; public var minPlayerLevel: Int; public var minRep: Double; public var minSpent: Int }
    public struct Offer: Codable, Sendable, Equatable {
        public var itemId: String
        public var price: Int?               // nil = item base price × markup
        public var loyalty: Int
        public var limit: Int?               // per restock
        public var barter: [BarterCost]?
        public var questUnlock: String?
    }
    public struct BarterCost: Codable, Sendable, Equatable { public var itemId: String; public var count: Int }
    public var id: String
    public var name: String
    public var title: String
    public var description: String
    public var buys: [ItemCategory]
    public var buyRate: Double
    public var markup: Double
    public var loyalty: [Loyalty]
    public var stock: [Offer]
    public var restockMinutes: Double
    public var insuranceRate: Double?
    public var portraitColor: String?
}

public enum TradeError: Error, Equatable { case loyaltyTooLow, soldOut, notEnoughCredits, noSpace, notFound, traderWontBuy, missingBarter, locked, banned, listingFull }

public enum Economy {
    public static func loyaltyLevel(_ t: TraderDefinition, profile: Profile) -> Int {
        let rep = profile.traderRep[t.id] ?? 0, spent = profile.traderSpent[t.id] ?? 0
        var lvl = 1
        for l in t.loyalty.sorted(by: { $0.level < $1.level }) where profile.level >= l.minPlayerLevel && rep >= l.minRep && spent >= l.minSpent {
            lvl = max(lvl, l.level)
        }
        return min(4, lvl)
    }

    public static func price(of o: TraderDefinition.Offer, trader: TraderDefinition, content: ContentDatabase, profile: Profile) -> Int {
        let base = o.price ?? Int(Double(content.items[o.itemId]?.basePrice ?? 0) * trader.markup)
        // Doc dislikes you if you keep using Kreel after the betrayal.
        let repDiscount = 1 - min(0.1, max(-0.15, (profile.traderRep[trader.id] ?? 0) * 0.1))
        return max(1, Int(Double(base) * repDiscount))
    }

    /// Restock if the timer elapsed (real time — runs while the app is closed).
    public static func restockIfNeeded(_ profile: inout Profile, traders: [TraderDefinition], now: Double) {
        for t in traders {
            let last = profile.lastRestock[t.id] ?? 0
            if now - last >= t.restockMinutes * 60 { profile.boughtThisRestock[t.id] = [:]; profile.lastRestock[t.id] = now }
        }
    }

    public static func remaining(_ o: TraderDefinition.Offer, trader: TraderDefinition, profile: Profile) -> Int? {
        guard let lim = o.limit else { return nil }
        return max(0, lim - (profile.boughtThisRestock[trader.id]?[o.itemId] ?? 0))
    }

    public static func buy(_ o: TraderDefinition.Offer, from t: TraderDefinition, count: Int = 1, profile: inout Profile, content: ContentDatabase) throws {
        guard loyaltyLevel(t, profile: profile) >= o.loyalty else { throw TradeError.loyaltyTooLow }
        if let q = o.questUnlock, !(profile.quests[q]?.state == .completed) { throw TradeError.locked }
        if let r = remaining(o, trader: t, profile: profile), r < count { throw TradeError.soldOut }
        let maxStack = content.items[o.itemId]?.maxStack ?? 1
        if let barter = o.barter {
            for b in barter where profile.stash.count(of: b.itemId) < b.count * count { throw TradeError.missingBarter }
        } else {
            let cost = price(of: o, trader: t, content: content, profile: profile) * count
            guard profile.credits >= cost else { throw TradeError.notEnoughCredits }
        }
        // Check space before taking payment.
        var trial = profile.stash
        var left = count
        while left > 0 {
            let n = min(left, maxStack)
            guard trial.add(ItemInstance.make(o.itemId, count: n, content: content), content) == 0 else { throw TradeError.noSpace }
            left -= n
        }
        profile.stash = trial
        if let barter = o.barter { for b in barter { profile.stash.take(b.itemId, count: b.count * count) } }
        else {
            let cost = price(of: o, trader: t, content: content, profile: profile) * count
            profile.credits -= cost
            profile.traderSpent[t.id, default: 0] += cost
        }
        profile.boughtThisRestock[t.id, default: [:]][o.itemId, default: 0] += count
        profile.stats.purchases += 1
    }

    public static func sellPrice(_ item: ItemInstance, to t: TraderDefinition, content: ContentDatabase) -> Int? {
        guard let def = content.items[item.defId], t.buys.contains(def.category), def.category != .quest else { return nil }
        var v = Double(item.value(content)) * t.buyRate
        if let d = item.durability, let a = content.armor.values.first(where: { $0.itemId == item.defId }), a.maxDurability > 0 {
            v *= 0.3 + 0.7 * d / a.maxDurability
        }
        return max(1, Int(v))
    }

    public static func sell(_ itemId: String, to t: TraderDefinition, profile: inout Profile, content: ContentDatabase) throws -> Int {
        guard let item = profile.stash.find(itemId) else { throw TradeError.notFound }
        guard let p = sellPrice(item, to: t, content: content) else { throw TradeError.traderWontBuy }
        profile.stash.remove(itemId)
        profile.credits += p
        profile.traderRep[t.id, default: 0] += Double(p) / 2_000_000
        return p
    }
}
