import SwiftUI
import HollowCore

/// Left 45 %: floating move stick (push to edge = sprint). Rest: drag to look. Buttons placed from `HUDLayout`.
struct TouchControls: View {
    let raid: RaidController
    var layout: HUDLayout = .default
    var onInventory: () -> Void = {}
    var onMeds: () -> Void = {}
    var onInteract: () -> Void = {}
    var onGrenade: () -> Void = {}
    @State private var stickOrigin: CGPoint?
    @State private var stickKnob: CGSize = .zero
    @State private var lastLook: CGPoint?
    @State private var lastFireLook: CGPoint?
    private let stickRadius: CGFloat = 70
    private let lookScale = 0.0055

    var body: some View {
        GeometryReader { geo in
            ZStack {
                HStack(spacing: 0) {
                    Color.clear.contentShape(Rectangle())
                        .frame(width: geo.size.width * 0.45)
                        .gesture(moveGesture)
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
                button("ads", "scope", "ADS", in: geo.size) { raid.ads.toggle() }
                button("reload", "arrow.triangle.2.circlepath", "RELOAD", in: geo.size, onHold: { raid.checkMag() }) { raid.reload() }
                button("jump", "arrow.up", "JUMP", in: geo.size) { raid.jumpRequested = true }
                button("crouch", "arrow.down.to.line", "CROUCH", in: geo.size) { raid.crouchRequested = true }
                button("swap", "arrow.left.arrow.right", "SWAP", in: geo.size) { raid.switchWeapon() }
                button("mode", "dial.low", "MODE", in: geo.size) { raid.toggleFireMode() }
                button("interact", "hand.point.up.left", "USE", in: geo.size, action: onInteract)
                button("meds", "cross.case", "MEDS", in: geo.size, action: onMeds)
                button("inventory", "square.grid.3x3", "GEAR", in: geo.size, action: onInventory)
                button("grenade", "circle.circle", "NADE", in: geo.size, action: onGrenade)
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
            }
            .onEnded { _ in stickOrigin = nil; stickKnob = .zero; raid.touchMove = .zero }
    }

    private func pos(_ id: String, _ size: CGSize) -> CGPoint {
        let p = layout.placement(id)
        return CGPoint(x: size.width * p.x, y: size.height * p.y)
    }

    /// Fire button: hold to shoot, drag while holding to aim.
    private func fireButton(_ id: String, in size: CGSize) -> some View {
        let s = 84 * layout.placement(id).scale
        return Circle()
            .fill(raid.triggerDown ? Color.red.opacity(0.55) : Color.black.opacity(0.35))
            .overlay(Circle().stroke(.white.opacity(0.5), lineWidth: 2))
            .overlay(Image(systemName: "scope").font(.title).foregroundStyle(.white))
            .frame(width: s, height: s)
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { v in
                    raid.triggerDown = true
                    let p = lastFireLook ?? v.startLocation
                    raid.pendingLook.x += Double(v.location.x - p.x) * lookScale
                    raid.pendingLook.y += Double(v.location.y - p.y) * lookScale
                    lastFireLook = v.location
                }
                .onEnded { _ in raid.triggerDown = false; lastFireLook = nil })
            .position(pos(id, size))
    }

    private func button(_ id: String, _ icon: String, _ title: String, in size: CGSize,
                        onHold: (() -> Void)? = nil, action: @escaping () -> Void) -> some View {
        HUDButton(title: title, systemImage: icon, size: 70 * layout.placement(id).scale, onHold: onHold, action: action)
            .position(pos(id, size))
    }
}

struct HUDButton: View {
    let title: String
    let systemImage: String
    var size: CGFloat = 70
    var onHold: (() -> Void)? = nil
    let action: () -> Void
    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: systemImage).font(.system(size: size * 0.3))
            Text(title).font(.system(size: max(8, size * 0.13), weight: .bold))
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(.black.opacity(0.35), in: Circle())
        .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1.5))
        .contentShape(Circle())
        .onTapGesture(perform: action)
        .onLongPressGesture(minimumDuration: 0.5) { (onHold ?? action)() }
    }
}
