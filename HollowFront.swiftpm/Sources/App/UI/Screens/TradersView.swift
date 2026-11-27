import SwiftUI
import HollowCore

struct TradersView: View {
    @Environment(AppModel.self) private var app
    @State private var traderId = "mara"
    @State private var tab = 0
    @State private var selection: String?
    var content: ContentDatabase { app.content }
    var traders: [TraderDefinition] { ["mara", "doc", "rook", "kreel", "sela"].compactMap { content.traders[$0] } }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Traders")
            HStack(spacing: 10) {
                ForEach(traders, id: \.id) { t in
                    Button { traderId = t.id; app.speech.stop() } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Circle().fill(Color(UIColor(hex: t.portraitColor) ?? .gray)).frame(width: 34, height: 34)
                                .overlay(Text(String(t.name.prefix(1))).font(Theme.mono(16, .black)))
                            Text(t.name).font(Theme.mono(12, .bold))
                            Text("LL\(Economy.loyaltyLevel(t, profile: app.profile)) · \(t.title)").font(Theme.mono(10)).foregroundStyle(Theme.dim)
                        }
                        .padding(8).frame(width: 170, alignment: .leading)
                        .background(traderId == t.id ? Theme.panelStrong : Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            if let t = content.traders[traderId] {
                HStack {
                    Text(t.description).font(Theme.mono(12)).foregroundStyle(Theme.dim)
                    Spacer()
                    Picker("", selection: $tab) { Text("BUY").tag(0); Text("SELL").tag(1); Text("QUESTS").tag(2) }.pickerStyle(.segmented).frame(width: 300)
                }
                .padding(.horizontal, 20).padding(.vertical, 8)
                switch tab {
                case 0: BuyList(trader: t)
                case 1: SellView(trader: t, selection: $selection)
                default: TraderQuests(trader: t)
                }
            }
        }
    }
}

struct BuyList: View {
    let trader: TraderDefinition
    @Environment(AppModel.self) private var app
    @State private var category: ItemCategory?
    var body: some View {
        let content = app.content
        let ll = Economy.loyaltyLevel(trader, profile: app.profile)
        let offers = trader.stock.enumerated().filter { _, o in category == nil || content.items[o.itemId]?.category == category }
        VStack(alignment: .leading) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack {
                    chip(nil, "All")
                    ForEach(Array(Set(trader.stock.compactMap { content.items[$0.itemId]?.category })).sorted { $0.rawValue < $1.rawValue }, id: \.self) { c in chip(c, c.rawValue.capitalized) }
                }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 8)], spacing: 8) {
                    ForEach(offers, id: \.offset) { i, o in
                        let def = content.items[o.itemId]
                        let locked = o.loyalty > ll
                        let left = Economy.remaining(o, trader: trader, profile: app.profile)
                        HStack {
                            Rectangle().fill(Theme.rarity(def?.rarity ?? .common).opacity(0.5)).frame(width: 6)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(def?.name ?? o.itemId).font(Theme.mono(12, .bold)).lineLimit(1)
                                if let b = o.barter {
                                    Text("Barter: " + b.map { "\($0.count)× \(content.items[$0.itemId]?.shortName ?? $0.itemId)" }.joined(separator: ", ")).font(Theme.mono(10)).foregroundStyle(Theme.dim)
                                } else {
                                    Text(Theme.credits(Economy.price(of: o, trader: trader, content: content, profile: app.profile))).font(Theme.mono(11)).foregroundStyle(Theme.accent)
                                }
                                Text(locked ? "Loyalty \(o.loyalty) required" : (left.map { "\($0) left" } ?? "In stock")).font(Theme.mono(10)).foregroundStyle(locked ? Theme.bad : Theme.dim)
                            }
                            Spacer()
                            ActionButton(title: "BUY", enabled: !locked && (left ?? 1) > 0) {
                                let n = (def?.maxStack ?? 1) > 1 ? min(def?.maxStack ?? 1, 60) : 1
                                app.mutate { p in
                                    do { try Economy.buy(o, from: trader, count: n, profile: &p, content: content); app.notify("Bought \(n)× \(def?.shortName ?? "")"); app.audio.play(.click, at: .zero) }
                                    catch { app.notify("Can't buy: \(error)") }
                                }
                            }
                        }
                        .padding(8).background(Theme.panel, in: RoundedRectangle(cornerRadius: 4)).opacity(locked ? 0.5 : 1)
                    }
                }
            }
        }
        .padding(.horizontal, 20)
    }
    func chip(_ c: ItemCategory?, _ t: String) -> some View {
        Button { category = c } label: { Text(t).font(Theme.mono(11, .bold)).padding(6).background(category == c ? Theme.accent.opacity(0.5) : Theme.panel, in: Capsule()) }.buttonStyle(.plain)
    }
}

struct SellView: View {
    let trader: TraderDefinition
    @Binding var selection: String?
    @Environment(AppModel.self) private var app
    var body: some View {
        let content = app.content
        HStack(alignment: .top) {
            ScrollView {
                ItemGridView(grid: app.profile.stash, ref: .stash, content: content, cell: 38, selection: $selection, onDrop: { _, _, _, _ in false },
                             onDoubleTap: { id in sell(id) })
            }
            VStack(alignment: .leading, spacing: 10) {
                if let s = selection, let it = app.profile.stash.find(s) {
                    ItemDetail(item: it, content: content)
                    if let price = Economy.sellPrice(it, to: trader, content: content) {
                        ActionButton(title: "SELL FOR \(Theme.credits(price))", icon: "dollarsign.circle") { sell(s) }
                    } else { Text("\(trader.name) won't buy this.").font(Theme.mono(12)).foregroundStyle(Theme.bad) }
                } else {
                    Text("Select an item to sell. Double-tap sells instantly.").font(Theme.mono(12)).foregroundStyle(Theme.dim)
                }
                Text("Buys: " + trader.buys.map(\.rawValue).joined(separator: ", ")).font(Theme.mono(10)).foregroundStyle(Theme.dim)
            }
            .frame(width: 340)
        }
        .padding(.horizontal, 20)
    }
    func sell(_ id: String) {
        app.mutate { p in
            do { let v = try Economy.sell(id, to: trader, profile: &p, content: app.content); p.stats.totalEarned += v; app.notify("Sold for \(Theme.credits(v))"); selection = nil }
            catch { app.notify("\(trader.name) won't buy that") }
        }
    }
}

struct TraderQuests: View {
    let trader: TraderDefinition
    @Environment(AppModel.self) private var app
    @State private var openQuest: String?
    var body: some View {
        let quests = app.content.quests.values.filter { $0.trader == trader.id && (app.profile.quests[$0.id]?.state ?? .locked) != .locked }.sorted { $0.id < $1.id }
        HStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if quests.isEmpty { Text("\(trader.name) has nothing for you yet.").font(Theme.mono(12)).foregroundStyle(Theme.dim) }
                    ForEach(quests, id: \.id) { q in
                        let st = app.profile.quests[q.id]?.state ?? .locked
                        Button { openQuest = q.id; speak(q) } label: {
                            HStack {
                                Image(systemName: st == .completed ? "checkmark.circle.fill" : st == .active ? "circle.dashed" : "exclamationmark.circle").foregroundStyle(st == .completed ? Theme.good : Theme.accent)
                                VStack(alignment: .leading) {
                                    Text(q.title).font(Theme.mono(13, .bold))
                                    Text("Act \(q.act) · \(st.rawValue)\(q.story == true ? " · STORY" : "")").font(Theme.mono(10)).foregroundStyle(Theme.dim)
                                }
                                Spacer()
                            }
                            .padding(8).background(openQuest == q.id ? Theme.panelStrong : Theme.panel, in: RoundedRectangle(cornerRadius: 4))
                        }.buttonStyle(.plain)
                    }
                }
            }.frame(width: 330)
            if let id = openQuest, let q = app.content.quests[id] { QuestDetail(quest: q) }
            Spacer()
        }
        .padding(.horizontal, 20)
    }
    func speak(_ q: QuestDefinition) {
        guard app.settings.voices, let line = (app.profile.quests[q.id]?.state == .completed ? q.dialogueEnd : q.dialogueStart)?.first else { return }
        app.speech.say(line.text, pitch: CutscenePitch.of(line.speaker))
    }
}

struct QuestDetail: View {
    let quest: QuestDefinition
    @Environment(AppModel.self) private var app
    @State private var choice: String?
    var body: some View {
        let content = app.content
        let st = app.profile.quests[quest.id]
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(quest.title.uppercased()).font(Theme.mono(18, .black))
                Text(quest.description).font(Theme.mono(12)).foregroundStyle(Theme.dim)
                ForEach(Array(((st?.state == .completed ? quest.dialogueEnd : quest.dialogueStart) ?? []).enumerated()), id: \.offset) { _, l in
                    (Text(l.speaker + ": ").bold().foregroundColor(Theme.accent) + Text("“\(l.text)”")).font(Theme.mono(12))
                }
                Divider()
                ForEach(Array(quest.objectives.enumerated()), id: \.offset) { i, o in
                    let prog = st?.progress[safe: i] ?? 0
                    HStack {
                        Image(systemName: prog >= o.needed ? "checkmark.square.fill" : "square").foregroundStyle(prog >= o.needed ? Theme.good : Theme.dim)
                        Text("\(o.text)  \(prog)/\(o.needed)").font(Theme.mono(12))
                        Spacer()
                        if st?.state == .active, (o.kind == .handIn || o.kind == .findInRaid), prog < o.needed {
                            let have = app.profile.stash.items.filter { $0.item.defId == o.target && (o.kind == .handIn || $0.item.foundInRaid) }.reduce(0) { $0 + $1.item.count }
                            ActionButton(title: "HAND IN (\(have))", enabled: have > 0) {
                                app.mutate { p in _ = QuestEngine.handIn(questId: quest.id, objective: i, profile: &p, quests: Array(content.quests.values)) }
                            }
                        }
                    }
                }
                Text("Rewards: \(quest.rewards.xp) XP · \(Theme.credits(quest.rewards.credits))" + ((quest.rewards.items ?? []).isEmpty ? "" : " · " + (quest.rewards.items ?? []).map { "\($0.count)× \(content.items[$0.itemId]?.shortName ?? $0.itemId)" }.joined(separator: ", ")))
                    .font(Theme.mono(11)).foregroundStyle(Theme.accent)
                switch st?.state {
                case .available: ActionButton(title: "ACCEPT", icon: "checkmark") { app.mutate { p in _ = QuestEngine.accept(quest.id, profile: &p, quests: Array(content.quests.values)) } }
                case .active:
                    if let cs = quest.choices, !cs.isEmpty {
                        ForEach(cs, id: \.id) { c in
                            Button { choice = c.id } label: {
                                HStack { Image(systemName: choice == c.id ? "largecircle.fill.circle" : "circle"); Text(c.text).font(Theme.mono(12)) }
                            }.buttonStyle(.plain)
                        }
                    }
                    ActionButton(title: "COMPLETE", icon: "flag.checkered", enabled: QuestEngine.isReady(quest, app.profile) && (quest.choices == nil || choice != nil)) {
                        app.completeQuest(quest, choice: choice)
                    }
                default: EmptyView()
                }
            }
            .padding(12)
        }
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
    }
}

