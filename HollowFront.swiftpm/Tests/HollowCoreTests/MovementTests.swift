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
