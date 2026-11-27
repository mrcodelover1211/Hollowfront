import Foundation
import Observation
import HollowCore

/// Main-actor game state shared by RealityKit (Game/) and SwiftUI (UI/).
@MainActor
@Observable
final class GameSession {
    let content: ContentDatabase
    var player = PlayerMovement(position: Vec3(0, 0, 6))
    var frameStats = FrameStats()
    var showFPS = true
    var lookSensitivity: Double = 1.0

    // Input accumulators written by touch / controller / keyboard, consumed once per frame.
    var touchMove: Vec2 = .zero
    var pendingLook: Vec2 = .zero
    var crouchRequested = false
    var jumpRequested = false
    let hardware = HardwareInput()

    init() {
        content = ContentDatabase.load { name in
            let base = (name as NSString).deletingPathExtension
            guard let url = Bundle.module.url(forResource: base, withExtension: "json", subdirectory: "Content")
                    ?? Bundle.module.url(forResource: base, withExtension: "json") else { return nil }
            return try? Data(contentsOf: url)
        }
        for issue in content.issues { print("[content] \(issue)") }
    }

    /// Called once per rendered frame from the RealityKit update event.
    func tick(dt: Double) {
        frameStats.add(frameTime: dt)
        let hw = hardware.poll(dt: dt)
        var move = touchMove
        if hw.move.length > move.length { move = hw.move }
        let look = Vec2(pendingLook.x + hw.look.x, pendingLook.y + hw.look.y)
        let input = MovementInput(
            move: move,
            lookDelta: Vec2(look.x * lookSensitivity, look.y * lookSensitivity),
            sprint: hw.sprint,
            crouchToggled: crouchRequested || hw.crouch,
            jump: jumpRequested || hw.jump,
            slowWalk: hw.slowWalk)
        pendingLook = .zero; crouchRequested = false; jumpRequested = false
        player.step(input, dt: dt)
    }
}
