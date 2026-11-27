import SwiftUI
import HollowCore

struct QuestsView: View {
    @Environment(AppModel.self) private var app
    @State private var open: String?
    var body: some View {
        let qs = app.content.quests.values.filter { (app.profile.quests[$0.id]?.state ?? .locked) != .locked }.sorted { ($0.act, $0.id) < ($1.act, $1.id) }
        VStack(spacing: 0) {
            ScreenHeader(title: "Quests", subtitle: "Act \(app.profile.act)")
            HStack(alignment: .top) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(1...5, id: \.self) { act in
                            let list = qs.filter { $0.act == act }
                            if !list.isEmpty {
                                Text("ACT \(act) — \(["Back in the Zone", "Signals", "The Tower", "Iron Vault", "Halden"][act - 1])").font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent).padding(.top, 6)
                                ForEach(list, id: \.id) { q in
                                    let st = app.profile.quests[q.id]?.state ?? .locked
                                    Button { open = q.id } label: {
                                        HStack {
                                            Image(systemName: st == .completed ? "checkmark.circle.fill" : st == .active ? (QuestEngine.isReady(q, app.profile) ? "flag.checkered" : "circle.dashed") : "exclamationmark.circle")
                                            Text(q.title).font(Theme.mono(12, .bold)); Spacer()
                                            Text(app.content.traders[q.trader]?.name ?? q.trader).font(Theme.mono(10)).foregroundStyle(Theme.dim)
                                        }
                                        .padding(6).background(open == q.id ? Theme.panelStrong : Theme.panel, in: RoundedRectangle(cornerRadius: 3))
                                        .opacity(st == .completed ? 0.55 : 1)
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }.frame(width: 380)
                if let id = open, let q = app.content.quests[id] { QuestDetail(quest: q) } else { Spacer() }
            }
            .padding(.horizontal, 20)
        }
    }
}

struct HideoutView: View {
    @Environment(AppModel.self) private var app
    @State private var tab = 0
    var content: ContentDatabase { app.content }
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Hideout", subtitle: Hideout.powered(app.profile) ? "Generator online" : "No power")
            Picker("", selection: $tab) { Text("FACILITIES").tag(0); Text("CRAFTING").tag(1); Text("SKILLS").tag(2) }.pickerStyle(.segmented).frame(width: 420).padding(.bottom, 8)
            ScrollView {
                switch tab {
                case 0: facilities
                case 1: crafting
                default: skills
                }
            }
            .padding(.horizontal, 20)
        }
        .task { while !Task.isCancelled { try? await Task.sleep(nanoseconds: 5_000_000_000); app.tickMeta() } }
    }

    var facilities: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: 10)], spacing: 10) {
            ForEach(content.facilities.values.sorted { $0.id < $1.id }, id: \.id) { f in
                let lvl = app.profile.hideout.level(of: f.id)
                let next = f.levels.first { $0.level == lvl + 1 }
                Panel(title: "\(f.name) · level \(lvl)/\(f.levels.count)") {
                    Text(f.description).font(Theme.mono(11)).foregroundStyle(Theme.dim)
                    if let b = app.profile.hideout.building, b.id == f.id {
                        Text("Building… ready in \(max(0, Int(b.readyAt - app.now)) / 60 + 1) min").font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent)
                    } else if let next {
                        Text("Next: \(next.bonus)").font(Theme.mono(11))
                        Text("Cost: \(Theme.credits(next.credits))" + next.items.map { " · \($0.count)× \(content.items[$0.itemId]?.shortName ?? $0.itemId) (\(app.profile.stash.count(of: $0.itemId)))" }.joined()).font(Theme.mono(10)).foregroundStyle(Theme.dim)
                        if let req = next.requires, !req.isEmpty { Text("Requires: " + req.map { "\(content.facilities[$0.key]?.name ?? $0.key) \($0.value)" }.joined(separator: ", ")).font(Theme.mono(10)).foregroundStyle(Theme.dim) }
                        let can: Bool = { if case .success = Hideout.canUpgrade(f, profile: app.profile) { return true }; return false }()
                        ActionButton(title: lvl == 0 ? "BUILD (\(Int(next.minutes)) min)" : "UPGRADE (\(Int(next.minutes)) min)", enabled: can) {
                            app.mutate { p in do { try Hideout.startUpgrade(f, profile: &p, now: app.now) } catch { app.notify("\(error)") } }
                        }
                    } else { Text("Max level").font(Theme.mono(11)).foregroundStyle(Theme.good) }
                    if f.id == "range" && lvl >= 1 { ActionButton(title: "OPEN SHOOTING RANGE", icon: "target") { app.startRange() } }
                }
            }
        }
    }

    var crafting: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(content.recipes.values.sorted { ($0.facility, $0.level) < ($1.facility, $1.level) }, id: \.id) { r in
                let fl = app.profile.hideout.level(of: r.facility)
                let job = app.profile.hideout.crafts[r.facility]
                HStack {
                    VStack(alignment: .leading) {
                        Text("\(r.count)× \(content.items[r.output]?.name ?? r.output)").font(Theme.mono(12, .bold))
                        Text("\(content.facilities[r.facility]?.name ?? r.facility) L\(r.level) · \(Int(r.minutes)) min · " + r.inputs.map { "\($0.count)× \(content.items[$0.itemId]?.shortName ?? $0.itemId) (\(app.profile.stash.count(of: $0.itemId)))" }.joined(separator: ", "))
                            .font(Theme.mono(10)).foregroundStyle(Theme.dim)
                    }
                    Spacer()
                    if let job, job.id == r.id { Text("Ready in \(max(0, Int(job.readyAt - app.now)) / 60 + 1) min").font(Theme.mono(11, .bold)).foregroundStyle(Theme.accent) }
                    else {
                        ActionButton(title: "CRAFT", enabled: fl >= r.level && job == nil) {
                            app.mutate { p in do { try Hideout.startCraft(r, facilities: Array(content.facilities.values), profile: &p, now: app.now); p.stats.crafts += 1 } catch { app.notify("Can't craft: \(error)") } }
                        }
                    }
                }
                .padding(8).background(Theme.panel, in: RoundedRectangle(cornerRadius: 4)).opacity(fl >= r.level ? 1 : 0.45)
            }
            Text("Crafts keep running while the app is closed.").font(Theme.mono(11)).foregroundStyle(Theme.dim)
        }
    }

    var skills: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Skill.allCases, id: \.self) { s in
                Panel(title: "\(s.title) · level \(app.profile.skills.level(s))") {
                    Text(s.effect).font(Theme.mono(11)).foregroundStyle(Theme.dim)
                    ProgressView(value: app.profile.skills.progress(s)).tint(Theme.accent)
                }
            }
        }
    }
}

struct StoryView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Story")
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 10)], spacing: 10) {
                    ForEach(CutsceneDefinition.allIds, id: \.self) { id in
                        let seen = app.profile.seenCutscenes.contains(id)
                        let c = app.content.cutscenes[id]
                        Button { if seen { app.playCutscene(id) } } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Image(systemName: seen ? "play.rectangle.fill" : "lock.fill").font(.largeTitle).foregroundStyle(seen ? Theme.accent : Theme.dim)
                                Text(seen ? (c?.title ?? id) : "???").font(Theme.mono(14, .bold))
                                Text(seen ? String(format: "%.0f s", c?.duration ?? 0) : "Not yet seen").font(Theme.mono(11)).foregroundStyle(Theme.dim)
                            }
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
                        }.buttonStyle(.plain)
                    }
                }
                Panel(title: "Documents found") {
                    let docs = app.content.items.values.filter { $0.category == .info }.sorted { $0.id < $1.id }
                    ForEach(docs, id: \.id) { d in Text("• \(d.name) — \(app.profile.stash.count(of: d.id) > 0 ? "in stash" : "not found")").font(Theme.mono(11)) }
                }.padding(.top, 12)
            }
            .padding(.horizontal, 20)
        }
    }
}

struct StatsView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        let s = app.profile.stats
        VStack(spacing: 0) {
            ScreenHeader(title: "Stats")
            ScrollView {
                HStack(alignment: .top, spacing: 14) {
                    Panel(title: "Career") {
                        row("Raids", "\(s.raids)"); row("Survived", "\(s.survived)"); row("Killed in action", "\(s.deaths)"); row("Missing in action", "\(s.mia)")
                        row("Survival rate", String(format: "%.0f%%", s.survivalRate * 100)); row("Kills", "\(s.kills)"); row("K/D", String(format: "%.2f", s.kd))
                        row("Boss kills", "\(s.bossKills)"); row("Operator kills", "\(s.operatorKills)"); row("Best extraction", Theme.credits(s.mostValuableExtraction))
                        row("Time in raid", "\(Int(s.timeInRaid / 60)) min"); row("Damage dealt", "\(Int(s.damageDealt))"); row("HP healed", "\(Int(s.healed))")
                        row("Quests completed", "\(s.questsCompleted)"); row("Current streak", "\(app.profile.streak)")
                    }.frame(width: 360)
                    Panel(title: "Achievements (\(app.profile.achievements.count)/\(Achievements.all.count))") {
                        ForEach(Achievements.all) { a in
                            let got = app.profile.achievements.contains(a.id)
                            HStack {
                                Image(systemName: got ? "rosette" : "lock").foregroundStyle(got ? Theme.accent : Theme.dim)
                                VStack(alignment: .leading) { Text(a.title).font(Theme.mono(12, .bold)); Text(a.description).font(Theme.mono(10)).foregroundStyle(Theme.dim) }
                            }.opacity(got ? 1 : 0.5)
                        }
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
    func row(_ k: String, _ v: String) -> some View { HStack { Text(k).font(Theme.mono(12)).foregroundStyle(Theme.dim); Spacer(); Text(v).font(Theme.mono(12, .bold)) } }
}

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        @Bindable var app = app
        VStack(spacing: 0) {
            ScreenHeader(title: "Settings")
            Form {
                Section("Graphics") {
                    Picker("Quality", selection: $app.settings.quality) { ForEach(GameSettings.Quality.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }
                    Toggle("Show FPS overlay", isOn: $app.settings.showFPS)
                    Text("Quality changes draw distance (\(Int(app.settings.drawDistance)) m) and shadows. Use Low on A12X devices if FPS drops below 50.").font(.caption)
                }
                Section("Controls") {
                    LabeledContent("Look sensitivity") { Slider(value: $app.settings.lookSensitivity, in: 0.2...3) }
                    LabeledContent("ADS sensitivity") { Slider(value: $app.settings.adsSensitivity, in: 0.1...1.5) }
                    Toggle("Gyro aim", isOn: $app.settings.gyroAim)
                    LabeledContent("Gyro sensitivity") { Slider(value: $app.settings.gyroSensitivity, in: 0.2...3) }
                    Toggle("Invert Y", isOn: $app.settings.invertY)
                    Button("Edit HUD layout") { app.go(.hudEditor) }
                }
                Section("Audio & accessibility") {
                    LabeledContent("Master volume") { Slider(value: $app.settings.masterVolume, in: 0...1) }
                    Toggle("Subtitles", isOn: $app.settings.subtitles)
                    Toggle("Character voices (text-to-speech)", isOn: $app.settings.voices)
                    Toggle("Colorblind hit markers (cyan)", isOn: $app.settings.colorblindHitMarkers)
                }
                Section("About") {
                    Text("HOLLOW FRONT — original hobby project. Asset credits are in Resources/CREDITS.md.").font(.caption)
                    Text("Core \(HollowCore.version) · save schema v\(SaveEnvelope.currentVersion)").font(.caption)
                }
            }
            .scrollContentBackground(.hidden)
        }
        .onChange(of: app.settings) { _, s in s.save(); app.audio.masterVolume = Float(s.masterVolume); app.speech.enabled = s.voices }
    }
}

/// Drag every touch button to move it; pinch to resize. Saved in settings.
struct HUDEditorView: View {
    @Environment(AppModel.self) private var app
    @State private var layout = HUDLayout.default
    @State private var selected: String?
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color(white: 0.15).ignoresSafeArea()
                Text("Drag buttons to move · pinch to resize").font(Theme.mono(14)).foregroundStyle(Theme.dim)
                ForEach(layout.buttons.keys.sorted(), id: \.self) { id in
                    let p = layout.placement(id)
                    Circle().fill(selected == id ? Theme.accent.opacity(0.6) : Color.black.opacity(0.5))
                        .overlay(Circle().stroke(.white.opacity(0.6)))
                        .overlay(Text(id.uppercased()).font(Theme.mono(10, .bold)))
                        .frame(width: 70 * p.scale, height: 70 * p.scale)
                        .position(x: geo.size.width * p.x, y: geo.size.height * p.y)
                        .gesture(DragGesture().onChanged { v in
                            selected = id
                            layout.buttons[id] = .init(x: min(0.98, max(0.02, v.location.x / geo.size.width)), y: min(0.98, max(0.02, v.location.y / geo.size.height)), scale: p.scale)
                        })
                        .simultaneousGesture(MagnifyGesture().onChanged { v in
                            layout.buttons[id] = .init(x: p.x, y: p.y, scale: min(2, max(0.5, v.magnification)))
                        })
                }
                VStack {
                    HStack {
                        ActionButton(title: "RESET") { layout = .default }
                        Spacer()
                        ActionButton(title: "CANCEL", tint: Theme.dim) { app.go(.settings) }
                        ActionButton(title: "SAVE") { app.settings.hud = layout; app.save(); app.go(.settings) }
                    }
                    .padding(20)
                    Spacer()
                }
            }
        }
        .onAppear { layout = app.settings.hud }
    }
}
