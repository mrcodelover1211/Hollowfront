import Foundation

public enum EquipmentSlot: String, Codable, Sendable, CaseIterable {
    case helmet, headset, faceCover, armor, rig, backpack, primary, primary2, secondary, melee, pouch
}

/// A concrete item. Containers own child grids; weapons own their magazine + attachments.
public struct ItemInstance: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var defId: String
    public var count: Int
    public var foundInRaid: Bool
    public var durability: Double?
    public var grid: ItemGrid?
    public var magazine: Magazine?
    public var attachments: [String: ItemInstance]?   // slot name → attachment (gunsmith)
    public var med: MedState?
    public var insured: Bool?
    public var examined: Bool?

    public init(defId: String, count: Int = 1, foundInRaid: Bool = false, id: String = UUID().uuidString) {
        self.id = id; self.defId = defId; self.count = max(1, count); self.foundInRaid = foundInRaid
    }

    /// Create with container grid / med resource initialised from content.
    public static func make(_ defId: String, count: Int = 1, content: ContentDatabase, foundInRaid: Bool = false) -> ItemInstance {
        var i = ItemInstance(defId: defId, count: count, foundInRaid: foundInRaid)
        if let d = content.items[defId] {
            i.count = min(max(1, count), d.maxStack)
            if let w = d.gridWidth, let h = d.gridHeight { i.grid = ItemGrid(width: w, height: h, accepts: d.accepts) }
            if let a = content.armor.values.first(where: { $0.itemId == defId }) { i.durability = a.maxDurability }
        }
        if let m = content.meds.values.first(where: { $0.itemId == defId }) { i.med = MedState(def: m) }
        return i
    }

    /// Total weight including contents.
    public func weight(_ content: ContentDatabase) -> Double {
        let own = (content.items[defId]?.weightKg ?? 0) * Double(count)
        let inner = grid?.items.reduce(0) { $0 + $1.item.weight(content) } ?? 0
        let mag = Double(magazine?.count ?? 0) * 0.012
        let att = attachments?.values.reduce(0) { $0 + $1.weight(content) } ?? 0
        return own + inner + mag + att
    }

    /// Market value including contents.
    public func value(_ content: ContentDatabase) -> Int {
        let own = (content.items[defId]?.basePrice ?? 0) * count
        let inner = grid?.items.reduce(0) { $0 + $1.item.value(content) } ?? 0
        let att = attachments?.values.reduce(0) { $0 + $1.value(content) } ?? 0
        return own + inner + att
    }

    /// Every item including nested ones (depth-first).
    public var flattened: [ItemInstance] {
        var out = [self]
        for p in grid?.items ?? [] { out += p.item.flattened }
        for a in attachments?.values.map({ $0 }) ?? [] { out += a.flattened }
        return out
    }
}

public struct GridPlacement: Codable, Sendable, Equatable {
    public var item: ItemInstance
    public var x: Int
    public var y: Int
    public var rotated: Bool
}

/// Tetris-style grid. Item footprint comes from its definition (w×h, swapped when rotated).
public struct ItemGrid: Codable, Sendable, Equatable {
    public var width: Int
    public var height: Int
    public var accepts: [ItemCategory]?
    public private(set) var items: [GridPlacement] = []

    public init(width: Int, height: Int, accepts: [ItemCategory]? = nil) {
        self.width = max(1, width); self.height = max(1, height); self.accepts = accepts
    }

    public static func size(of item: ItemInstance, _ content: ContentDatabase, rotated: Bool) -> (w: Int, h: Int) {
        let d = content.items[item.defId]
        let w = d?.width ?? 1, h = d?.height ?? 1
        return rotated ? (h, w) : (w, h)
    }

    public func occupied(except id: String? = nil, _ content: ContentDatabase) -> [[Bool]] {
        var g = Array(repeating: Array(repeating: false, count: width), count: height)
        for p in items where p.item.id != id {
            let s = Self.size(of: p.item, content, rotated: p.rotated)
            for yy in p.y..<min(height, p.y + s.h) { for xx in p.x..<min(width, p.x + s.w) { g[yy][xx] = true } }
        }
        return g
    }

    public func accepts(_ item: ItemInstance, _ content: ContentDatabase) -> Bool {
        guard let accepts else { return true }
        guard let cat = content.items[item.defId]?.category else { return false }
        return accepts.contains(cat)
    }

    public func canPlace(_ item: ItemInstance, x: Int, y: Int, rotated: Bool, _ content: ContentDatabase) -> Bool {
        guard accepts(item, content) else { return false }
        // A container can't go inside itself.
        if item.grid != nil, item.flattened.contains(where: { $0.grid == self && $0.id == item.id }) { return false }
        let s = Self.size(of: item, content, rotated: rotated)
        guard x >= 0, y >= 0, x + s.w <= width, y + s.h <= height else { return false }
        let occ = occupied(except: item.id, content)
        for yy in y..<y + s.h { for xx in x..<x + s.w where occ[yy][xx] { return false } }
        return true
    }

    @discardableResult
    public mutating func place(_ item: ItemInstance, x: Int, y: Int, rotated: Bool, _ content: ContentDatabase) -> Bool {
        guard canPlace(item, x: x, y: y, rotated: rotated, content) else { return false }
        items.removeAll { $0.item.id == item.id }
        items.append(GridPlacement(item: item, x: x, y: y, rotated: rotated))
        return true
    }

    /// First free spot scanning rows, trying unrotated then rotated.
    public func firstFit(_ item: ItemInstance, _ content: ContentDatabase) -> (x: Int, y: Int, rotated: Bool)? {
        for rot in [false, true] {
            for y in 0..<height { for x in 0..<width where canPlace(item, x: x, y: y, rotated: rot, content) { return (x, y, rot) } }
        }
        return nil
    }

    /// Merge into existing stacks first, then place the remainder. Returns the count that did not fit.
    @discardableResult
    public mutating func add(_ item: ItemInstance, _ content: ContentDatabase) -> Int {
        var remaining = item
        let maxStack = content.items[item.defId]?.maxStack ?? 1
        if maxStack > 1 {
            for i in items.indices where items[i].item.defId == item.defId && items[i].item.count < maxStack {
                let move = min(maxStack - items[i].item.count, remaining.count)
                items[i].item.count += move; remaining.count -= move
                if remaining.count == 0 { return 0 }
            }
        }
        if let spot = firstFit(remaining, content) { place(remaining, x: spot.x, y: spot.y, rotated: spot.rotated, content); return 0 }
        return remaining.count
    }

    @discardableResult
    public mutating func remove(_ id: String) -> ItemInstance? {
        guard let i = items.firstIndex(where: { $0.item.id == id }) else { return nil }
        return items.remove(at: i).item
    }

    public func find(_ id: String) -> ItemInstance? { items.first { $0.item.id == id }?.item }
    public func placement(of id: String) -> GridPlacement? { items.first { $0.item.id == id } }

    public mutating func modify(_ id: String, _ body: (inout ItemInstance) -> Void) {
        guard let i = items.firstIndex(where: { $0.item.id == id }) else { return }
        body(&items[i].item)
    }

    /// Split `n` off a stack into a new free cell. Returns the new item id.
    public mutating func split(_ id: String, count n: Int, _ content: ContentDatabase) -> String? {
        guard let i = items.firstIndex(where: { $0.item.id == id }), n > 0, n < items[i].item.count else { return nil }
        var part = items[i].item; part.id = UUID().uuidString; part.count = n
        guard let spot = firstFit(part, content) else { return nil }
        items[i].item.count -= n
        place(part, x: spot.x, y: spot.y, rotated: spot.rotated, content)
        return part.id
    }

    public func count(of defId: String) -> Int { items.filter { $0.item.defId == defId }.reduce(0) { $0 + $1.item.count } }

    /// Remove up to `n` of a def (stacks), returns removed count.
    @discardableResult
    public mutating func take(_ defId: String, count n: Int) -> Int {
        var left = n
        for i in items.indices.reversed() where items[i].item.defId == defId && left > 0 {
            let t = min(left, items[i].item.count)
            items[i].item.count -= t; left -= t
            if items[i].item.count == 0 { items.remove(at: i) }
        }
        return n - left
    }

    /// Sort by size (largest first) then name, repacking. Items that no longer fit are returned.
    public mutating func autoSort(_ content: ContentDatabase) -> [ItemInstance] {
        let all = items.map(\.item).sorted {
            let a = Self.size(of: $0, content, rotated: false), b = Self.size(of: $1, content, rotated: false)
            return a.w * a.h != b.w * b.h ? a.w * a.h > b.w * b.h : $0.defId < $1.defId
        }
        items.removeAll()
        var leftover: [ItemInstance] = []
        for it in all { if let s = firstFit(it, content) { place(it, x: s.x, y: s.y, rotated: s.rotated, content) } else { leftover.append(it) } }
        return leftover
    }
}

/// Everything the player carries into a raid.
public struct PlayerInventory: Codable, Sendable, Equatable {
    public var equipment: [EquipmentSlot: ItemInstance] = [:]
    public var pockets = ItemGrid(width: 4, height: 1)
    public static let pouchSizes = [(2, 2), (3, 2), (3, 3)]

    public init(pouchLevel: Int = 0) {
        let (w, h) = Self.pouchSizes[clamp(pouchLevel, 0, Self.pouchSizes.count - 1)]
        var pouch = ItemInstance(defId: "item.secure_pouch", id: "pouch")
        pouch.grid = ItemGrid(width: w, height: h)
        equipment[.pouch] = pouch
    }

    public func canEquip(_ item: ItemInstance, in slot: EquipmentSlot, _ content: ContentDatabase) -> Bool {
        guard let d = content.items[item.defId] else { return false }
        if let s = d.slot { return s == slot || (s == .primary && slot == .primary2) }
        switch (d.category, slot) {
        case (.weapon, .primary), (.weapon, .primary2): return content.weapons.values.contains { $0.itemId == d.id && $0.weaponClass != .pistol }
        case (.weapon, .secondary): return content.weapons.values.contains { $0.itemId == d.id && $0.weaponClass == .pistol }
        case (.helmet, .helmet), (.armor, .armor), (.rig, .rig), (.backpack, .backpack), (.headset, .headset),
             (.faceCover, .faceCover), (.melee, .melee): return true
        default: return false
        }
    }

    @discardableResult
    public mutating func equip(_ item: ItemInstance, in slot: EquipmentSlot, _ content: ContentDatabase) -> ItemInstance? {
        guard canEquip(item, in: slot, content), slot != .pouch else { return item }
        let old = equipment[slot]
        equipment[slot] = item
        return old
    }

    /// Grids the player can stash loot into, in quick-move priority order.
    public var lootGridSlots: [EquipmentSlot] { [.rig, .backpack] }

    /// Quick-move: rig → pockets → backpack → pouch (pouch last so it isn't filled with junk).
    @discardableResult
    public mutating func quickAdd(_ item: ItemInstance, _ content: ContentDatabase, allowPouch: Bool = false) -> Bool {
        var it = item
        if equipment[.rig]?.grid != nil {
            let left = equipment[.rig]!.grid!.add(it, content); if left == 0 { return true }; it.count = left
        }
        let lp = pockets.add(it, content); if lp == 0 { return true }; it.count = lp
        if equipment[.backpack]?.grid != nil {
            let left = equipment[.backpack]!.grid!.add(it, content); if left == 0 { return true }; it.count = left
        }
        if allowPouch, equipment[.pouch]?.grid != nil {
            let left = equipment[.pouch]!.grid!.add(it, content); if left == 0 { return true }
        }
        return false
    }

    public func totalWeight(_ content: ContentDatabase) -> Double {
        equipment.values.reduce(0) { $0 + $1.weight(content) } + pockets.items.reduce(0) { $0 + $1.item.weight(content) }
    }
    public func totalValue(_ content: ContentDatabase) -> Int {
        equipment.filter { $0.key != .pouch }.values.reduce(0) { $0 + $1.value(content) }
            + pockets.items.reduce(0) { $0 + $1.item.value(content) }
    }
    public var allItems: [ItemInstance] {
        equipment.values.flatMap(\.flattened) + pockets.items.flatMap { $0.item.flattened }
    }
    public func count(of defId: String) -> Int {
        allItems.filter { $0.defId == defId }.reduce(0) { $0 + $1.count }
    }

    /// Remove items by def from pockets/rig/backpack/pouch. Returns removed count.
    @discardableResult
    public mutating func take(_ defId: String, count n: Int) -> Int {
        var left = n
        left -= pockets.take(defId, count: left)
        for s in [EquipmentSlot.rig, .backpack, .pouch] where left > 0 {
            if equipment[s]?.grid != nil { left -= equipment[s]!.grid!.take(defId, count: left) }
        }
        return n - left
    }

    /// On death: everything is lost except the secure pouch (returned as a fresh inventory) and the list of lost items.
    public func afterDeath() -> (kept: PlayerInventory, lost: [ItemInstance]) {
        var kept = PlayerInventory()
        kept.equipment[.pouch] = equipment[.pouch]
        let lost = equipment.filter { $0.key != .pouch }.values.map { $0 } + pockets.items.map(\.item)
        return (kept, lost)
    }

    /// Grids used for searching for an item by id across the inventory.
    public mutating func removeAnywhere(_ id: String) -> ItemInstance? {
        if let it = pockets.remove(id) { return it }
        for s in EquipmentSlot.allCases {
            if equipment[s]?.id == id { return equipment.removeValue(forKey: s) }
            if equipment[s]?.grid != nil, let it = equipment[s]!.grid!.remove(id) { return it }
        }
        return nil
    }
}

/// Weight penalty states.
public enum Encumbrance: Sendable, Equatable {
    case normal, heavy, overweight
    public static func of(weightKg w: Double, strengthLevel: Int = 0) -> Encumbrance {
        let bonus = Double(strengthLevel) * 0.5
        return w > 60 + bonus ? .overweight : w > 25 + bonus ? .heavy : .normal
    }
}
