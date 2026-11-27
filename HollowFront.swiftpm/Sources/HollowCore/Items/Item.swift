/// Value tier used for colour-coded loot (white → red).
public enum Rarity: String, Codable, Sendable, CaseIterable, Comparable {
    case common, uncommon, rare, epic, legendary, exotic
    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    public static func < (a: Rarity, b: Rarity) -> Bool { a.rank < b.rank }
}

public enum ItemCategory: String, Codable, Sendable {
    case weapon, ammo, magazine, armor, helmet, headset, faceCover, rig, backpack, medical, food, key, valuable, barter, container, attachment, grenade, quest, melee, info
}

/// Static definition of an item type, loaded from Content/items.json.
public struct ItemDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var shortName: String
    public var category: ItemCategory
    public var width: Int
    public var height: Int
    public var weightKg: Double
    public var basePrice: Int
    public var rarity: Rarity
    public var maxStack: Int
    public var modelId: String?
    public var description: String
    /// Containers (rigs, backpacks, cases, secure pouch) have an inner grid.
    public var gridWidth: Int?
    public var gridHeight: Int?
    /// Equipment slot this item fits, if any.
    public var slot: EquipmentSlot?
    /// Barred from the flea market.
    public var fleaBanned: Bool?
    /// Container restriction: only these categories may go inside (cases).
    public var accepts: [ItemCategory]?

    public init(id: String, name: String, shortName: String, category: ItemCategory, width: Int, height: Int,
                weightKg: Double, basePrice: Int, rarity: Rarity, maxStack: Int = 1, modelId: String? = nil, description: String = "",
                gridWidth: Int? = nil, gridHeight: Int? = nil, slot: EquipmentSlot? = nil, fleaBanned: Bool? = nil, accepts: [ItemCategory]? = nil) {
        self.id = id; self.name = name; self.shortName = shortName; self.category = category
        self.width = max(1, width); self.height = max(1, height); self.weightKg = max(0, weightKg)
        self.basePrice = max(0, basePrice); self.rarity = rarity; self.maxStack = max(1, maxStack)
        self.modelId = modelId; self.description = description
        self.gridWidth = gridWidth; self.gridHeight = gridHeight; self.slot = slot; self.fleaBanned = fleaBanned; self.accepts = accepts
    }
}

public struct WeaponDefinition: Codable, Hashable, Sendable, Identifiable {
    public enum WeaponClass: String, Codable, Sendable { case pistol, smg, assaultRifle, battleRifle, dmr, sniper, shotgun, lmg }
    public enum FireMode: String, Codable, Sendable { case single, burst, auto, bolt, pump }
    public var id: String
    public var itemId: String
    public var weaponClass: WeaponClass
    public var caliber: String
    public var fireRateRPM: Double
    public var fireModes: [FireMode]
    public var muzzleVelocity: Double
    public var recoilVertical: Double
    public var recoilHorizontal: Double
    public var ergonomics: Double
    public var accuracyMOA: Double
    public var effectiveRange: Double
    public var magazineCapacity: Int
    /// Gunsmith: base attachment slots and mount family (e.g. "ak", "ar15", "mp5").
    public var slots: [String]?
    public var mount: String?
    public var suppressed: Bool?
}

public struct AmmoDefinition: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var itemId: String
    public var caliber: String
    public var damage: Double
    public var armorDamage: Double
    public var penetration: Int
    public var fragmentationChance: Double
    public var speedMultiplier: Double
    public var tracer: Bool
}

public struct ArmorDefinition: Codable, Hashable, Sendable, Identifiable {
    public enum Material: String, Codable, Sendable { case aramid, steel, ceramic, polyethylene, titanium }
    public enum Zone: String, Codable, Sendable { case head, face, thorax, stomach, arms }
    public var id: String
    public var itemId: String
    public var armorClass: Int
    public var maxDurability: Double
    public var material: Material
    public var zones: [Zone]
}
