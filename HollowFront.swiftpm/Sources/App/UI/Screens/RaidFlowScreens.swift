import SwiftUI
import HollowCore

struct PreRaidView: View {
    @Environment(AppModel.self) private var app
    @State private var mapId = "map.kessel"
    @State private var mode: RaidMode = .standard
    @State private var tod: TimeOfDay = .day
    @State private var weather: Weather = .clear
    var content: ContentDatabase { app.content }
    let order = ["map.kessel", "map.harbor", "map.ridgeline", "map.station9", "map.ironvault", "map.halden"]

    var body: some View {
        let gear = MetaGame.gearValue(app.profile.loadout, content: content)
        VStack(spacing: 0) {
            ScreenHeader(title: "Deploy")
            HStack(alignment: .top, spacing: 16) {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(order.compactMap { content.maps[$0] }, id: \.id) { m in
                            let unlocked = MetaGame.mapUnlocked(m, profile: app.profile)
                            Button { if unlocked { mapId = m.id } } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.name.uppercased()).font(Theme.mono(15, .heavy))
                                        Text(unlocked ? "\(Int(m.size.x))×\(Int(m.size.y)) m · \(Int(m.raidMinutes)) min" : "Locked — level \(m.minLevel ?? 1) or story Act \(m.storyAct ?? 1)")
                                            .font(Theme.mono(10)).foregroundStyle(Theme.dim)
                                    }
                                    Spacer()
                                    if !unlocked { Image(systemName: "lock.fill") }
                                }
                                .padding(10).background(mapId == m.id ? Theme.accent.opacity(0.3) : Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                                .opacity(unlocked ? 1 : 0.45)
                            }.buttonStyle(.plain)
                        }
                    }
                }.frame(width: 300)
                VStack(alignment: .leading, spacing: 10) {
                    if let m = content.maps[mapId] {
                        HStack(alignment: .top, spacing: 12) {
                            MapImage(map: m, playerPos: nil, extracts: m.extracts.map { ($0.pos, $0.name, "") }, markers: MetaGame.questMarkers(for: m.id, profile: app.profile, content: content).map(\.pos))
                                .frame(width: 300, height: 300)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(m.description).font(Theme.mono(12)).foregroundStyle(Theme.dim)
                                Text("Extracts: " + m.extracts.filter { $0.storyOnly != true }.map(\.name).joined(separator: ", ")).font(Theme.mono(11))
                                Text("Bosses: " + ((m.aiSpawns ?? []).compactMap { $0.boss.flatMap { content.bosses[$0]?.name } }.joined(separator: ", ").nilIfEmpty ?? "none")).font(Theme.mono(11))
                                let active = content.quests.values.filter { q in app.profile.quests[q.id]?.state == .active && q.objectives.contains { $0.map == m.id } }
                                if !active.isEmpty { Text("Active quests here: " + active.map(\.title).joined(separator: ", ")).font(Theme.mono(11)).foregroundStyle(Theme.accent) }
                            }
                        }
                    }
                    Picker("Mode", selection: $mode) { ForEach(RaidMode.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }.pickerStyle(.segmented)
                    Text(modeText).font(Theme.mono(11)).foregroundStyle(Theme.dim)
                    Picker("Time", selection: $tod) { ForEach(TimeOfDay.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }.pickerStyle(.segmented).disabled(mode == .blackout)
                    Picker("Weather", selection: $weather) { ForEach(Weather.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }.pickerStyle(.segmented)
                    HStack {
                        Text("Gear value \(Theme.credits(gear))").font(Theme.mono(13, .bold))
                        if mode.minGearValue > 0 { Text("(min \(Theme.credits(mode.minGearValue)))").font(Theme.mono(11)).foregroundStyle(gear >= mode.minGearValue ? Theme.good : Theme.bad) }
                        Spacer()
                        Text(String(format: "%.1f kg", app.profile.loadout.totalWeight(content))).font(Theme.mono(12))
                    }
                    if app.profile.loadout.equipment[.primary] == nil && app.profile.loadout.equipment[.secondary] == nil {
                        Text("You have no weapon equipped.").font(Theme.mono(12, .bold)).foregroundStyle(Theme.bad)
                    }
                    let uninsured = app.profile.loadout.allItems.filter { app.profile.insured[$0.id] == nil && content.items[$0.defId]?.category != .quest && $0.defId != "item.secure_pouch" && (content.items[$0.defId]?.basePrice ?? 0) > 5000 }
                    HStack {
                        ActionButton(title: "EDIT LOADOUT", icon: "bag", tint: Theme.dim) { app.go(.stash) }
                        if !uninsured.isEmpty && mode != .training {
                            let cost = uninsured.reduce(0) { $0 + Insurance.cost($1, tier: .basic, content: content, profile: app.profile) }
                            ActionButton(title: "INSURE ALL \(Theme.credits(cost))", icon: "shield", enabled: app.profile.credits >= cost) {
                                app.mutate { p in for it in uninsured { try? Insurance.insure(it.id, tier: .basic, profile: &p, content: content) } }
                            }
                        }
                        Spacer()
                        ActionButton(title: "DEPLOY", icon: "airplane.departure", enabled: gear >= mode.minGearValue) {
                            app.startRaid(RaidConfig(mapId: mapId, mode: mode, timeOfDay: mode == .blackout ? .night : tod, weather: weather, seed: UInt64(app.now)))
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    var modeText: String {
        switch mode {
        case .standard: "Normal difficulty, any gear."
        case .lockdown: "Harder AI, better loot. Minimum gear value to enter."
        case .blackout: "Night only. Directorate patrols everywhere. Best loot, highest risk."
        case .training: "No loss on death. Practise freely — nothing you find is kept either."
        }
    }
}

extension String { var nilIfEmpty: String? { isEmpty ? nil : self } }

struct PostRaidView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let r = app.lastResult
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(r?.survived == true ? "SURVIVED" : r?.outcome == .killed ? "KILLED IN ACTION" : "MISSING IN ACTION")
                    .font(Theme.title(46)).foregroundStyle(r?.survived == true ? Theme.good : Theme.bad)
                Text(app.content.maps[r?.mapId ?? ""]?.name ?? "").font(Theme.mono(16)).foregroundStyle(Theme.dim)
                Spacer()
            }
            if let r {
                HStack(alignment: .top, spacing: 14) {
                    Panel(title: "Summary") {
                        line("Time in raid", String(format: "%d:%02d", Int(r.duration) / 60, Int(r.duration) % 60))
                        if let e = r.extractName { line("Extracted at", e) }
                        line("Kills", "\(r.kills)")
                        line("Loot value", Theme.credits(r.lootValue))
                        line("XP gained", "+\(r.xp)")
                        line("Damage dealt", "\(Int(r.damageDealt))")
                        line("HP healed", "\(Int(r.healed))")
                        if !r.bossesKilled.isEmpty { line("Bosses", r.bossesKilled.compactMap { app.content.bosses[$0]?.name }.joined(separator: ", ")) }
                        if let k = r.killerName {
                            Divider()
                            line("Killed by", k)
                            line("Ammo", r.killerAmmo ?? "?")
                            line("Lethal hit", r.killedPart?.rawValue ?? "?")
                        }
                    }.frame(width: 340)
                    Panel(title: "Hit log") {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(r.hitLog.suffix(40).enumerated()), id: \.offset) { _, h in
                                    Text(String(format: "%5.1fs  %@  %@ %@ %.0f", h.time, h.outgoing ? "→" : "←", h.attacker, h.part.rawValue, h.damage))
                                        .font(Theme.mono(11)).foregroundStyle(h.outgoing ? Theme.text : Theme.bad)
                                }
                                if r.hitLog.isEmpty { Text("No hits.").font(Theme.mono(11)).foregroundStyle(Theme.dim) }
                            }
                        }
                    }.frame(width: 340, height: 300)
                    Panel(title: "Progress") {
                        Text("Level \(app.profile.level) · \(app.profile.xp) XP").font(Theme.mono(12, .bold))
                        let ready = app.content.quests.values.filter { QuestEngine.isReady($0, app.profile) }
                        if !ready.isEmpty { Text("Ready to hand in: " + ready.map(\.title).joined(separator: ", ")).font(Theme.mono(11)).foregroundStyle(Theme.accent) }
                        ForEach(app.newAchievements, id: \.self) { a in Text("🏅 " + (Achievements.all.first { $0.id == a }?.title ?? a)).font(Theme.mono(12, .bold)) }
                        if !r.survived && r.mode != .training { Text("Gear lost. Insured items may return via Kreel; the secure pouch was kept.").font(Theme.mono(11)).foregroundStyle(Theme.dim) }
                    }
                }
            }
            Spacer()
            HStack {
                ActionButton(title: "STASH", icon: "bag") { app.go(.stash) }
                ActionButton(title: "QUESTS", icon: "list.bullet") { app.go(.traders) }
                ActionButton(title: "MAIN MENU", icon: "house") { app.newAchievements = []; app.go(.mainMenu) }
            }
        }
        .padding(30)
    }
    func line(_ k: String, _ v: String) -> some View { HStack { Text(k).font(Theme.mono(12)).foregroundStyle(Theme.dim); Spacer(); Text(v).font(Theme.mono(12, .bold)) } }
}

/// Top-down map image generated from the layout (drawn with Canvas — no image assets needed).
struct MapImage: View {
    let map: MapDefinition
    var playerPos: Vec3?
    var playerYaw: Double = 0
    var extracts: [(Vec3, String, String)] = []
    var markers: [Vec3] = []
    var body: some View {
        Canvas { ctx, size in
            let sx = size.width / map.size.x, sz = size.height / map.size.y
            func pt(_ v: Vec3) -> CGPoint { CGPoint(x: (v.x + map.size.x / 2) * sx, y: (v.z + map.size.y / 2) * sz) }
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(UIColor(hex: map.groundColor) ?? .darkGray).opacity(0.9)))
            for b in map.allBlocks() where b.kind != "boundary" {
                let s = b.effectiveSize
                let r = CGRect(x: (b.pos.x - s.x / 2 + map.size.x / 2) * sx, y: (b.pos.z - s.z / 2 + map.size.y / 2) * sz, width: max(1, s.x * sx), height: max(1, s.z * sz))
                let c: Color = switch b.kind {
                case "road": .black.opacity(0.35); case "tree": .green.opacity(0.5); case "hill": .white.opacity(0.08)
                case "sea", "reservoir": .blue.opacity(0.5); case "container": .orange.opacity(0.5)
                default: b.kind.hasPrefix("loot") ? .clear : .white.opacity(0.45)
                }
                ctx.fill(Path(r), with: .color(c))
            }
            for z in map.zones ?? [] {
                let c = pt(z.center), r = z.radius * sx
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(z.gasMask == true ? .yellow : .red.opacity(0.6)), lineWidth: 1)
                ctx.draw(Text(z.name).font(.system(size: 9, design: .monospaced)).foregroundColor(.white.opacity(0.8)), at: c)
            }
            for (p, name, status) in extracts {
                let c = pt(p)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(status == "OPEN" || status.isEmpty ? .green : .yellow))
                ctx.draw(Text(name).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(.white), at: CGPoint(x: c.x, y: c.y - 10))
            }
            for m in markers { let c = pt(m); ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 7, y: c.y - 7, width: 14, height: 14)), with: .color(.yellow), lineWidth: 2) }
            if let p = playerPos {
                let c = pt(p)
                var tri = Path()
                let a = -playerYaw
                func rp(_ dx: Double, _ dy: Double) -> CGPoint { CGPoint(x: c.x + dx * cos(a) - dy * sin(a), y: c.y + dx * sin(a) + dy * cos(a)) }
                tri.move(to: rp(0, -9)); tri.addLine(to: rp(6, 6)); tri.addLine(to: rp(-6, 6)); tri.closeSubpath()
                ctx.fill(tri, with: .color(.orange))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
