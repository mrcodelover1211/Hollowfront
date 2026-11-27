import Foundation

/// Offline "player" market: dynamic prices from what the player sells plus random demand.
public struct FleaMarket: Codable, Sendable, Equatable {
    public struct Listing: Codable, Sendable, Equatable, Identifiable {
        public var id: String
        public var item: ItemInstance
        public var price: Int
        public var listedAt: Double
        public var expiresAt: Double
    }
    public var demand: [String: Double] = [:]      // itemId → price multiplier (0.5…1.8)
    public var listings: [Listing] = []
    public var lastDrift: Double = 0
    public static let maxListings = 5
    public static let unlockLevel = 5

    public init() {}

    public func marketPrice(_ itemId: String, _ content: ContentDatabase) -> Int {
        Int(Double(content.items[itemId]?.basePrice ?? 0) * (demand[itemId] ?? 1))
    }

    /// Listing fee grows sharply when asking above market price.
    public func fee(for item: ItemInstance, price: Int, _ content: ContentDatabase) -> Int {
        let market = max(1, marketPrice(item.defId, content) * item.count)
        let ratio = Double(price) / Double(market)
        return max(50, Int(Double(market) * 0.04 * pow(max(1, ratio), 2.2) + Double(price) * 0.02))
    }

    /// Chance per minute that a listing sells.
    public func saleChancePerMinute(_ l: Listing, _ content: ContentDatabase) -> Double {
        let market = max(1, Double(marketPrice(l.item.defId, content) * l.item.count))
        let ratio = Double(l.price) / market
        return clamp(0.5 * exp(-4 * (ratio - 0.85)), 0.002, 0.9)
    }

    public static func list(_ itemId: String, price: Int, profile: inout Profile, content: ContentDatabase, now: Double) throws {
        guard profile.flea.listings.count < Self.maxListings else { throw TradeError.listingFull }
        guard let item = profile.stash.find(itemId) else { throw TradeError.notFound }
        guard content.items[item.defId]?.fleaBanned != true, content.items[item.defId]?.category != .quest else { throw TradeError.banned }
        let f = profile.flea.fee(for: item, price: price, content)
        guard profile.credits >= f else { throw TradeError.notEnoughCredits }
        profile.credits -= f
        profile.stash.remove(itemId)
        profile.flea.listings.append(Listing(id: UUID().uuidString, item: item, price: max(1, price), listedAt: now, expiresAt: now + 3600 * 12))
    }

    /// Resolve sales since last update (works for time spent with the app closed). Returns (sold, returned) listings.
    public static func resolve(profile: inout Profile, content: ContentDatabase, now: Double, rng: inout SeededRNG) -> (sold: [Listing], expired: [Listing]) {
        var sold: [Listing] = [], expired: [Listing] = [], keep: [Listing] = []
        var flea = profile.flea
        for l in flea.listings {
            let minutes = max(0, (min(now, l.expiresAt) - l.listedAt) / 60)
            let p = 1 - pow(1 - flea.saleChancePerMinute(l, content), minutes)
            if rng.chance(p) {
                sold.append(l)
                profile.credits += l.price
                flea.demand[l.item.defId] = max(0.5, (flea.demand[l.item.defId] ?? 1) * 0.94)     // flooding lowers price
            } else if now >= l.expiresAt {
                expired.append(l)
                if profile.stash.add(l.item, content) != 0 { profile.mailbox.append(l.item) }
            } else {
                var l2 = l; l2.listedAt = now; keep.append(l2)                         // re-roll from now next time
            }
        }
        flea.listings = keep
        flea.drift(content, now: now, rng: &rng)
        profile.flea = flea
        return (sold, expired)
    }

    /// Random demand walk toward 1.0 every hour.
    public mutating func drift(_ content: ContentDatabase, now: Double, rng: inout SeededRNG) {
        let hours = Int((now - lastDrift) / 3600)
        guard hours > 0 else { return }
        lastDrift = now
        for _ in 0..<min(hours, 48) {
            for id in content.items.keys.sorted() {
                var m = demand[id] ?? 1
                m += (1 - m) * 0.1 + rng.range(-0.06...0.06)
                demand[id] = clamp(m, 0.5, 1.8)
            }
        }
    }

    /// Buy a simulated offer from another "player" at market price × small random spread.
    public static func buyOffer(_ itemId: String, profile: inout Profile, content: ContentDatabase) throws {
        guard content.items[itemId]?.fleaBanned != true else { throw TradeError.banned }
        let p = Int(Double(profile.flea.marketPrice(itemId, content)) * 1.08)
        guard profile.credits >= p else { throw TradeError.notEnoughCredits }
        guard profile.stash.add(ItemInstance.make(itemId, content: content), content) == 0 else { throw TradeError.noSpace }
        profile.credits -= p
        profile.flea.demand[itemId] = min(1.8, (profile.flea.demand[itemId] ?? 1) * 1.02)
    }
}
