import XCTest
@testable import HollowCore

final class InventoryTests: XCTestCase {
    var content: ContentDatabase = {
        var db = ContentDatabase()
        db.setItemsForTesting([
            ItemDefinition(id: "rifle", name: "Rifle", shortName: "R", category: .weapon, width: 5, height: 2, weightKg: 3.5, basePrice: 40000, rarity: .common),
            ItemDefinition(id: "medkit", name: "Medkit", shortName: "M", category: .medical, width: 2, height: 1, weightKg: 0.4, basePrice: 8000, rarity: .common),
            ItemDefinition(id: "ammo", name: "Ammo", shortName: "A", category: .ammo, width: 1, height: 1, weightKg: 0.01, basePrice: 100, rarity: .common, maxStack: 60),
            ItemDefinition(id: "bag", name: "Bag", shortName: "B", category: .backpack, width: 4, height: 4, weightKg: 1, basePrice: 9000, rarity: .common, gridWidth: 5, gridHeight: 5),
            ItemDefinition(id: "rig", name: "Rig", shortName: "Rg", category: .rig, width: 3, height: 3, weightKg: 0.8, basePrice: 5000, rarity: .common, gridWidth: 4, gridHeight: 2),
            ItemDefinition(id: "medcase", name: "Med case", shortName: "MC", category: .container, width: 2, height: 2, weightKg: 1, basePrice: 1, rarity: .common, gridWidth: 4, gridHeight: 4, accepts: [.medical]),
        ])
        db.setWeaponsForTesting([WeaponDefinition(id: "w", itemId: "rifle", weaponClass: .assaultRifle, caliber: "c", fireRateRPM: 600, fireModes: [.auto], muzzleVelocity: 900, recoilVertical: 1, recoilHorizontal: 1, ergonomics: 50, accuracyMOA: 3, effectiveRange: 300, magazineCapacity: 30)])
        return db
    }()

    func testPlaceAndOverlap() {
        var g = ItemGrid(width: 6, height: 4)
        let r = ItemInstance(defId: "rifle")
        XCTAssertTrue(g.place(r, x: 0, y: 0, rotated: false, content))
        XCTAssertFalse(g.canPlace(ItemInstance(defId: "medkit"), x: 4, y: 1, rotated: false, content))
        XCTAssertTrue(g.canPlace(ItemInstance(defId: "medkit"), x: 0, y: 2, rotated: false, content))
        XCTAssertFalse(g.canPlace(ItemInstance(defId: "rifle"), x: 2, y: 2, rotated: false, content))  // out of bounds
    }

    func testRotationFits() {
        var g = ItemGrid(width: 2, height: 5)
        let r = ItemInstance(defId: "rifle")
        let fit = g.firstFit(r, content)
        XCTAssertEqual(fit?.rotated, true)
        XCTAssertTrue(g.place(r, x: 0, y: 0, rotated: true, content))
    }

    func testStacking() {
        var g = ItemGrid(width: 2, height: 1)
        XCTAssertEqual(g.add(ItemInstance(defId: "ammo", count: 50), content), 0)
        XCTAssertEqual(g.add(ItemInstance(defId: "ammo", count: 50), content), 0)
        XCTAssertEqual(g.count(of: "ammo"), 100)
        XCTAssertEqual(g.add(ItemInstance(defId: "ammo", count: 30), content), 10)
        XCTAssertEqual(g.take("ammo", count: 70), 70)
        XCTAssertEqual(g.count(of: "ammo"), 50)
    }

    func testSplit() {
        var g = ItemGrid(width: 3, height: 1)
        let a = ItemInstance(defId: "ammo", count: 40)
        g.add(a, content)
        let id = g.split(a.id, count: 15, content)
        XCTAssertNotNil(id)
        XCTAssertEqual(g.find(a.id)?.count, 25)
        XCTAssertEqual(g.count(of: "ammo"), 40)
    }

    func testCaseRestriction() {
        let mc = ItemInstance.make("medcase", content: content)
        XCTAssertFalse(mc.grid!.accepts(ItemInstance(defId: "ammo"), content))
        XCTAssertTrue(mc.grid!.accepts(ItemInstance(defId: "medkit"), content))
    }

    func testEquipAndWeightAndQuickAdd() {
        var inv = PlayerInventory()
        XCTAssertNil(inv.equip(ItemInstance.make("rifle", content: content), in: .primary, content))
        XCTAssertNotNil(inv.equip(ItemInstance.make("medkit", content: content), in: .helmet, content))  // rejected → returned
        inv.equip(ItemInstance.make("bag", content: content), in: .backpack, content)
        inv.equip(ItemInstance.make("rig", content: content), in: .rig, content)
        for _ in 0..<8 { XCTAssertTrue(inv.quickAdd(ItemInstance.make("medkit", content: content), content)) }
        XCTAssertEqual(inv.count(of: "medkit"), 8)
        XCTAssertEqual(inv.totalWeight(content), 3.5 + 1 + 0.8 + 8 * 0.4, accuracy: 0.001)
    }

    func testDeathKeepsOnlyPouch() {
        var inv = PlayerInventory()
        inv.equip(ItemInstance.make("rifle", content: content), in: .primary, content)
        inv.equipment[.pouch]!.grid!.add(ItemInstance(defId: "medkit"), content)
        inv.pockets.add(ItemInstance(defId: "ammo", count: 20), content)
        let (kept, lost) = inv.afterDeath()
        XCTAssertEqual(kept.count(of: "medkit"), 1)
        XCTAssertEqual(kept.count(of: "rifle"), 0)
        XCTAssertEqual(lost.count, 2)
    }

    func testAutoSortRepacks() {
        var g = ItemGrid(width: 5, height: 3)
        g.place(ItemInstance(defId: "medkit"), x: 3, y: 2, rotated: false, content)
        g.place(ItemInstance(defId: "ammo"), x: 0, y: 0, rotated: false, content)
        let left = g.autoSort(content)
        XCTAssertTrue(left.isEmpty)
        XCTAssertEqual(g.placement(of: g.items.first { $0.item.defId == "medkit" }!.item.id)?.x, 0)
    }

    func testEncumbrance() {
        XCTAssertEqual(Encumbrance.of(weightKg: 10), .normal)
        XCTAssertEqual(Encumbrance.of(weightKg: 30), .heavy)
        XCTAssertEqual(Encumbrance.of(weightKg: 70), .overweight)
    }

    func testCodableRoundTrip() throws {
        var inv = PlayerInventory()
        inv.equip(ItemInstance.make("bag", content: content), in: .backpack, content)
        inv.equipment[.backpack]!.grid!.add(ItemInstance(defId: "ammo", count: 30), content)
        let data = try JSONEncoder().encode(inv)
        let back = try JSONDecoder().decode(PlayerInventory.self, from: data)
        XCTAssertEqual(back, inv)
    }
}

final class GridMoveTests: XCTestCase {
    func testProfileMoveStashToPocketsAndBack() {
        var db = ContentDatabase()
        db.setItemsForTesting([ItemDefinition(id: "a", name: "A", shortName: "A", category: .ammo, width: 1, height: 1, weightKg: 0, basePrice: 1, rarity: .common, maxStack: 50),
                               ItemDefinition(id: "big", name: "B", shortName: "B", category: .barter, width: 2, height: 2, weightKg: 0, basePrice: 1, rarity: .common)])
        var p = Profile()
        let a = ItemInstance(defId: "a", count: 20); p.stash.add(a, db)
        let big = ItemInstance(defId: "big"); p.stash.add(big, db)
        XCTAssertTrue(p.moveItem(a.id, from: .stash, to: .pockets, x: 2, y: 0, rotated: false, content: db))
        XCTAssertEqual(p.loadout.pockets.placement(of: a.id)?.x, 2)
        XCTAssertFalse(p.moveItem(big.id, from: .stash, to: .pockets, x: 0, y: 0, rotated: false, content: db))   // 2×2 doesn't fit 4×1
        XCTAssertNotNil(p.stash.find(big.id))                                                                      // unchanged on failure
        // Merge stacks on drop.
        let b = ItemInstance(defId: "a", count: 10); p.stash.add(b, db)
        XCTAssertTrue(p.moveItem(b.id, from: .stash, to: .pockets, x: 2, y: 0, rotated: false, content: db))
        XCTAssertEqual(p.loadout.pockets.find(a.id)?.count, 30)
        XCTAssertTrue(p.moveItem(a.id, from: .pockets, to: .slot(.pouch), x: 1, y: 1, rotated: false, content: db))
    }
}
