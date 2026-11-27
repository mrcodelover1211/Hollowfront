import GameController
import HollowCore

struct HardwareFrame {
    var move: Vec2 = .zero
    var look: Vec2 = .zero
    var sprint = false, slowWalk = false
    // Edge-triggered (true only on the frame the button goes down / up)
    var crouch = false, jump = false, ads = false, reload = false, swap = false, interact = false, inventory = false, meds = false
    var fire = false, fireReleased = false
}

/// Polls the GameController framework: extended gamepads, keyboard and mouse.
/// Gamepad: L stick move, R stick look, R2 fire, L2 ADS, A jump, B crouch, X reload, Y swap, L3 sprint, R1 interact, Menu inventory, L1 meds.
/// Keyboard/mouse: WASD, mouse look, LMB fire, RMB ADS, Shift sprint, Alt slow walk, C crouch, Space jump, R reload,
/// Q swap, F interact, Tab inventory, H meds.
@MainActor
final class HardwareInput {
    private var mouseDelta: Vec2 = .zero
    private var mouseLeft = false, mouseRight = false
    private var last: [String: Bool] = [:]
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
        mouse.mouseInput?.leftButton.pressedChangedHandler = { [weak self] _, _, pressed in
            Task { @MainActor in self?.mouseLeft = pressed }
        }
        mouse.mouseInput?.rightButton?.pressedChangedHandler = { [weak self] _, _, pressed in
            Task { @MainActor in self?.mouseRight = pressed }
        }
    }

    private func edge(_ key: String, _ down: Bool) -> Bool {
        let was = last[key] ?? false
        last[key] = down
        return down && !was
    }
    private func released(_ key: String, _ down: Bool) -> Bool { !down && (last[key] ?? false) }

    func poll(dt: Double) -> HardwareFrame {
        var f = HardwareFrame()
        var crouch = false, jump = false, ads = mouseRight, reload = false, swap = false, fire = mouseLeft
        var interact = false, inventory = false, meds = false
        if let pad = GCController.current?.extendedGamepad {
            f.move = Vec2(Double(pad.leftThumbstick.xAxis.value), Double(pad.leftThumbstick.yAxis.value))
            let lookSpeed = 2.6 * dt
            f.look = Vec2(Double(pad.rightThumbstick.xAxis.value) * lookSpeed, Double(pad.rightThumbstick.yAxis.value) * -lookSpeed)
            f.sprint = pad.leftThumbstickButton?.isPressed ?? false
            crouch = crouch || pad.buttonB.isPressed
            jump = jump || pad.buttonA.isPressed
            reload = reload || pad.buttonX.isPressed
            swap = swap || pad.buttonY.isPressed
            fire = fire || pad.rightTrigger.value > 0.4
            ads = ads || pad.leftTrigger.value > 0.4
            interact = interact || pad.rightShoulder.isPressed
            meds = meds || pad.leftShoulder.isPressed
            inventory = inventory || pad.buttonMenu.isPressed
        }
        if let kb = GCKeyboard.coalesced?.keyboardInput {
            func k(_ c: GCKeyCode) -> Bool { kb.button(forKeyCode: c)?.isPressed == true }
            var x = 0.0, y = 0.0
            if k(.keyW) { y += 1 }; if k(.keyS) { y -= 1 }
            if k(.keyD) { x += 1 }; if k(.keyA) { x -= 1 }
            if x != 0 || y != 0 { f.move = (x != 0 && y != 0) ? Vec2(x * 0.707, y * 0.707) : Vec2(x, y) }
            if k(.leftShift) { f.sprint = true }
            if k(.leftAlt) { f.slowWalk = true }
            crouch = crouch || k(.keyC); jump = jump || k(.spacebar); reload = reload || k(.keyR)
            swap = swap || k(.keyQ); interact = interact || k(.keyF); inventory = inventory || k(.tab); meds = meds || k(.keyH)
        }
        f.look.x += mouseDelta.x; f.look.y += mouseDelta.y
        mouseDelta = .zero
        f.fireReleased = released("fire", fire)
        f.fire = edge("fire", fire)
        f.crouch = edge("crouch", crouch); f.jump = edge("jump", jump); f.ads = edge("ads", ads)
        f.reload = edge("reload", reload); f.swap = edge("swap", swap); f.interact = edge("interact", interact)
        f.inventory = edge("inventory", inventory); f.meds = edge("meds", meds)
        return f
    }
}
