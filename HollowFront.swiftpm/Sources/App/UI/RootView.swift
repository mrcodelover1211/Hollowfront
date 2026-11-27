import SwiftUI
import HollowCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        ZStack(alignment: .top) {
            Theme.bg.ignoresSafeArea()
            Group {
                switch app.screen {
                case .mainMenu: MainMenuView()
                case .hideout: HideoutView()
                case .stash: StashView()
                case .traders: TradersView()
                case .market: MarketView()
                case .gunsmith: GunsmithView()
                case .quests: QuestsView()
                case .story: StoryView()
                case .stats: StatsView()
                case .settings: SettingsView()
                case .hudEditor: HUDEditorView()
                case .preRaid: PreRaidView()
                case .raid: if let raid = app.raid { RaidScreen(raid: raid) } else { MainMenuView() }
                case .postRaid: PostRaidView()
                case .cutscene: if let c = app.cutscene { CutscenePlayerView(def: c) } else { MainMenuView() }
                }
            }
            .transition(.opacity)
            Toast()
        }
        .foregroundStyle(Theme.text)
        .animation(.easeInOut(duration: 0.2), value: app.screen)
    }
}

struct MainMenuView: View {
    @Environment(AppModel.self) private var app
    @State private var confirmNew = false
    var body: some View {
        ZStack {
            MenuBackgroundView().ignoresSafeArea()
            LinearGradient(colors: [.black.opacity(0.85), .black.opacity(0.2), .clear], startPoint: .leading, endPoint: .trailing).ignoresSafeArea()
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("HOLLOW FRONT").font(Theme.title(58)).foregroundStyle(.white)
                    Text("VARASK PENINSULA · EXCLUSION ZONE · ACT \(app.profile.act)").font(Theme.mono(14, .bold)).foregroundStyle(Theme.accent)
                    Spacer().frame(height: 16)
                    MenuButton(title: "DEPLOY", subtitle: "Choose map, mode and time") { app.go(.preRaid) }
                    MenuButton(title: "STASH & LOADOUT", subtitle: "\(app.profile.stash.items.count) items · gear \(Theme.credits(app.profile.loadout.totalValue(app.content)))") { app.go(.stash) }
                    MenuButton(title: "TRADERS", subtitle: "Mara · Doc · Rook · Kreel · Sela") { app.tickMeta(); app.go(.traders) }
                    MenuButton(title: "FLEA MARKET", enabled: app.profile.level >= FleaMarket.unlockLevel) { app.tickMeta(); app.go(.market) }
                    MenuButton(title: "GUNSMITH") { app.go(.gunsmith) }
                    MenuButton(title: "QUESTS", subtitle: "\(app.profile.quests.values.filter { $0.state == .active }.count) active") { app.go(.quests) }
                    MenuButton(title: "HIDEOUT") { app.tickMeta(); app.go(.hideout) }
                    HStack(spacing: 10) {
                        SmallMenuButton("STORY") { app.go(.story) }
                        SmallMenuButton("STATS") { app.go(.stats) }
                        SmallMenuButton("SETTINGS") { app.go(.settings) }
                        SmallMenuButton("NEW GAME") { confirmNew = true }
                    }
                    if let e = app.saveError { Text(e).font(Theme.mono(11)).foregroundStyle(Theme.bad).frame(maxWidth: 420, alignment: .leading) }
                }
                .padding(.leading, 48).padding(.top, 36)
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text(app.profile.name.uppercased()).font(Theme.mono(18, .black))
                    Text("LEVEL \(app.profile.level) · \(app.profile.xp) XP").font(Theme.mono(12))
                    Text(Theme.credits(app.profile.credits)).font(Theme.mono(16, .bold)).foregroundStyle(Theme.accent)
                    if !app.profile.mailbox.isEmpty {
                        Button { app.mutate { p in let mail = p.mailbox; p.mailbox = []; for m in mail where p.stash.add(m, app.content) != 0 { p.mailbox.append(m) } }; app.notify("Mailbox collected") } label: {
                            Label("MAILBOX (\(app.profile.mailbox.count))", systemImage: "envelope.fill").font(Theme.mono(12, .bold))
                        }.buttonStyle(.plain).foregroundStyle(Theme.accent)
                    }
                }
                .padding(.trailing, 40).padding(.top, 40)
            }
        }
        .alert("Start a new game? Your current profile will be overwritten.", isPresented: $confirmNew) {
            Button("Cancel", role: .cancel) {}
            Button("New game", role: .destructive) { app.newGame() }
        }
    }
}

struct MenuButton: View {
    let title: String
    var subtitle: String? = nil
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 20, weight: .heavy, design: .monospaced))
                if let subtitle { Text(subtitle).font(Theme.mono(11)).opacity(0.7) }
            }
            .foregroundStyle(enabled ? .white : .gray)
            .padding(.vertical, 7).padding(.horizontal, 16)
            .frame(width: 360, alignment: .leading)
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 3))
            .overlay(Rectangle().fill(Theme.accent).frame(width: 3), alignment: .leading)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}

struct SmallMenuButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) {
            Text(title).font(Theme.mono(12, .bold)).padding(.vertical, 6).padding(.horizontal, 10)
                .background(Color.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 3))
        }.buttonStyle(.plain)
    }
}
