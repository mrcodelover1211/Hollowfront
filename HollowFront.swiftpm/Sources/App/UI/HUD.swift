import SwiftUI
import HollowCore

struct HUDOverlay: View {
    let raid: RaidController
    var body: some View {
        ZStack {
            // Low-health vignette + damage flash
            let h = raid.playerActor?.health ?? Health()
            let low = 1 - h.total / max(1, h.maxTotal)
            RadialGradient(colors: [.clear, .red.opacity(0.15 + 0.5 * low)], center: .center, startRadius: 250, endRadius: 700)
                .opacity(low > 0.35 ? 1 : 0).ignoresSafeArea()
            Color.red.opacity(raid.damageFlash * 0.35).ignoresSafeArea()
            if h.painActive { Color.black.opacity(0.12).ignoresSafeArea() }

            VStack {
                HStack(alignment: .top) {
                    if raid.settings.showFPS { FPSOverlay(stats: raid.frameStats) }
                    Spacer()
                    if let m = raid.message, raid.time - m.time < 2.5 {
                        Text(m.text).font(.headline.monospaced()).foregroundStyle(.white)
                            .padding(8).background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                    }
                    Spacer()
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        BodyStatusMini(health: h)
                        StaminaBar(value: raid.player.stamina / raid.player.tuning.maxStamina, exhausted: raid.player.exhausted)
                            .frame(width: 200, height: 6)
                    }
                    Spacer()
                    if let w = raid.weapon { AmmoReadout(weapon: w, spare: raid.spareMags[w.def.id]?.count ?? 0, content: raid.content) }
                }
                .padding(.bottom, 4)
            }
            .padding(20)

            Crosshair(raid: raid)
        }
        .allowsHitTesting(false)
    }
}

struct Crosshair: View {
    let raid: RaidController
    var body: some View {
        ZStack {
            if raid.adsAmount < 0.5 {
                Circle().fill(.white.opacity(0.8)).frame(width: 4, height: 4)
            } else {
                Image(systemName: "plus").font(.system(size: 22, weight: .ultraLight)).foregroundStyle(.red.opacity(0.9))
            }
            if let hm = raid.hitMarker, raid.time - hm.time < 0.25 {
                let color: Color = switch hm.kind {
                case .penetrated: raid.settings.colorblindHitMarkers ? .cyan : .green
                case .blocked: .white
                case .kill: .red
                }
                Image(systemName: "xmark").font(.system(size: hm.kind == .kill ? 30 : 22, weight: .bold)).foregroundStyle(color)
            }
        }
    }
}

struct AmmoReadout: View {
    let weapon: WeaponState
    let spare: Int
    let content: ContentDatabase
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(content.items[weapon.def.itemId]?.shortName ?? weapon.def.id).font(.caption.bold())
            Text(weapon.isReloading ? "RELOADING" : weapon.fireMode.rawValue.uppercased()).font(.caption2.monospaced())
            Text("MAGS \(spare)").font(.caption2.monospaced())
        }
        .foregroundStyle(.white)
        .padding(8)
        .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
        .padding(.trailing, 200)
    }
}

struct BodyStatusMini: View {
    let health: Health
    var body: some View {
        HStack(spacing: 3) {
            ForEach(BodyPart.allCases, id: \.self) { p in
                let s = health[p]
                RoundedRectangle(cornerRadius: 2)
                    .fill(s.destroyed ? Color.black : Color(hue: 0.33 * s.hp / max(1, s.maxHP), saturation: 0.8, brightness: 0.85))
                    .overlay(alignment: .top) {
                        if s.effects.contains(.heavyBleed) || s.effects.contains(.lightBleed) {
                            Circle().fill(.red).frame(width: 5, height: 5).offset(y: -7)
                        }
                    }
                    .frame(width: 18, height: 10)
            }
        }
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
