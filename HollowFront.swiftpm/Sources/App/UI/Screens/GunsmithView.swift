import SwiftUI
import HollowCore

/// Gunsmith: modular attachment tree, live stats, conflicts, presets, buy missing parts.
struct GunsmithView: View {
    @Environment(AppModel.self) private var app
    @State private var weaponId: String?
    @State private var presetName = ""
    var content: ContentDatabase { app.content }

    /// Weapons in stash or loadout.
    var weapons: [(ItemInstance, String)] {
        var out: [(ItemInstance, String)] = []
        for s in [EquipmentSlot.primary, .primary2, .secondary] { if let w = app.profile.loadout.equipment[s] { out.append((w, "equipped \(s.rawValue)")) } }
        for p in app.profile.stash.items where content.weapons.values.contains(where: { $0.itemId == p.item.defId }) { out.append((p.item, "stash")) }
        return out
    }

    func current() -> ItemInstance? { weapons.first { $0.0.id == weaponId }?.0 }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Gunsmith")
            HStack(alignment: .top, spacing: 14) {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(weapons, id: \.0.id) { w, where_ in
                            Button { weaponId = w.id } label: {
                                HStack { Text(content.items[w.defId]?.shortName ?? w.defId).font(Theme.mono(13, .bold)); Spacer(); Text(where_).font(Theme.mono(10)).foregroundStyle(Theme.dim) }
                                    .padding(8).background(weaponId == w.id ? Theme.panelStrong : Theme.panel, in: RoundedRectangle(cornerRadius: 3))
                            }.buttonStyle(.plain)
                        }
                        if weapons.isEmpty { Text("No weapons. Buy one from Mara.").font(Theme.mono(12)).foregroundStyle(Theme.dim) }
                    }
                }.frame(width: 240)
                if let w = current(), let base = content.weapons.values.first(where: { $0.itemId == w.defId }) {
                    slotsColumn(w, base)
                    statsColumn(w, base)
                } else { Spacer() }
            }
            .padding(.horizontal, 20)
        }
    }

    func slotsColumn(_ w: ItemInstance, _ base: WeaponDefinition) -> some View {
        let installed = Gunsmith.installed(w, content: content)
        let slots = Gunsmith.availableSlots(base, installed: installed)
        return ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(slots, id: \.self) { slot in
                    Panel(title: slot) {
                        HStack {
                            Text(installed[slot]?.name ?? "— empty —").font(Theme.mono(12, .bold))
                            Spacer()
                            if installed[slot] != nil { ActionButton(title: "REMOVE", tint: Theme.bad) { modify(w.id) { item in Gunsmith.detach(slot: slot, from: &item, content: content) } } }
                        }
                        let candidates = content.attachments.values.filter { $0.slot == slot }.sorted { $0.name < $1.name }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(candidates, id: \.id) { a in
                                    let fits = { var inst = installed; inst[slot] = nil; if case .success = Gunsmith.canAttach(a, to: base, installed: inst) { return true }; return false }()
                                    let owned = app.profile.stash.count(of: a.itemId)
                                    Button { attach(a, to: w.id) } label: {
                                        VStack(alignment: .leading) {
                                            Text(a.name).font(Theme.mono(10, .bold)).lineLimit(1)
                                            Text(owned > 0 ? "owned \(owned)" : Theme.credits(content.items[a.itemId]?.basePrice ?? 0)).font(Theme.mono(9)).foregroundStyle(owned > 0 ? Theme.good : Theme.dim)
                                        }
                                        .padding(6).frame(width: 140, alignment: .leading)
                                        .background(fits ? Theme.panelStrong : Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 3))
                                    }.buttonStyle(.plain).disabled(!fits)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    func statsColumn(_ w: ItemInstance, _ base: WeaponDefinition) -> some View {
        let b = Gunsmith.build(w, content: content)
        return VStack(alignment: .leading, spacing: 8) {
            Panel(title: "Stats") {
                if let b {
                    StatBar(label: "Ergonomics", value: b.def.ergonomics, max: 100)
                    StatBar(label: "Recoil V", value: b.def.recoilVertical, max: 700)
                    StatBar(label: "Recoil H", value: b.def.recoilHorizontal, max: 700)
                    StatBar(label: "Accuracy MOA", value: b.def.accuracyMOA, max: 12)
                    StatBar(label: "Velocity m/s", value: b.def.muzzleVelocity, max: 1000)
                    StatBar(label: "Mag size", value: Double(b.def.magazineCapacity), max: 100)
                    StatBar(label: "Weight kg", value: b.weightKg, max: 10)
                    Text([b.zoom > 1 ? String(format: "%.1f× optic", b.zoom) : nil, b.suppressed ? "suppressed" : nil, b.nightVision ? "night vision" : nil,
                          b.thermal ? "thermal" : nil, b.light ? "light" : nil, b.laser ? "laser" : nil].compactMap { $0 }.joined(separator: " · ")).font(Theme.mono(11)).foregroundStyle(Theme.accent)
                }
            }
            Panel(title: "Presets") {
                HStack { TextField("Preset name", text: $presetName).textFieldStyle(.roundedBorder); ActionButton(title: "SAVE") { app.mutate { $0.presets[presetName.isEmpty ? "Preset \($0.presets.count + 1)" : presetName] = w } } }
                ForEach(app.profile.presets.keys.sorted(), id: \.self) { name in
                    if let preset = app.profile.presets[name], preset.defId == w.defId {
                        let missing = Gunsmith.missingParts(preset: preset, stash: app.profile.stash)
                        HStack {
                            Text(name).font(Theme.mono(12))
                            Spacer()
                            if !missing.isEmpty { ActionButton(title: "BUY \(missing.count) MISSING") { buyMissing(missing) } }
                            ActionButton(title: "APPLY", enabled: missing.isEmpty) { applyPreset(preset, to: w.id) }
                        }
                    }
                }
            }
        }
        .frame(width: 360)
    }

    // MARK: ops
    func modify(_ id: String, _ body: (inout ItemInstance) -> [ItemInstance]) {
        app.mutate { p in
            for s in [EquipmentSlot.primary, .primary2, .secondary] where p.loadout.equipment[s]?.id == id {
                var item = p.loadout.equipment[s]!; let freed = body(&item); p.loadout.equipment[s] = item
                for f in freed { p.stash.add(f, content) }; return
            }
            if var item = p.stash.find(id) { let freed = body(&item); p.stash.modify(id) { $0 = item }; for f in freed { p.stash.add(f, content) } }
        }
    }

    func attach(_ a: AttachmentDefinition, to id: String) {
        var part: ItemInstance?
        if let owned = app.profile.stash.items.first(where: { $0.item.defId == a.itemId })?.item { part = owned }
        else {
            // Buy from a trader that stocks it, else the flea market.
            buyMissing([a.itemId])
            part = app.profile.stash.items.first(where: { $0.item.defId == a.itemId })?.item
        }
        guard let part else { app.notify("Couldn't get \(a.name)"); return }
        var attached = false
        app.mutate { p in p.stash.remove(part.id) }      // take the part out first so it can't be freed back twice
        modify(id) { item in
            do { var freed = try Gunsmith.attach(part, to: &item, content: content); freed.removeAll { $0.id == part.id }; attached = true; return freed }
            catch { app.notify("Can't attach: \(error)"); return [] }
        }
        if !attached { app.mutate { p in p.stash.add(part, content) } }
    }

    func buyMissing(_ ids: [String]) {
        app.mutate { p in
            for iid in ids {
                var done = false
                for t in content.traders.values { if let o = t.stock.first(where: { $0.itemId == iid && $0.barter == nil }), (try? Economy.buy(o, from: t, profile: &p, content: content)) != nil { done = true; break } }
                if !done { done = (try? FleaMarket.buyOffer(iid, profile: &p, content: content)) != nil }
                if !done { app.notify("Couldn't buy \(content.items[iid]?.name ?? iid)") }
            }
        }
    }

    func applyPreset(_ preset: ItemInstance, to id: String) {
        for (_, part) in preset.attachments ?? [:] {
            if let a = content.attachments.values.first(where: { $0.itemId == part.defId }) { attach(a, to: id) }
        }
    }
}
