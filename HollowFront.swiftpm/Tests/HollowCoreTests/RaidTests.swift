import XCTest
@testable import HollowCore

final class RaidTests: XCTestCase {
    func map() -> MapDefinition {
        MapDefinition(id: "m", name: "M", description: "", size: Vec2(200, 200), raidMinutes: 1, groundTexture: nil, groundColor: nil, fogColor: nil,
            blocks: nil, buildings: [BuildingSpec(pos: Vec3(0, 0, 0), size: Vec3(10, 3, 8), floors: 2, doors: ["s"])], zones: nil,
            spawns: [SpawnPoint(pos: Vec3(0, 0, 80), side: "south", yaw: nil)],
            extracts: [
                ExtractDefinition(id: "open", name: "Gate", kind: .alwaysOpen, pos: Vec3(0, 0, -90), radius: 5, sides: ["south"], seconds: 8),
                ExtractDefinition(id: "north", name: "N", kind: .alwaysOpen, pos: Vec3(50, 0, 0), radius: 5, sides: ["north"]),
                ExtractDefinition(id: "paid", name: "Boat", kind: .paid, pos: Vec3(20, 0, 0), radius: 5, cost: 5000),
                ExtractDefinition(id: "dam", name: "Dam", kind: .conditional, pos: Vec3(-20, 0, 0), radius: 5, requiresSwitch: "power"),
                ExtractDefinition(id: "pipe", name: "Pipe", kind: .conditional, pos: Vec3(-40, 0, 0), radius: 5, noBackpack: true),
                ExtractDefinition(id: "car", name: "Car", kind: .vehicle, pos: Vec3(40, 0, 40), radius: 5, cost: 1000, departsAt: 30),
            ], lootPoints: nil, aiSpawns: nil, routes: nil, switches: nil)
    }

    func state() -> RaidState { var r = SeededRNG(seed: 1); return RaidState(map: map(), mode: .standard, timeOfDay: .day, weather: .clear, spawnSide: "south", rng: &r) }

    func testSideFiltering() {
        XCTAssertFalse(state().extracts.contains { $0.id == "north" })
    }

    func testExtractCountdownAndDamageReset() {
        var s = state()
        let at = Vec3(0, 0, -90)
        for _ in 0..<(60 * 5) { s.tick(dt: 1.0 / 60, playerPos: at, damagedThisFrame: false, alive: true, hasItem: { _ in false }, wearingBackpack: true) }
        s.tick(dt: 1.0 / 60, playerPos: at, damagedThisFrame: true, alive: true, hasItem: { _ in false }, wearingBackpack: true)
        XCTAssertEqual(s.extractProgress?.remaining ?? 0, 8, accuracy: 0.01)
        var got: String?
        for _ in 0..<(60 * 9) where got == nil { got = s.tick(dt: 1.0 / 60, playerPos: at, damagedThisFrame: false, alive: true, hasItem: { _ in false }, wearingBackpack: true) }
        XCTAssertEqual(got, "open"); XCTAssertEqual(s.outcome, .extracted)
    }

    func testConditionalAndPaidExtracts() {
        var s = state()
        let dam = s.extracts.first { $0.id == "dam" }!
        XCTAssertEqual(s.availability(dam, hasItem: { _ in false }, wearingBackpack: false), .needsSwitch("power"))
        s.switches.insert("power")
        XCTAssertEqual(s.availability(dam, hasItem: { _ in false }, wearingBackpack: false), .open)
        let pipe = s.extracts.first { $0.id == "pipe" }!
        XCTAssertEqual(s.availability(pipe, hasItem: { _ in false }, wearingBackpack: true), .noBackpack)
        let paid = s.extracts.first { $0.id == "paid" }!
        XCTAssertEqual(s.availability(paid, hasItem: { _ in false }, wearingBackpack: true), .needsPayment(5000))
    }

    func testVehicleDeparts() {
        var s = state()
        for _ in 0..<40 { s.tick(dt: 1, playerPos: .zero, damagedThisFrame: false, alive: true, hasItem: { _ in false }, wearingBackpack: true) }
        XCTAssertEqual(s.availability(s.extracts.first { $0.id == "car" }!, hasItem: { _ in false }, wearingBackpack: true), .departed)
    }

    func testTimerRunsOutMIA() {
        var s = state()
        for _ in 0..<61 { s.tick(dt: 1, playerPos: .zero, damagedThisFrame: false, alive: true, hasItem: { _ in false }, wearingBackpack: true) }
        XCTAssertEqual(s.outcome, .missingInAction)
    }

    func testBuildingExpansionHasDoorGapAndStairs() {
        let blocks = BuildingSpec(pos: .zero, size: Vec3(10, 3, 8), floors: 2, doors: ["s"]).blocks()
        // Player walking north into the south door at x=0 must not be blocked at ground level.
        let southWalls = blocks.filter { $0.kind == "wall" && $0.pos.z > 3.5 && $0.pos.y == 0 }
        XCTAssertFalse(southWalls.contains { $0.box.contains(Vec3(0, 1, 3.9)) })
        XCTAssertTrue(blocks.contains { $0.kind == "roof" })
        XCTAssertGreaterThan(blocks.filter { $0.kind == "floor" }.count, 5)
        // Walk into the building through the door with collision.
        var m = PlayerMovement(position: Vec3(0, 0, 8))
        m.bounds = 1000
        for _ in 0..<240 { m.step(MovementInput(move: Vec2(0, 0.6)), dt: 1.0 / 60, colliders: blocks.colliders) }
        XCTAssertLessThan(m.position.z, 3)
    }

    func testLootTableRolls() {
        var db = ContentDatabase()
        db.setItemsForTesting([
            ItemDefinition(id: "junk", name: "J", shortName: "J", category: .barter, width: 1, height: 1, weightKg: 0.1, basePrice: 100, rarity: .common),
            ItemDefinition(id: "gold", name: "G", shortName: "G", category: .valuable, width: 1, height: 1, weightKg: 0.1, basePrice: 90000, rarity: .legendary),
            ItemDefinition(id: "ammo", name: "A", shortName: "A", category: .ammo, width: 1, height: 1, weightKg: 0.01, basePrice: 10, rarity: .common, maxStack: 60),
        ])
        let t = LootTable(id: "t", rolls: [3, 3], entries: [LootEntry(itemId: "junk", weight: 90), LootEntry(itemId: "gold", weight: 2), LootEntry(itemId: "ammo", weight: 30, count: [10, 20]), LootEntry(itemId: "missing", weight: 100)])
        var rng = SeededRNG(seed: 5)
        var gold1 = 0, gold2 = 0
        for _ in 0..<500 {
            let items = t.roll(db, rng: &rng)
            XCTAssertEqual(items.count, 3)
            XCTAssertTrue(items.allSatisfy { $0.foundInRaid })
            for a in items where a.defId == "ammo" { XCTAssertTrue((10...20).contains(a.count)) }
            gold1 += items.filter { $0.defId == "gold" }.count
            gold2 += t.roll(db, rng: &rng, quality: 1.45).filter { $0.defId == "gold" }.count
        }
        XCTAssertGreaterThan(gold2, gold1)
    }

    func testXP() {
        XCTAssertGreaterThan(RaidResult.computeXP(kills: [.raider], extracted: true, lootValue: 50000, duration: 600, healed: 0),
                             RaidResult.computeXP(kills: [.raider], extracted: false, lootValue: 50000, duration: 600, healed: 0))
    }
}
