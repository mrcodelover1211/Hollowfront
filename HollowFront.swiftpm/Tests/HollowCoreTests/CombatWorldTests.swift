import XCTest
@testable import HollowCore

final class CombatWorldTests: XCTestCase {
    func world() -> CombatWorld {
        var db = ContentDatabase()
        db.setAmmoForTesting([
            AmmoDefinition(id: "fmj", itemId: "", caliber: "c", damage: 50, armorDamage: 30, penetration: 3, fragmentationChance: 0, speedMultiplier: 1, tracer: false),
            AmmoDefinition(id: "ap", itemId: "", caliber: "c", damage: 45, armorDamage: 40, penetration: 6, fragmentationChance: 0, speedMultiplier: 1, tracer: false),
        ])
        return CombatWorld(content: db, seed: 9)
    }

    func run(_ w: inout CombatWorld, _ s: Double) { for _ in 0..<Int(s * 60) { w.step(dt: 1.0 / 60) } }

    func testBulletHitsDummyHead() {
        var w = world()
        let d = w.spawn(.dummy, faction: .neutral, name: "D", at: Vec3(0, 0, -30))
        w.fire(shooter: 0, origin: Vec3(0, 1.68, 0), direction: Vec3(0, 0.0005, -1), ammoId: "fmj", muzzleVelocity: 900, spread: 0)
        run(&w, 0.2)
        let ev = w.drainEvents()
        XCTAssertTrue(ev.contains { if case .hit(d, 0, .head, _, _, _) = $0 { return true }; return false }, "\(ev)")
        XCTAssertFalse(w.actors[d]?.alive ?? true)
    }

    func testConcreteStopsBulletWoodDoesNotForAP() {
        var w = world()
        w.spawn(.dummy, faction: .neutral, name: "D", at: Vec3(0, 0, -30))
        w.colliders = [Collider(box: AABB(center: Vec3(0, 1, -15), size: Vec3(4, 3, 0.3)), material: .concrete)]
        w.fire(shooter: 0, origin: Vec3(0, 1.3, 0), direction: Vec3(0, 0, -1), ammoId: "ap", muzzleVelocity: 900, spread: 0)
        run(&w, 0.2)
        XCTAssertFalse(w.drainEvents().contains { if case .hit = $0 { return true }; return false })

        w.colliders[0].material = .wood
        w.fire(shooter: 0, origin: Vec3(0, 1.3, 0), direction: Vec3(0, 0, -1), ammoId: "ap", muzzleVelocity: 900, spread: 0)
        run(&w, 0.2)
        XCTAssertTrue(w.drainEvents().contains { if case .hit = $0 { return true }; return false })
    }

    func testShooterCannotHitSelfAndLOS() {
        var w = world()
        w.spawn(.player, faction: .player, name: "P", at: .zero, id: 0)
        w.fire(shooter: 0, origin: Vec3(0, 1.3, 0), direction: Vec3(0, 0, -1), ammoId: "fmj", muzzleVelocity: 900, spread: 0)
        run(&w, 0.1)
        XCTAssertTrue(w.player?.alive ?? false)
        w.colliders = [Collider(box: AABB(center: Vec3(0, 1, -5), size: Vec3(2, 2, 1)))]
        XCTAssertFalse(w.lineOfSight(from: Vec3(0, 1, 0), to: Vec3(0, 1, -10)))
        XCTAssertTrue(w.lineOfSight(from: Vec3(5, 1, 0), to: Vec3(5, 1, -10)))
    }

    func testProjectileCap() {
        var w = world()
        for _ in 0..<1000 { w.fire(shooter: 0, origin: .zero, direction: Vec3(0, 0, -1), ammoId: "fmj", muzzleVelocity: 900, spread: 0.01) }
        XCTAssertEqual(w.projectiles.count, CombatWorld.maxProjectiles)
    }
}
