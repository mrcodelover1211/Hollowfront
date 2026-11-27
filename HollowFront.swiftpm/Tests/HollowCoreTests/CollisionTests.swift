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
