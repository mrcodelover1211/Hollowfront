public struct LootEntry: Codable, Sendable, Equatable {
    public var itemId: String
    public var weight: Double
    public var count: [Int]?          // [min, max] for stacks
}

public struct LootTable: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var rolls: [Int]           // [min, max]
    public var entries: [LootEntry]
    public var emptyWeight: Double?

    /// Roll items. `quality` > 1 (hot zones, Lockdown/Blackout) biases toward rarer, pricier entries.
    public func roll(_ content: ContentDatabase, rng: inout SeededRNG, quality: Double = 1) -> [ItemInstance] {
        let n = rng.int(max(0, rolls.first ?? 1)...max(rolls.first ?? 1, rolls.last ?? 1))
        let weighted = entries.compactMap { e -> (LootEntry, Double)? in
            guard let def = content.items[e.itemId] else { return nil }
            let rarityBoost = pow(quality, Double(Rarity.allCases.firstIndex(of: def.rarity) ?? 0))
            return (e, e.weight * rarityBoost)
        }
        let total = weighted.reduce(0) { $0 + $1.1 } + (emptyWeight ?? 0)
        guard total > 0 else { return [] }
        var out: [ItemInstance] = []
        for _ in 0..<n {
            var r = rng.unit() * total
            for (e, w) in weighted {
                r -= w
                if r <= 0 {
                    let c = e.count.map { rng.int(max(1, $0.first ?? 1)...max($0.first ?? 1, $0.last ?? 1)) } ?? 1
                    out.append(ItemInstance.make(e.itemId, count: c, content: content, foundInRaid: true))
                    break
                }
            }
        }
        return out
    }
}

/// Container sizes used when a loot point is opened.
public enum ContainerKind {
    public static func grid(for kind: String) -> (Int, Int) {
        switch kind {
        case "jacket": (2, 2); case "pc": (2, 2); case "safe": (3, 3); case "weapon_crate": (5, 4)
        case "medbox": (3, 3); case "filing": (4, 3); case "body": (6, 5); case "duffle": (4, 4); case "loose": (2, 1)
        default: (4, 4)
        }
    }
    public static func searchTimePerItem(_ kind: String) -> Double { kind == "loose" ? 0.2 : 0.7 }
}

import Foundation
