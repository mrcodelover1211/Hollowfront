import SwiftUI
import HollowCore

struct RaidScreen: View {
    let raid: RaidController
    @Environment(AppModel.self) private var app
    var body: some View {
        ZStack {
            GameView(raid: raid)
            if raid.overlay == .none { TouchControls(raid: raid, layout: app.settings.hud) }
            HUDOverlay(raid: raid)
            switch raid.overlay {
            case .none: EmptyView()
            case .inventory: RaidInventoryOverlay(raid: raid, containerId: nil)
            case let .loot(id): RaidInventoryOverlay(raid: raid, containerId: id)
            case .map: RaidMapOverlay(raid: raid)
            case .health: HealthOverlay(raid: raid)
            }
            if raid.paused { PauseMenu(raid: raid) }
            VStack {
                HStack {
                    Spacer()
                    Button { raid.paused = true } label: { Image(systemName: "pause.fill").padding(10).background(.black.opacity(0.5), in: Circle()) }
                        .buttonStyle(.plain).padding(.top, 12).padding(.trailing, 12)
                }
                Spacer()
            }
        }
        .statusBarHidden()
    }
}

struct PauseMenu: View {
    let raid: RaidController
    @Environment(AppModel.self) private var app
    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 14) {
                Text("PAUSED").font(Theme.title(40))
                ActionButton(title: "RESUME", icon: "play.fill") { raid.paused = false }
                ActionButton(title: raid.session.state.mode == .training ? "LEAVE" : "LEAVE RAID (counts as death)", icon: "door.left.hand.open", tint: Theme.bad) {
                    raid.paused = false
                    if raid.session.state.mode != .training {
                        var rng = SeededRNG(seed: 1)
                        raid.session.world.update(CombatWorld.playerId) { $0.health.damage(9999, to: .thorax, rng: &rng) }
                        raid.session.state.markKilled(by: "Left the raid", ammoId: "", part: .thorax)
                    }
                    app.finishRaid()
                }
            }
        }
    }
}

struct HUDOverlay: View {
    let raid: RaidController
    var body: some View {
        let h = raid.hud
        ZStack {
            // Low-health vignette + desaturation-ish, damage flash, pain grain, flashbang white-out.
            let low = 1 - h.health.total / max(1, h.health.maxTotal)
            RadialGradient(colors: [.clear, .black.opacity(0.3 + 0.5 * low)], center: .center, startRadius: 220, endRadius: 700).ignoresSafeArea()
                .opacity(low > 0.3 ? 1 : 0.4)
            if low > 0.5 { Color.gray.opacity((low - 0.5) * 0.5).blendMode(.saturation).ignoresSafeArea() }
            Color.red.opacity(raid.damageFlash * 0.35).ignoresSafeArea()
            if h.health.painActive { Color.black.opacity(0.1 + 0.05 * sin(raid.time * 8)).ignoresSafeArea() }
            if h.blind > 0 { Color.white.opacity(min(1, h.blind / 3)).ignoresSafeArea() }

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        if raid.settings.showFPS { FPSOverlay(stats: raid.frameStats) }
                        if !h.training { Text(h.raidTime).font(Theme.mono(18, .bold)).foregroundStyle(.white).shadow(radius: 2) }
                        Compass(yaw: h.compass).frame(width: 260, height: 22)
                    }
                    Spacer()
                    VStack(spacing: 4) {
                        if let m = raid.message, raid.time - m.time < 2.5 {
                            Text(m.text).font(Theme.mono(15, .bold)).foregroundStyle(.white)
                                .padding(8).background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                        }
                        if let e = h.extractText { Text(e).font(Theme.mono(22, .black)).foregroundStyle(Theme.good).shadow(radius: 3) }
                        if let label = raid.interactLabel { Text("● " + label).font(Theme.mono(13, .bold)).foregroundStyle(Theme.accent).padding(6).background(.black.opacity(0.5), in: Capsule()) }
                        if let med = h.usingMed { Text("Using \(med)…").font(Theme.mono(13)).foregroundStyle(.white) }
                    }
                    Spacer()
                }
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        BodyStatusMini(health: h.health)
                        StaminaBar(value: h.stamina, exhausted: h.exhausted).frame(width: 200, height: 6)
                        HStack(spacing: 10) {
                            Text(h.stance).font(Theme.mono(11, .bold))
                            Text(String(format: "%.1f kg", h.weight)).font(Theme.mono(11)).foregroundStyle(h.overweight ? Theme.bad : .white)
                            if h.bleeding { Text("BLEEDING").font(Theme.mono(11, .bold)).foregroundStyle(Theme.bad) }
                            if h.health.energy < 15 { Text("HUNGRY").font(Theme.mono(11, .bold)).foregroundStyle(.yellow) }
                            if h.health.hydration < 15 { Text("THIRSTY").font(Theme.mono(11, .bold)).foregroundStyle(.yellow) }
                        }.foregroundStyle(.white)
                    }
                    Spacer()
                    if !h.weaponName.isEmpty {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(h.weaponName).font(Theme.mono(13, .bold))
                            Text(h.reloading ? "RELOADING" : h.fireMode).font(Theme.mono(11))
                            Text("RESERVE \(h.carriedAmmo)").font(Theme.mono(11))
                        }
                        .foregroundStyle(.white).padding(8).background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 6))
                        .padding(.trailing, 220)
                    }
                }
            }
            .padding(20)
            Crosshair(raid: raid)
        }
        .allowsHitTesting(false)
    }
}

struct Compass: View {
    let yaw: Double
    var body: some View {
        Canvas { ctx, size in
            // Heading in degrees, 0 = north (−Z).
            let heading = (-yaw * 180 / .pi).truncatingRemainder(dividingBy: 360)
            let pxPerDeg = size.width / 120
            for d in stride(from: -180, through: 540, by: 15) {
                let x = size.width / 2 + (Double(d) - (heading < 0 ? heading + 360 : heading)) * pxPerDeg
                guard x > 0 && x < size.width else { continue }
                let label: String? = [0: "N", 90: "E", 180: "S", 270: "W", 360: "N", 450: "E", -90: "W", -180: "S"][d]
                if let label { ctx.draw(Text(label).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundColor(.white), at: CGPoint(x: x, y: size.height / 2)) }
                else { ctx.fill(Path(CGRect(x: x, y: size.height * 0.35, width: 1, height: size.height * 0.3)), with: .color(.white.opacity(0.6))) }
            }
            ctx.fill(Path(CGRect(x: size.width / 2 - 1, y: 0, width: 2, height: 4)), with: .color(Theme.accent))
        }
        .background(.black.opacity(0.3), in: Capsule())
    }
}

struct Crosshair: View {
    let raid: RaidController
    var body: some View {
        ZStack {
            if raid.adsAmount < 0.5 {
                Circle().fill(.white.opacity(0.8)).frame(width: 4, height: 4)
            } else if (raid.session.activeBuild?.zoom ?? 1) >= 3.5 {
                // Scope overlay
                ZStack {
                    GeometryReader { g in
                        Path { p in
                            p.addRect(CGRect(origin: .zero, size: g.size))
                            p.addEllipse(in: CGRect(x: g.size.width / 2 - 260, y: g.size.height / 2 - 260, width: 520, height: 520))
                        }
                        .fill(Color.black, style: FillStyle(eoFill: true))
                    }
                    .ignoresSafeArea()
                    Rectangle().fill(.black).frame(width: 1, height: 520)
                    Rectangle().fill(.black).frame(width: 520, height: 1)
                    Circle().fill(.red).frame(width: 4, height: 4)
                }
            } else {
                Circle().fill(.red.opacity(0.9)).frame(width: 5, height: 5)
                Circle().stroke(.red.opacity(0.6), lineWidth: 1).frame(width: 22, height: 22)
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

struct BodyStatusMini: View {
    let health: Health
    var body: some View {
        HStack(spacing: 3) {
            ForEach(BodyPart.allCases, id: \.self) { p in
                let s = health[p]
                RoundedRectangle(cornerRadius: 2)
                    .fill(s.destroyed ? Color.black : Color(hue: 0.33 * s.hp / max(1, s.maxHP), saturation: 0.8, brightness: 0.85))
                    .overlay(alignment: .top) {
                        if s.effects.contains(.heavyBleed) || s.effects.contains(.lightBleed) { Circle().fill(.red).frame(width: 5, height: 5).offset(y: -7) }
                    }
                    .overlay(alignment: .bottom) { if s.effects.contains(.fracture) { Rectangle().fill(.yellow).frame(height: 2) } }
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
                Capsule().fill(exhausted ? Color.red : Color.white.opacity(0.85)).frame(width: g.size.width * CGFloat(clamp(value, 0, 1)))
            }
        }
    }
}
