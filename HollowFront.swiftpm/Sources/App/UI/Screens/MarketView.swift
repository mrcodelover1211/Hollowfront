import SwiftUI
import HollowCore

/// Offline flea market: buy simulated offers at dynamic prices, list your own items.
struct MarketView: View {
    @Environment(AppModel.self) private var app
    @State private var search = ""
    @State private var selection: String?
    @State private var price: Double = 0
    var content: ContentDatabase { app.content }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Flea Market", subtitle: "Prices react to what you sell")
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading) {
                    TextField("Search items", text: $search).textFieldStyle(.roundedBorder).font(Theme.mono(13))
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(offers, id: \.id) { def in
                                let p = Int(Double(app.profile.flea.marketPrice(def.id, content)) * 1.08)
                                let demand = app.profile.flea.demand[def.id] ?? 1
                                HStack {
                                    Rectangle().fill(Theme.rarity(def.rarity)).frame(width: 4)
                                    Text(def.name).font(Theme.mono(12)).lineLimit(1)
                                    Spacer()
                                    Image(systemName: demand > 1.02 ? "arrow.up.right" : demand < 0.98 ? "arrow.down.right" : "minus").foregroundStyle(demand > 1 ? Theme.good : Theme.bad).font(.caption)
                                    Text(Theme.credits(p)).font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent)
                                    ActionButton(title: "BUY") {
                                        app.mutate { pr in do { try FleaMarket.buyOffer(def.id, profile: &pr, content: content); app.notify("Bought \(def.shortName)") } catch { app.notify("Can't buy: \(error)") } }
                                    }
                                }
                                .padding(6).background(Theme.panel, in: RoundedRectangle(cornerRadius: 3))
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Panel(title: "Your listings (\(app.profile.flea.listings.count)/\(FleaMarket.maxListings))") {
                        ForEach(app.profile.flea.listings) { l in
                            HStack { Text(content.items[l.item.defId]?.shortName ?? l.item.defId).font(Theme.mono(12)); Spacer(); Text(Theme.credits(l.price)).font(Theme.mono(12)) }
                        }
                        if app.profile.flea.listings.isEmpty { Text("Nothing listed.").font(Theme.mono(11)).foregroundStyle(Theme.dim) }
                    }
                    Panel(title: "List an item") {
                        ScrollView { ItemGridView(grid: app.profile.stash, ref: .stash, content: content, cell: 30, selection: $selection, onDrop: { _, _, _, _ in false }) }.frame(height: 220)
                        if let s = selection, let it = app.profile.stash.find(s) {
                            let market = app.profile.flea.marketPrice(it.defId, content) * it.count
                            Text("\(content.items[it.defId]?.name ?? "") · market \(Theme.credits(market))").font(Theme.mono(11))
                            Slider(value: $price, in: Double(max(1, market / 3))...Double(max(2, market * 3)))
                                .onAppear { price = Double(market) }.onChange(of: s) { _, _ in price = Double(market) }
                            let fee = app.profile.flea.fee(for: it, price: Int(price), content)
                            Text("Ask \(Theme.credits(Int(price))) · fee \(Theme.credits(fee))").font(Theme.mono(11)).foregroundStyle(Theme.accent)
                            ActionButton(title: "LIST", icon: "tag") {
                                app.mutate { p in do { try FleaMarket.list(s, price: Int(price), profile: &p, content: content, now: app.now); selection = nil; app.notify("Listed") } catch { app.notify("Can't list: \(error)") } }
                            }
                        }
                    }
                }
                .frame(width: 380)
            }
            .padding(.horizontal, 20)
        }
    }

    var offers: [ItemDefinition] {
        content.items.values.filter { $0.fleaBanned != true && $0.category != .quest && $0.basePrice > 0 && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
            .sorted { $0.name < $1.name }
    }
}
