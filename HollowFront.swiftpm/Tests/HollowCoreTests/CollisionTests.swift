import XCTest
@testable import HollowCore

final class CollisionTests: XCTestCase {
    func testSegmentHitsBox() {
        let box = AABB(center: Vec3(0, 1, -10), size: Vec3(1, 1, 1))
        let t = box.intersect(from: Vec3(0, 1, 0), to: Vec3(0, 1, -20))
        XCTAssertEqual(t ?? -1, 0.475, accuracy: 1e-6)
        XCTAssertNil(box.intersect(from: Vec3(5, 1, 0), to: Vec3(5, 1, -20)))
        XCTAssertNil(box.intersect(from: Vec3(0, 1, 0), to: Vec3(0, 1, -5)))
    }
    func testHumanHeadshot() {
        let h = Hitbox.human(id: 1, at: Vec3(0, 0, -20))
        XCTAssertEqual(h.raycast(from: Vec3(0, 1.68, 0), to: Vec3(0, 1.68, -40))?.part, .head)
        XCTAssertEqual(h.raycast(from: Vec3(0, 1.3, 0), to: Vec3(0, 1.3, -40))?.part, .thorax)
        XCTAssertEqual(h.raycast(from: Vec3(0.11, 0.3, 0), to: Vec3(0.11, 0.3, -40))?.part, .rightLeg)
        XCTAssertNil(h.raycast(from: Vec3(2, 1.3, 0), to: Vec3(2, 1.3, -40)))
    }
}

final class GridTests: XCTestCase {
    func testGridMatchesBruteForce() {
        var rng = SeededRNG(seed: 3)
        var cs: [Collider] = []
        for _ in 0..<400 {
            let c = Vec3(rng.range(-200...200), 0, rng.range(-200...200))
            cs.append(Collider(box: AABB(center: c + Vec3(0, 1, 0), size: Vec3(rng.range(0.5...20), 2, rng.range(0.5...20)))))
        }
        var w = CombatWorld(content: ContentDatabase())
        w.colliders = cs
        for _ in 0..<300 {
            let a = Vec3(rng.range(-220...220), 1, rng.range(-220...220)), b = a + Vec3(rng.range(-80...80), 0, rng.range(-80...80))
            var brute: Double?
            for c in cs { if let t = c.box.intersect(from: a, to: b), t < (brute ?? .infinity) { brute = t } }
            XCTAssertEqual(w.firstCollider(from: a, to: b)?.t, brute)
        }
    }
}
