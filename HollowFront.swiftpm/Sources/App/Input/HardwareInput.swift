import GameController
import HollowCore

struct HardwareFrame {
    var move: Vec2 = .zero
    var look: Vec2 = .zero
    var sprint = false, crouch = false, jump = false, slowWalk = false
}

/// Polls the GameController framework: extended gamepads, keyboard (WASD) and mouse.
@MainActor
final class HardwareInput {
    private var mouseDelta: Vec2 = .zero
    private var lastCrouch = false, lastJump = false
    private var observer: (any NSObjectProtocol)?

    init() {
        if let mouse = GCMouse.current { attach(mouse) }
        observer = NotificationCenter.default.addObserver(forName: .GCMouseDidConnect, object: nil, queue: .main) { [weak self] note in
            guard let mouse = note.object as? GCMouse else { return }
            MainActor.assumeIsolated { self?.attach(mouse) }
        }
    }

    private func attach(_ mouse: GCMouse) {
        mouse.mouseInput?.mouseMovedHandler = { [weak self] _, dx, dy in
            Task { @MainActor in
                self?.mouseDelta.x += Double(dx) * 0.0025
                self?.mouseDelta.y -= Double(dy) * 0.0025
            }
        }
    }

    func poll(dt: Double) -> HardwareFrame {
        var f = HardwareFrame()
        var crouch = false, jump = false
        if let pad = GCController.current?.extendedGamepad {
            f.move = Vec2(Double(pad.leftThumbstick.xAxis.value), Double(pad.leftThumbstick.yAxis.value))
            let lookSpeed = 2.6 * dt
            f.look = Vec2(Double(pad.rightThumbstick.xAxis.value) * lookSpeed, Double(pad.rightThumbstick.yAxis.value) * -lookSpeed)
            f.sprint = pad.leftThumbstickButton?.isPressed ?? false
            crouch = pad.buttonB.isPressed
            jump = pad.buttonA.isPressed
        }
        if let kb = GCKeyboard.coalesced?.keyboardInput {
            var x = 0.0, y = 0.0
            if kb.button(forKeyCode: .keyW)?.isPressed == true { y += 1 }
            if kb.button(forKeyCode: .keyS)?.isPressed == true { y -= 1 }
            if kb.button(forKeyCode: .keyD)?.isPressed == true { x += 1 }
            if kb.button(forKeyCode: .keyA)?.isPressed == true { x -= 1 }
            if x != 0 || y != 0 { f.move = Vec2(x, y).clampedToUnit; if abs(x) + abs(y) > 1 { f.move = Vec2(x * 0.707, y * 0.707) } }
            if kb.button(forKeyCode: .leftShift)?.isPressed == true { f.sprint = true }
            if kb.button(forKeyCode: .leftAlt)?.isPressed == true { f.slowWalk = true }
            if kb.button(forKeyCode: .keyC)?.isPressed == true { crouch = true }
            if kb.button(forKeyCode: .spacebar)?.isPressed == true { jump = true }
        }
        f.look.x += mouseDelta.x; f.look.y += mouseDelta.y
        mouseDelta = .zero
        // Edge-trigger toggles.
        f.crouch = crouch && !lastCrouch; f.jump = jump && !lastJump
        lastCrouch = crouch; lastJump = jump
        return f
    }
}
