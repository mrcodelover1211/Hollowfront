import SwiftUI
import HollowCore

struct RootView: View {
    @Environment(GameSession.self) private var session
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            GameView()
            TouchControls()
            HUDOverlay()
        }
    }
}

struct HUDOverlay: View {
    @Environment(GameSession.self) private var session
    var body: some View {
        VStack {
            HStack(alignment: .top) {
                if session.showFPS { FPSOverlay(stats: session.frameStats) }
                Spacer()
                Text("HOLLOW FRONT · TEST ARENA").font(.caption.monospaced()).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            HStack {
                StaminaBar(value: session.player.stamina / session.player.tuning.maxStamina,
                           exhausted: session.player.exhausted)
                    .frame(width: 220, height: 8)
                Text(session.player.stance == .crouching ? "CROUCH" : (session.player.isSprinting ? "SPRINT" : "STAND"))
                    .font(.caption.monospaced().bold()).foregroundStyle(.white)
                Spacer()
            }
        }
        .padding(20)
        .allowsHitTesting(false)
        .overlay { Image(systemName: "plus").font(.system(size: 14, weight: .light)).foregroundStyle(.white.opacity(0.7)) }
    }
}

struct FPSOverlay: View {
    let stats: FrameStats
    var body: some View {
        Text(String(format: "%.0f FPS  %.1f ms  worst %.1f", stats.fps, stats.averageFrameTime * 1000, stats.worstFrameTime * 1000))
            .font(.caption.monospaced())
            .foregroundStyle(stats.fps >= 55 ? .green : (stats.fps >= 30 ? .yellow : .red))
            .padding(6)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 4))
    }
}

struct StaminaBar: View {
    let value: Double
    let exhausted: Bool
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.2))
                Capsule().fill(exhausted ? Color.red : Color.white.opacity(0.85))
                    .frame(width: g.size.width * CGFloat(clamp(value, 0, 1)))
            }
        }
    }
}
