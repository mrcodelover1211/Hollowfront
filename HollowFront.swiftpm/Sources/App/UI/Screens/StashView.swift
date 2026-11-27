import SwiftUI
import HollowCore

/// Stash + loadout: equipment slots, rig/backpack/pocket/pouch grids, stash grid with filters and sorting.
struct StashView: View {
    @Environment(AppModel.self) private var app
    @State private var selection: String?
    @State private var filter: ItemCategory?
    @State private var rotate = false
    @State private var showInsure = false
    var content: ContentDatabase { app.content }

    var selectedItem: ItemInstance? {
        guard let s = selection else { return nil }
        return app.profile.stash.find(s) ?? app.profile.loadout.allItems.first { $0.id == s }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(title: "Stash & Loadout", subtitle: String(format: "Loadout %.1f kg · %@", app.profile.loadout.totalWeight(content), Theme.credits(app.profile.loadout.totalValue(content))))
            HStack(alignment: .top, spacing: 16) {
                ScrollView { loadoutColumn }.frame(width: 470)
                VStack(alignment: .leading, spacing: 8) {
                    toolbar
                    ScrollView([.vertical]) { stashGrid }
                    if let it = selectedItem { Panel { ItemDetail(item: it, content: content); itemActions(it) } }
                }
            }
            .padding(.horizontal, 20)
        }
    }

    var toolbar: some View {
        HStack {
            Text("STASH \(app.profile.stash.width)×\(app.profile.stash.height)").font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent)
            Picker("Filter", selection: $filter) {
                Text("All").tag(ItemCategory?.none)
                ForEach([ItemCategory.weapon, .ammo, .armor, .medical, .attachment, .barter, .valuable, .key, .quest], id: \.self) { c in Text(c.rawValue.capitalized).tag(ItemCategory?.some(c)) }
            }.pickerStyle(.menu)
            Toggle("Rotate", isOn: $rotate).toggleStyle(.button).font(Theme.mono(11))
            Spacer()
            ActionButton(title: "SORT", icon: "arrow.up.arrow.down") {
                app.mutate { p in let left = p.stash.autoSort(content); p.mailbox += left }
            }
        }
    }

    var stashGrid: some View {
        let shown = filter.map { f in
            var g = ItemGrid(width: app.profile.stash.width, height: app.profile.stash.height)
            for p in app.profile.stash.items where content.items[p.item.defId]?.category == f { g.place(p.item, x: p.x, y: p.y, rotated: p.rotated, content) }
            return g
        } ?? app.profile.stash
        return ItemGridView(grid: shown, ref: .stash, content: content, cell: 40, selection: $selection,
                            onDrop: { id, src, x, y in drop(id, src, to: .stash, x, y) },
                            onDoubleTap: { id in app.mutate { p in _ = MetaGame.moveToLoadout(id, profile: &p, content: content) } })
    }

    var loadoutColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                VStack(spacing: 6) {
                    slot(.helmet); slot(.headset); slot(.faceCover); slot(.armor)
                }
                VStack(spacing: 6) {
                    slot(.primary, wide: true); slot(.primary2, wide: true); slot(.secondary); slot(.melee)
                }
            }
            HStack(spacing: 8) { slot(.rig); slot(.backpack) }
            gridPanel("Pockets", .pockets)
            if app.profile.loadout.equipment[.rig]?.grid != nil { gridPanel("Rig", .slot(.rig)) }
            if app.profile.loadout.equipment[.backpack]?.grid != nil { gridPanel("Backpack", .slot(.backpack)) }
            gridPanel("Secure pouch (kept on death)", .slot(.pouch))
        }
    }

    func gridPanel(_ title: String, _ ref: GridRef) -> some View {
        Panel(title: title) {
            if let g = app.profile.grid(ref) {
                ItemGridView(grid: g, ref: ref, content: content, cell: 40, selection: $selection,
                             onDrop: { id, src, x, y in drop(id, src, to: ref, x, y) },
                             onDoubleTap: { id in app.mutate { p in _ = MetaGame.moveToStash(id, profile: &p, content: content) } })
            }
        }
    }

    func slot(_ s: EquipmentSlot, wide: Bool = false) -> some View {
        SlotView(slot: s, item: app.profile.loadout.equipment[s], content: content, size: CGSize(width: wide ? 230 : 110, height: wide ? 70 : 56),
                 selection: $selection, onDrop: { id, src in equip(id, src, s) })
    }

    // MARK: moves
    func drop(_ id: String, _ src: String, to: GridRef, _ x: Int, _ y: Int) -> Bool {
        var ok = false
        app.mutate { p in
            if src.hasPrefix("equip:"), let slot = EquipmentSlot(rawValue: String(src.dropFirst(6))) {
                guard slot != .pouch, let item = p.loadout.equipment[slot], var g = p.grid(to) else { return }
                if case let .slot(s) = to, s == slot { return }
                if g.place(item, x: x, y: y, rotated: rotate, content) {
                    p.loadout.equipment[slot] = nil
                    if to == .stash { p.stash = g } else { p.loadout.setGrid(to, g) }
                    ok = true
                }
                return
            }
            let from = GridRef(key: src) ?? findRef(id, p)
            if let from { ok = p.moveItem(id, from: from, to: to, x: x, y: y, rotated: rotate, content: content) }
        }
        if !ok { app.notify("Doesn't fit there") }
        return ok
    }

    func findRef(_ id: String, _ p: Profile) -> GridRef? {
        if p.stash.find(id) != nil { return .stash }
        if p.loadout.pockets.find(id) != nil { return .pockets }
        for s in EquipmentSlot.allCases where p.loadout.equipment[s]?.grid?.find(id) != nil { return .slot(s) }
        return nil
    }

    func equip(_ id: String, _ src: String, _ slot: EquipmentSlot) -> Bool {
        var ok = false
        app.mutate { p in
            guard p.loadout.equipment[slot] == nil || p.stash.find(id) != nil else { return }
            if let ref = GridRef(key: src) ?? findRef(id, p), var g = p.grid(ref), let item = g.find(id), p.loadout.canEquip(item, in: slot, content) {
                g.remove(id)
                if ref == .stash { p.stash = g } else { p.loadout.setGrid(ref, g) }
                if let old = p.loadout.equip(item, in: slot, content) { p.stash.add(old, content) }
                ok = true
            }
        }
        if !ok { app.notify("Can't equip that there") }
        return ok
    }

    @ViewBuilder
    func itemActions(_ it: ItemInstance) -> some View {
        HStack {
            if app.profile.stash.find(it.id) != nil {
                ActionButton(title: "TO LOADOUT", icon: "arrow.left") { app.mutate { p in _ = MetaGame.moveToLoadout(it.id, profile: &p, content: content) } }
                ActionButton(title: "TO POUCH", icon: "lock.fill") { app.mutate { p in _ = MetaGame.moveToLoadout(it.id, profile: &p, content: content, pouch: true) } }
                if it.count > 1 { ActionButton(title: "SPLIT", icon: "square.split.2x1") { app.mutate { p in _ = p.stash.split(it.id, count: it.count / 2, content) } } }
            } else {
                ActionButton(title: "TO STASH", icon: "arrow.right") { app.mutate { p in _ = MetaGame.moveToStash(it.id, profile: &p, content: content) } }
            }
            if app.profile.insured[it.id] == nil, content.items[it.defId]?.category != .quest {
                ActionButton(title: "INSURE \(Theme.credits(Insurance.cost(it, tier: .basic, content: content, profile: app.profile)))", icon: "shield") {
                    app.mutate { p in do { try Insurance.insure(it.id, tier: .basic, profile: &p, content: content) } catch { app.notify("Can't insure: \(error)") } }
                }
                ActionButton(title: "PREMIUM", icon: "shield.fill", tint: .yellow) {
                    app.mutate { p in do { try Insurance.insure(it.id, tier: .premium, profile: &p, content: content) } catch { app.notify("Can't insure: \(error)") } }
                }
            } else if let t = app.profile.insured[it.id] { Text("INSURED (\(t.rawValue))").font(Theme.mono(11, .bold)).foregroundStyle(Theme.good) }
        }
    }
}
