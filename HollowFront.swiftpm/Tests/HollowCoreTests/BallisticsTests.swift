import XCTest
@testable import HollowCore

final class BallisticsTests: XCTestCase {
    let ak = WeaponDefinition(id: "wpn.ak", itemId: "item.ak", weaponClass: .assaultRifle, caliber: "5.45x39",
        fireRateRPM: 600, fireModes: [.auto, .single], muzzleVelocity: 880, recoilVertical: 140, recoilHorizontal: 320,
        ergonomics: 44, accuracyMOA: 3.4, effectiveRange: 350, magazineCapacity: 30)

    func testBulletDropsAndTakesTimeToArrive() {
        var p = Projectile(position: Vec3(0, 1.6, 0), velocity: Vec3(0, 0, -880), ammoId: "a")
        var t = 0.0
        while p.position.z > -300 && p.isAlive { _ = p.step(dt: 1.0 / 240); t += 1.0 / 240 }
        XCTAssertGreaterThan(t, 0.34)          // slower than 300/880 because of drag
        XCTAssertLessThan(p.position.y, 1.0)   // dropped > 0.6 m by 300 m
    }

    func testMagazineCapacityAndMixedAmmo() {
        var m = Magazine(capacity: 5)
        XCTAssertEqual(m.load("ps", count: 3), 3)
        XCTAssertEqual(m.load("bp", count: 9), 2)
        XCTAssertTrue(m.isFull)
        XCTAssertEqual(m.pop(), "bp")
    }

    func testAutoFireRespectsFireRate() {
        var mag = Magazine(capacity: 30); mag.load("ps", count: 30)
        var w = WeaponState(def: ak, magazine: mag)
        var shots = 0
        for _ in 0..<60 { if w.update(dt: 1.0 / 60, triggerDown: true) != nil { shots += 1 } }
        XCTAssertEqual(shots, 10, accuracy: 1)   // 600 RPM = 10/s
        XCTAssertGreaterThan(w.recoil.y, 0)
    }

    func testSemiNeedsTriggerReset() {
        var mag = Magazine(capacity: 30); mag.load("ps", count: 30)
        var w = WeaponState(def: ak, magazine: mag); w.fireMode = .single
        var shots = 0
        for _ in 0..<60 { if w.update(dt: 1.0 / 60, triggerDown: true) != nil { shots += 1 } }
        XCTAssertEqual(shots, 1)
    }

    func testEmptyThenReloadKeepsOldMag() {
        var mag = Magazine(capacity: 2); mag.load("ps", count: 2)
        var w = WeaponState(def: ak, magazine: mag)
        XCTAssertEqual(w.roundsAvailable, 2)
        var fresh = Magazine(capacity: 30); fresh.load("bp", count: 30)
        let old = w.beginReload(with: fresh)
        XCTAssertEqual(old?.count, 1)        // one round was chambered, one left in old mag
        XCTAssertNil(w.update(dt: 0.1, triggerDown: true))
        for _ in 0..<300 { _ = w.update(dt: 1.0 / 60, triggerDown: false) }
        XCTAssertFalse(w.isReloading)
        XCTAssertEqual(w.roundsAvailable, 31)
    }
}
