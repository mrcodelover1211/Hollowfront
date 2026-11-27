import SwiftUI
import HollowCore

/// Left half: floating virtual stick. Right half: drag to look. Plus crouch / jump buttons.
struct TouchControls: View {
    @Environment(GameSession.self) private var session
    @State private var stickOrigin: CGPoint?
    @State private var stickKnob: CGSize = .zero
    @State private var lastLook: CGPoint?
    private let stickRadius: CGFloat = 70

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                // Move zone
                Color.clear.contentShape(Rectangle())
                    .frame(width: geo.size.width * 0.45)
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            if stickOrigin == nil { stickOrigin = v.startLocation }
                            var d = CGSize(width: v.location.x - v.startLocation.x, height: v.location.y - v.startLocation.y)
                            let len = max(1, (d.width * d.width + d.height * d.height).squareRoot())
                            if len > stickRadius { d = CGSize(width: d.width / len * stickRadius, height: d.height / len * stickRadius) }
                            stickKnob = d
                            session.touchMove = Vec2(Double(d.width / stickRadius), Double(-d.height / stickRadius))
                        }
                        .onEnded { _ in stickOrigin = nil; stickKnob = .zero; session.touchMove = .zero })
                    .overlay(alignment: .topLeading) {
                        if let o = stickOrigin {
                            ZStack {
                                Circle().stroke(.white.opacity(0.5), lineWidth: 2).frame(width: stickRadius * 2)
                                Circle().fill(.white.opacity(0.6)).frame(width: 54).offset(stickKnob)
                            }
                            .position(o)
                            .allowsHitTesting(false)
                        }
                    }
                // Look zone
                Color.clear.contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            let p = lastLook ?? v.startLocation
                            session.pendingLook.x += Double(v.location.x - p.x) * 0.006
                            session.pendingLook.y += Double(v.location.y - p.y) * 0.006
                            lastLook = v.location
                        }
                        .onEnded { _ in lastLook = nil })
            }
            .overlay(alignment: .bottomTrailing) {
                VStack(spacing: 16) {
                    HUDButton(title: "JUMP", systemImage: "arrow.up") { session.jumpRequested = true }
                    HUDButton(title: "CROUCH", systemImage: "figure.walk") { session.crouchRequested = true }
                }
                .padding(32)
            }
        }
    }
}

struct HUDButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: systemImage).font(.title2)
                Text(title).font(.caption2.weight(.bold))
            }
            .foregroundStyle(.white)
            .frame(width: 76, height: 76)
            .background(.black.opacity(0.35), in: Circle())
            .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }
}
