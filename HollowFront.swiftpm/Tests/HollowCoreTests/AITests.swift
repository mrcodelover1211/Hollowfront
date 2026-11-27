import XCTest
@testable import HollowCore

final class AITests: XCTestCase {
    func content() -> ContentDatabase {
        var db = ContentDatabase()
        db.setItemsForTesting([ItemDefinition(id: "item.gun", name: "Gun", shortName: "G", category: .weapon, width: 4, height: 2, weightKg: 3, basePrice: 1000, rarity: .common)])
        db.setWeaponsForTesting([WeaponDefinition(id: "wpn.gun", itemId: "item.gun", weaponClass: .assaultRifle, caliber: "c", fireRateRPM: 600, fireModes: [.auto], muzzleVelocity: 800, recoilVertical: 100, recoilHorizontal: 100, ergonomics: 50, accuracyMOA: 3, effectiveRange: 300, magazineCapacity: 30)])
        db.setAmmoForTesting([AmmoDefinition(id: "ammo.c", itemId: "item.c", caliber: "c", damage: 45, armorDamage: 30, penetration: 3, fragmentationChance: 0, speedMultiplier: 1, tracer: false)])
        return db
    }

    func setup(raiderAt: Vec3, yaw: Double = 0) -> (CombatWorld, AISystem, Int) {
        var w = CombatWorld(content: content(), seed: 3)
        w.spawn(.player, faction: .player, name: "P", at: .zero, id: 0)
        let id = w.spawn(.raider, faction: .raider, name: "R", at: raiderAt)
        w.update(id) { $0.yaw = yaw }
        var rng = SeededRNG(seed: 1)
        var ai = AISystem()
        ai.add(AILoadouts.make(kind: .raider, actorId: id, home: raiderAt, content: w.content, rng: &rng).agent)
        return (w, ai, id)
    }

    func run(_ w: inout CombatWorld, _ ai: inout AISystem, seconds: Double, ctx: (Double) -> AIContext = { AIContext(time: $0) }) {
        var t = 0.0
        for _ in 0..<Int(seconds * 30) { t += 1.0 / 30; ai.update(dt: 1.0 / 30, world: &w, ctx: ctx(t)); w.step(dt: 1.0 / 30) }
    }

    func testRelations() {
        let p = Actor(id: 0, kind: .player, faction: .player, name: "", position: .zero)
        let r = Actor(id: 1, kind: .raider, faction: .raider, name: "", position: .zero)
        let r2 = Actor(id: 2, kind: .raider, faction: .raider, name: "", position: .zero)
        let o1 = Actor(id: 3, kind: .rivalOperator, faction: .operatorAI, name: "", position: .zero)
        let o2 = Actor(id: 4, kind: .rivalOperator, faction: .operatorAI, name: "", position: .zero)
        XCTAssertTrue(Relations.hostile(p, r)); XCTAssertFalse(Relations.hostile(r, r2)); XCTAssertTrue(Relations.hostile(o1, o2))
    }

    func testFacingRaiderSpotsAndShootsPlayer() {
        // Raider at z=-30 facing +Z (yaw = pi) toward the player at origin.
        var (w, ai, id) = setup(raiderAt: Vec3(0, 0, -30), yaw: .pi)
        ai.modify(id) { $0.state = .guard_ }
        run(&w, &ai, seconds: 6)
        XCTAssertEqual(ai.agent(id)?.targetId, 0)
        XCTAssertLessThan(w.player!.health.total, w.player!.health.maxTotal, "raider should have hit the player")
    }

    func testRaiderFacingAwayDoesNotSeeButHearsGunshot() {
        var (w, ai, id) = setup(raiderAt: Vec3(0, 0, -30), yaw: 0)   // facing -Z, away
        ai.modify(id) { $0.state = .guard_ }
        run(&w, &ai, seconds: 2)
        XCTAssertNotEqual(ai.agent(id)?.state, .combat)
        ai.emit(Noise(kind: .gunshot, pos: .zero, source: 0))
        run(&w, &ai, seconds: 0.2)
        XCTAssertEqual(ai.agent(id)?.state, .investigate)
    }

    func testWallBlocksVision() {
        var (w, ai, id) = setup(raiderAt: Vec3(0, 0, -30), yaw: .pi)
        ai.modify(id) { $0.state = .guard_ }
        w.colliders = [Collider(box: AABB(min: Vec3(-10, 0, -15), max: Vec3(10, 4, -14)))]
        run(&w, &ai, seconds: 3)
        XCTAssertNil(ai.agent(id)?.targetId)
    }

    func testNightReducesRange() {
        let w = CombatWorld(content: content())
        let obs = Actor(id: 1, kind: .raider, faction: .raider, name: "", position: Vec3(0, 0, -60))
        var o = obs; o.yaw = .pi
        let p = Actor(id: 0, kind: .player, faction: .player, name: "", position: .zero)
        let day = AISystem.visibility(observer: o, profile: .of(.raider), target: p, world: w, ctx: AIContext(time: 0, light: 1), alert: false)
        let night = AISystem.visibility(observer: o, profile: .of(.raider), target: p, world: w, ctx: AIContext(time: 0, light: 0.18), alert: false)
        XCTAssertGreaterThan(day, 0); XCTAssertEqual(night, 0)
    }

    func testHurtAIRetreatsOrHeals() {
        var (w, ai, id) = setup(raiderAt: Vec3(0, 0, -30), yaw: 0)
        var rng = SeededRNG(seed: 1)
        w.update(id) { $0.health.damage(30, to: .stomach, rng: &rng, canBleed: false); $0.health.addEffect(.heavyBleed, .stomach) }
        run(&w, &ai, seconds: 1)
        XCTAssertTrue([.heal, .retreat].contains(ai.agent(id)?.state ?? .patrol))
    }

    func testFragGrenadeDamagesNearbyNotBehindWall() {
        var w = CombatWorld(content: content(), seed: 2)
        let a = w.spawn(.raider, faction: .raider, name: "A", at: Vec3(2, 0, 0))
        let b = w.spawn(.raider, faction: .raider, name: "B", at: Vec3(0, 0, -6))
        w.colliders = [Collider(box: AABB(min: Vec3(-3, 0, -4), max: Vec3(3, 3, -3.5)))]
        var g = GrenadeSystem()
        let frag = GrenadeDefinition(id: "f", itemId: "f", kind: .frag, fuse: 0.5, radius: 9, damage: 60)
        g.throwGrenade(frag, from: Vec3(0, 1.5, 3), toward: Vec3(0, 0, 0), thrower: 99)
        for _ in 0..<120 { g.step(dt: 1.0 / 60, world: &w) }
        XCTAssertTrue(g.drainEvents().contains { if case .exploded = $0 { return true }; return false })
        XCTAssertLessThan(w.actors[a]!.health.total, w.actors[a]!.health.maxTotal)
        XCTAssertEqual(w.actors[b]!.health.total, w.actors[b]!.health.maxTotal)
    }

    func testSmokeBlocksSegment() {
        var w = CombatWorld(content: content())
        var g = GrenadeSystem()
        g.throwGrenade(GrenadeDefinition(id: "s", itemId: "s", kind: .smoke, fuse: 0.2, radius: 4, damage: 0), from: Vec3(0, 1, 0), toward: Vec3(0, 0, -5), thrower: 0)
        for _ in 0..<60 { g.step(dt: 1.0 / 60, world: &w) }
        XCTAssertFalse(g.smokes.isEmpty)
        let c = g.smokes[0].center
        XCTAssertTrue(g.smokeBlocks(from: c + Vec3(-20, 0, 0), to: c + Vec3(20, 0, 0)))
    }

    func testAngleDiff() {
        XCTAssertEqual(angleDiff(0.1, 2 * .pi - 0.1), 0.2, accuracy: 1e-9)
    }
}
