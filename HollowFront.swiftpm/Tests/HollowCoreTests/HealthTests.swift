import XCTest
@testable import HollowCore

final class HealthTests: XCTestCase {
    let vest = ArmorDefinition(id: "a", itemId: "i", armorClass: 4, maxDurability: 60, material: .ceramic, zones: [.thorax, .stomach])
    func ammo(pen: Int, dmg: Double = 50) -> AmmoDefinition {
        AmmoDefinition(id: "x", itemId: "x", caliber: "c", damage: dmg, armorDamage: 40, penetration: pen,
                       fragmentationChance: 0, speedMultiplier: 1, tracer: false)
    }

    func testPenetrationChanceShape() {
        XCTAssertEqual(ArmorResolver.penetrationChance(penetration: 6, armorClass: 0, durabilityFraction: 1), 1)
        let high = ArmorResolver.penetrationChance(penetration: 6, armorClass: 4, durabilityFraction: 1)
        let equal = ArmorResolver.penetrationChance(penetration: 4, armorClass: 4, durabilityFraction: 1)
        let low = ArmorResolver.penetrationChance(penetration: 2, armorClass: 4, durabilityFraction: 1)
        XCTAssertGreaterThan(high, equal); XCTAssertGreaterThan(equal, low)
        XCTAssertEqual(low, 0)
        XCTAssertGreaterThan(ArmorResolver.penetrationChance(penetration: 3, armorClass: 4, durabilityFraction: 0.2),
                             ArmorResolver.penetrationChance(penetration: 3, armorClass: 4, durabilityFraction: 1))
    }

    func testLowPenIsBlockedAndArmorWears() {
        var rng = SeededRNG(seed: 7)
        var armor: ArmorPiece? = ArmorPiece(def: vest)
        let r = ArmorResolver.resolve(ammo: ammo(pen: 1), armor: &armor, part: .thorax, rng: &rng)
        XCTAssertEqual(r.outcome, .blocked)
        XCTAssertLessThan(r.fleshDamage, 10)
        XCTAssertLessThan(armor?.durability ?? 99, 60)
    }

    func testUncoveredPartIgnoresArmor() {
        var rng = SeededRNG(seed: 1)
        var armor: ArmorPiece? = ArmorPiece(def: vest)
        let r = ArmorResolver.resolve(ammo: ammo(pen: 1), armor: &armor, part: .head, rng: &rng)
        XCTAssertEqual(r.outcome, .unarmored); XCTAssertEqual(r.fleshDamage, 50)
        XCTAssertEqual(armor?.durability, 60)
    }

    func testHighPenMostlyPenetrates() {
        var rng = SeededRNG(seed: 3); var pens = 0
        for _ in 0..<200 {
            var armor: ArmorPiece? = ArmorPiece(def: vest)
            if ArmorResolver.resolve(ammo: ammo(pen: 6), armor: &armor, part: .thorax, rng: &rng).outcome == .penetrated { pens += 1 }
        }
        XCTAssertGreaterThan(pens, 170)
    }

    func testHeadshotKills() {
        var h = Health(); var rng = SeededRNG(seed: 1)
        h.damage(40, to: .head, rng: &rng)
        XCTAssertTrue(h.isDead); XCTAssertEqual(h.killedBy, .head)
    }

    func testDestroyedLimbSpreadsDamage() {
        var h = Health(); var rng = SeededRNG(seed: 1)
        h.damage(70, to: .leftArm, rng: &rng, canBleed: false)
        XCTAssertTrue(h[.leftArm].destroyed); XCTAssertFalse(h.isDead)
        let before = h[.thorax].hp
        h.damage(60, to: .leftArm, rng: &rng, canBleed: false)
        XCTAssertLessThan(h[.thorax].hp, before)
    }

    func testBleedingDrainsAndBandageStops() throws {
        var h = Health(); var rng = SeededRNG(seed: 1)
        h.addEffect(.lightBleed, .stomach)
        h.tick(dt: 10)
        XCTAssertLessThan(h[.stomach].hp, 70)
        let bandage = MedDefinition(id: "m", itemId: "i", cures: [.lightBleed])
        var st = MedState(def: bandage)
        try Medical.apply(bandage, state: &st, to: .thorax, health: &h)   // finds the bleed on another part
        XCTAssertFalse(h.bleeding); XCTAssertTrue(st.depleted)
        XCTAssertThrowsError(try Medical.apply(bandage, state: &st, to: .thorax, health: &h))
        _ = rng.next()
    }

    func testMedkitHealsFromPool() throws {
        var h = Health(); var rng = SeededRNG(seed: 1)
        h.damage(30, to: .thorax, rng: &rng, canBleed: false)
        let kit = MedDefinition(id: "k", itemId: "i", hpPool: 20, cures: [])
        var st = MedState(def: kit)
        try Medical.apply(kit, state: &st, to: .thorax, health: &h)
        XCTAssertEqual(h[.thorax].hp, 75, accuracy: 0.01); XCTAssertTrue(st.depleted)
    }

    func testFractureBlocksSprintUntilPainkiller() throws {
        var h = Health()
        h.addEffect(.fracture, .leftLeg)
        XCTAssertFalse(h.canSprint)
        let pk = MedDefinition(id: "p", itemId: "i", grants: ["painkiller": 240])
        var st = MedState(def: pk)
        try Medical.apply(pk, state: &st, to: .head, health: &h)
        XCTAssertTrue(h.canSprint)
    }

    func testSurgeryRestoresDestroyedLimb() throws {
        var h = Health(); var rng = SeededRNG(seed: 1)
        h.damage(70, to: .rightLeg, rng: &rng, canBleed: false)
        let kit = MedDefinition(id: "s", itemId: "i", uses: 2, restoresDestroyed: true)
        var st = MedState(def: kit)
        XCTAssertThrowsError(try { var s2 = MedState(def: MedDefinition(id: "b", itemId: "i", cures: [.lightBleed])); try Medical.apply(MedDefinition(id: "b", itemId: "i", cures: [.lightBleed]), state: &s2, to: .rightLeg, health: &h) }())
        try Medical.apply(kit, state: &st, to: .rightLeg, health: &h)
        XCTAssertFalse(h[.rightLeg].destroyed); XCTAssertLessThan(h[.rightLeg].maxHP, 65)
    }

    func testDehydrationKillsEventually() {
        var h = Health(); h.hydration = 0
        for _ in 0..<10_000 { h.tick(dt: 1) }
        XCTAssertTrue(h.isDead)
    }
}
