import SwiftUI
import HollowCore

/// Left 45 %: floating move stick (push to edge = sprint). Rest: drag to look. Buttons placed from the saved HUD layout.
struct TouchControls: View {
    let raid: RaidController
    let layout: HUDLayout
    @State private var stickOrigin: CGPoint?
    @State private var stickKnob: CGSize = .zero
    @State private var lastLook: CGPoint?
    @State private var lastFireLook: [String: CGPoint] = [:]
    @State private var firing = false
    private let stickRadius: CGFloat = 70
    private let lookScale = 0.0055

    var body: some View {
        GeometryReader { geo in
            ZStack {
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle()).frame(width: geo.size.width * 0.45).gesture(moveGesture)
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0)
                            .onChanged { v in
                                let p = lastLook ?? v.startLocation
                                raid.pendingLook.x += Double(v.location.x - p.x) * lookScale
                                raid.pendingLook.y += Double(v.location.y - p.y) * lookScale
                                lastLook = v.location
                            }
                            .onEnded { _ in lastLook = nil })
                }
                if let o = stickOrigin {
                    ZStack {
                        Circle().stroke(.white.opacity(0.45), lineWidth: 2).frame(width: stickRadius * 2)
                        Circle().fill(.white.opacity(0.55)).frame(width: 54).offset(stickKnob)
                    }
                    .position(o).allowsHitTesting(false)
                }
                fireButton("fire", in: geo.size)
                fireButton("fireLeft", in: geo.size)
                button("ads", "scope", "ADS", in: geo.size, active: raid.ads) { raid.ads.toggle() }
                button("reload", "arrow.triangle.2.circlepath", "RELOAD", in: geo.size, onHold: { raid.checkMag() }) { raid.reload() }
                button("jump", "arrow.up", "JUMP", in: geo.size) { raid.jumpRequested = true }
                button("crouch", "arrow.down.to.line", "CROUCH", in: geo.size, onHold: { raid.proneRequested = true }) { raid.crouchRequested = true }
                button("swap", "arrow.left.arrow.right", "SWAP", in: geo.size) { raid.switchWeapon() }
                button("mode", "dial.low", "MODE", in: geo.size) { raid.toggleFireMode() }
                button("interact", "hand.point.up.left", raid.interactLabel == nil ? "USE" : "USE ●", in: geo.size, active: raid.interactLabel != nil) { raid.interact() }
                button("meds", "cross.case", "MEDS", in: geo.size, onHold: { raid.overlay = .health }) { raid.quickHeal() }
                button("inventory", "square.grid.3x3", "GEAR", in: geo.size, onHold: { raid.toggleMap() }) { raid.toggleInventory() }
                button("grenade", "circle.circle", "NADE", in: geo.size) { raid.grenade() }
                button("leanL", "arrow.turn.up.left", "LEAN", in: geo.size, active: raid.lean < 0) { raid.setLean(-1) }
                button("leanR", "arrow.turn.up.right", "LEAN", in: geo.size, active: raid.lean > 0) { raid.setLean(1) }
                button("light", "flashlight.on.fill", "LIGHT", in: geo.size, active: raid.flashlight) { raid.toggleFlashlight() }
            }
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if stickOrigin == nil { stickOrigin = v.startLocation }
                var d = CGSize(width: v.location.x - v.startLocation.x, height: v.location.y - v.startLocation.y)
                let len = max(1, (d.width * d.width + d.height * d.height).squareRoot())
                if len > stickRadius { d = CGSize(width: d.width / len * stickRadius, height: d.height / len * stickRadius) }
                stickKnob = d
                raid.touchMove = Vec2(Double(d.width / stickRadius), Double(-d.height / stickRadius))
                // Small push = slow (quiet) walk.
                raid.slowWalk = len < stickRadius * 0.35
            }
            .onEnded { _ in stickOrigin = nil; stickKnob = .zero; raid.touchMove = .zero; raid.slowWalk = false }
    }

    private func pos(_ id: String, _ size: CGSize) -> CGPoint {
        let p = layout.placement(id)
        return CGPoint(x: size.width * p.x, y: size.height * p.y)
    }

    /// Fire button: hold to shoot, drag while holding to aim.
    private func fireButton(_ id: String, in size: CGSize) -> some View {
        let s = 84 * layout.placement(id).scale
        return Circle()
            .fill(firing ? Color.red.opacity(0.55) : Color.black.opacity(0.35))
            .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 2))
            .overlay(Image(systemName: "scope").font(.title).foregroundStyle(.white))
            .frame(width: s, height: s)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    raid.triggerDown = true; firing = true
                    let p = lastFireLook[id] ?? v.startLocation
                    raid.pendingLook.x += Double(v.location.x - p.x) * lookScale
                    raid.pendingLook.y += Double(v.location.y - p.y) * lookScale
                    lastFireLook[id] = v.location
                }
                .onEnded { _ in raid.triggerDown = false; firing = false; lastFireLook[id] = nil })
            .position(pos(id, size))
    }

    private func button(_ id: String, _ icon: String, _ title: String, in size: CGSize, active: Bool = false,
                        onHold: (() -> Void)? = nil, action: @escaping () -> Void) -> some View {
        HUDButton(title: title, systemImage: icon, size: 70 * layout.placement(id).scale, active: active, onHold: onHold, action: action)
            .position(pos(id, size))
    }
}

struct HUDButton: View {
    let title: String
    let systemImage: String
    var size: CGFloat = 70
    var active = false
    var onHold: (() -> Void)? = nil
    let action: () -> Void
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: systemImage).font(.system(size: size * 0.3))
            Text(title).font(.system(size: max(8, size * 0.13), weight: .bold))
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(active ? Theme.accent.opacity(0.5) : Color.black.opacity(0.35), in: Circle())
        .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1.5))
        .contentShape(Circle())
        .onTapGesture(perform: action)
        .onLongPressGesture(minimumDuration: 0.5) { (onHold ?? action)() }
    }
}
