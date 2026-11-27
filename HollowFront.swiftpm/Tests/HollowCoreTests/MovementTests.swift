import XCTest
@testable import HollowCore

final class MovementTests: XCTestCase {
    func run(_ m: inout PlayerMovement, _ input: MovementInput, seconds: Double) {
        for _ in 0..<Int(seconds * 60) { m.step(input, dt: 1.0 / 60) }
    }

    func testWalkForwardMovesAlongNegativeZ() {
        var m = PlayerMovement()
        run(&m, MovementInput(move: Vec2(0, 0.6)), seconds: 1)
        XCTAssertLessThan(m.position.z, -1.5)
        XCTAssertEqual(m.position.x, 0, accuracy: 1e-9)
        XCTAssertFalse(m.isSprinting)
    }

    func testStickEdgeSprintsAndDrainsStamina() {
        var m = PlayerMovement()
        run(&m, MovementInput(move: Vec2(0, 1)), seconds: 2)
        XCTAssertTrue(m.isSprinting)
        XCTAssertLessThan(m.stamina, m.tuning.maxStamina)
        XCTAssertGreaterThan(m.velocity.horizontalLength, m.tuning.walkSpeed)
    }

    func testSprintStopsWhenStaminaEmpty() {
        var m = PlayerMovement()
        m.bounds = 10_000
        run(&m, MovementInput(move: Vec2(0, 1)), seconds: 15)
        XCTAssertFalse(m.isSprinting)
        XCTAssertLessThanOrEqual(m.velocity.horizontalLength, m.tuning.walkSpeed + 0.01)
    }

    func testCrouchSlowsAndLowersEye() {
        var m = PlayerMovement()
        m.step(MovementInput(crouchToggled: true), dt: 1.0 / 60)
        XCTAssertEqual(m.stance, .crouching)
        XCTAssertEqual(m.eyeHeight, m.tuning.crouchEyeHeight)
        run(&m, MovementInput(move: Vec2(0, 1)), seconds: 1)
        XCTAssertFalse(m.isSprinting)
        XCTAssertLessThanOrEqual(m.velocity.horizontalLength, m.tuning.crouchSpeed + 0.01)
    }

    func testPitchIsClamped() {
        var m = PlayerMovement()
        m.step(MovementInput(lookDelta: Vec2(0, -10)), dt: 1.0 / 60)
        XCTAssertEqual(m.pitch, m.tuning.maxPitch)
    }

    func testJumpLandsBackOnGround() {
        var m = PlayerMovement()
        m.step(MovementInput(jump: true), dt: 1.0 / 60)
        XCTAssertFalse(m.onGround)
        run(&m, MovementInput(), seconds: 2)
        XCTAssertTrue(m.onGround)
        XCTAssertEqual(m.position.y, 0)
    }

    func testOverweightSlowsMovement() {
        var light = PlayerMovement(), heavy = PlayerMovement()
        heavy.carriedWeightKg = 60
        run(&light, MovementInput(move: Vec2(0, 0.6)), seconds: 1)
        run(&heavy, MovementInput(move: Vec2(0, 0.6)), seconds: 1)
        XCTAssertLessThan(heavy.velocity.horizontalLength, light.velocity.horizontalLength)
    }

    func testHugeDeltaTimeIsClamped() {
        var m = PlayerMovement()
        m.step(MovementInput(move: Vec2(0, 1)), dt: 30)
        XCTAssertLessThan(abs(m.position.z), 1)
    }

    func testBoundsRespected() {
        var m = PlayerMovement(); m.bounds = 5
        run(&m, MovementInput(move: Vec2(0, 0.6)), seconds: 5)
        XCTAssertGreaterThanOrEqual(m.position.z, -5)
    }

    func testFrameStats() {
        var s = FrameStats(capacity: 4)
        for _ in 0..<10 { s.add(frameTime: 1.0 / 60) }
        s.add(frameTime: .nan)
        XCTAssertEqual(s.fps, 60, accuracy: 0.01)
    }
}

final class MovementCollisionTests: XCTestCase {
    func run(_ m: inout PlayerMovement, _ input: MovementInput, _ c: [Collider], seconds: Double) {
        for _ in 0..<Int(seconds * 60) { m.step(input, dt: 1.0 / 60, colliders: c) }
    }
    func testWallBlocks() {
        var m = PlayerMovement()
        let wall = [Collider(box: AABB(min: Vec3(-5, 0, -3), max: Vec3(5, 3, -2.5)))]
        run(&m, MovementInput(move: Vec2(0, 0.6)), wall, seconds: 3)
        XCTAssertGreaterThan(m.position.z, -2.5 + PlayerMovement.radius - 0.01)
    }
    func testSlideAlongWall() {
        var m = PlayerMovement()
        let wall = [Collider(box: AABB(min: Vec3(-50, 0, -1.5), max: Vec3(50, 3, -1)))]
        run(&m, MovementInput(move: Vec2(0.5, 0.5)), wall, seconds: 3)
        XCTAssertGreaterThan(m.position.x, 2)
    }
    func testStepUpLowLedgeButNotHighWall() {
        var m = PlayerMovement()
        let step = [Collider(box: AABB(min: Vec3(-2, 0, -4), max: Vec3(2, 0.3, -2)))]
        run(&m, MovementInput(move: Vec2(0, 0.6)), step, seconds: 1.5)
        XCTAssertEqual(m.position.y, 0.3, accuracy: 0.01)
        run(&m, MovementInput(move: Vec2(0, 0.6)), step, seconds: 3)
        XCTAssertEqual(m.position.y, 0, accuracy: 0.01)   // walked off the far edge
    }
    func testJumpOntoCrate() {
        var m = PlayerMovement()
        let crate = [Collider(box: AABB(min: Vec3(-1, 0, -3), max: Vec3(1, 0.8, -1.5)))]
        for i in 0..<80 { m.step(MovementInput(move: Vec2(0, 0.6), jump: i == 20), dt: 1.0 / 60, colliders: crate) }
        XCTAssertEqual(m.position.y, 0.8, accuracy: 0.02)
    }
    func testArenaLayoutCollidersExist() {
        let blocks = TestArena.blocks()
        XCTAssertGreaterThan(blocks.colliders.count, 40)
        XCTAssertEqual(MapBlock(kind: "w", pos: .zero, size: Vec3(4, 1, 1), rotY: 90).effectiveSize, Vec3(1, 1, 4))
    }
}
