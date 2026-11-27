import SwiftUI
import HollowCore

/// In-raid inventory (and loot container when `containerId` is set). Drag & drop between grids, double tap to quick-move.
struct RaidInventoryOverlay: View {
    let raid: RaidController
    let containerId: Int?
    @State private var selection: String?
    @State private var rotate = false
    @State private var tick = 0
    var content: ContentDatabase { raid.content }

    var body: some View {
        let s = raid.session
        ZStack {
            Color.black.opacity(0.82).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(containerId == nil ? "INVENTORY" : "LOOT").font(Theme.title(24))
                    Text(String(format: "%.1f kg", s.weight)).font(Theme.mono(13)).foregroundStyle(s.encumbrance == .normal ? Theme.text : Theme.bad)
                    Toggle("Rotate", isOn: $rotate).toggleStyle(.button).font(Theme.mono(11))
                    Spacer()
                    if let sel = selection, let item = s.inventory.allItems.first(where: { $0.id == sel }) {
                        if content.meds.values.contains(where: { $0.itemId == item.defId }) {
                            ActionButton(title: "USE", icon: "cross.case") { raid.overlay = .health }
                        }
                        ActionButton(title: "DROP", icon: "arrow.down.to.line", tint: Theme.dim) { raid.session.drop(sel); selection = nil; tick += 1 }
                    }
                    ActionButton(title: "CLOSE", icon: "xmark") { raid.overlay = .none }
                }
                HStack(alignment: .top, spacing: 14) {
                    ScrollView { playerColumn }.frame(width: 470)
                    if let cid = containerId, let c = s.container(cid) {
                        VStack(alignment: .leading) {
                            Text(c.name.uppercased()).font(Theme.mono(14, .bold)).foregroundStyle(Theme.accent)
                            ItemGridView(grid: c.grid, ref: .container(cid), content: content, cell: 44, revealed: c.isBody ? nil : c.revealed, selection: $selection,
                                         onDrop: { id, src, x, y in drop(id, src, .container(cid), x, y) },
                                         onDoubleTap: { id in _ = raid.session.take(id, from: cid); tick += 1 })
                            if !c.isBody && c.revealed < c.grid.items.count { ProgressView("Searching…").font(Theme.mono(11)) }
                            ActionButton(title: "TAKE ALL", icon: "tray.and.arrow.down") {
                                for p in c.grid.items.prefix(c.isBody ? c.grid.items.count : c.revealed) { _ = raid.session.take(p.item.id, from: cid) }
                                tick += 1
                            }
                        }
                    }
                    if let sel = selection, let it = s.inventory.allItems.first(where: { $0.id == sel }) ?? containerId.flatMap({ s.container($0)?.grid.find(sel) }) {
                        Panel { ItemDetail(item: it, content: content) }.frame(width: 300)
                    }
                }
            }
            .padding(24)
            .id(tick)
        }
        .task(id: containerId) {
            // Search animation: reveal items over time.
            guard let cid = containerId else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 100_000_000)
                raid.session.search(cid, dt: 0.1)
                tick += 1
                if let c = raid.session.container(cid), c.revealed >= c.grid.items.count { break }
            }
        }
    }

    var playerColumn: some View {
        let inv = raid.session.inventory
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(spacing: 4) { slot(.helmet); slot(.armor); slot(.faceCover); slot(.headset) }
                VStack(spacing: 4) { slot(.primary, wide: true); slot(.primary2, wide: true); slot(.secondary); slot(.rig); slot(.backpack) }
            }
            grid("Pockets", .pockets)
            if inv.equipment[.rig]?.grid != nil { grid("Rig", .slot(.rig)) }
            if inv.equipment[.backpack]?.grid != nil { grid("Backpack", .slot(.backpack)) }
            grid("Secure pouch", .slot(.pouch))
        }
    }

    func grid(_ title: String, _ ref: GridRef) -> some View {
        Panel(title: title) {
            if let g = raid.session.grid(ref) {
                ItemGridView(grid: g, ref: ref, content: content, cell: 40, selection: $selection,
                             onDrop: { id, src, x, y in drop(id, src, ref, x, y) },
                             onDoubleTap: { id in
                                 if let cid = containerId { _ = raid.session.put(id, into: cid); tick += 1 }
                             })
            }
        }
    }

    func slot(_ s: EquipmentSlot, wide: Bool = false) -> some View {
        SlotView(slot: s, item: raid.session.inventory.equipment[s], content: content, size: CGSize(width: wide ? 230 : 110, height: wide ? 64 : 50),
                 selection: $selection, onDrop: { id, src in
                     let ref = GridRef(key: src) ?? find(id)
                     guard let ref else { return false }
                     let ok = raid.session.equip(id, fromGrid: ref, slot: s); tick += 1; return ok
                 })
    }

    func find(_ id: String) -> GridRef? {
        let s = raid.session
        if s.inventory.pockets.find(id) != nil { return .pockets }
        for slot in EquipmentSlot.allCases where s.inventory.equipment[slot]?.grid?.find(id) != nil { return .slot(slot) }
        if let cid = containerId, s.container(cid)?.grid.find(id) != nil { return .container(cid) }
        return nil
    }

    func drop(_ id: String, _ src: String, _ to: GridRef, _ x: Int, _ y: Int) -> Bool {
        defer { tick += 1 }
        if src.hasPrefix("equip:"), let slot = EquipmentSlot(rawValue: String(src.dropFirst(6))) {
            return raid.session.unequip(slot, to: to, x: x, y: y, rotated: rotate)
        }
        guard let from = GridRef(key: src) ?? find(id) else { return false }
        return raid.session.moveItem(id, from: from, to: to, x: x, y: y, rotated: rotate)
    }
}

struct RaidMapOverlay: View {
    let raid: RaidController
    var body: some View {
        let s = raid.session
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea().onTapGesture { raid.overlay = .none }
            HStack(alignment: .top, spacing: 20) {
                // You only know the map if you carry... everyone gets a basic map; extracts shown are for your spawn side only.
                MapImage(map: s.map, playerPos: s.player.position, playerYaw: s.player.yaw,
                         extracts: s.state.extracts.map { e in (e.pos, e.name, raid.hud.extracts.first { $0.name == e.name }?.status ?? "") },
                         markers: MetaGame.questMarkers(for: s.map.id, profile: raid.app.profile, content: raid.content).map(\.pos))
                    .frame(width: 520, height: 520)
                VStack(alignment: .leading, spacing: 8) {
                    Text(s.map.name.uppercased()).font(Theme.title(22))
                    Text("Time left \(raid.hud.raidTime)").font(Theme.mono(13))
                    Text("EXTRACTS").font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent)
                    ForEach(Array(raid.hud.extracts.enumerated()), id: \.offset) { _, e in
                        Text("\(e.name) — \(e.status) — \(e.distance) m").font(Theme.mono(12)).foregroundStyle(e.status == "OPEN" ? Theme.good : Theme.text)
                    }
                    ActionButton(title: "CLOSE", icon: "xmark") { raid.overlay = .none }
                }
                .frame(width: 320)
            }
        }
    }
}

/// Body diagram: tap a part, then a med to apply it (or drag a med onto a part).
struct HealthOverlay: View {
    let raid: RaidController
    @State private var part: BodyPart = .thorax
    var body: some View {
        let s = raid.session
        let h = raid.hud.health
        let meds = s.inventory.allItems.filter { it in s.content.meds.values.contains { $0.itemId == it.defId } }
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            HStack(alignment: .top, spacing: 30) {
                BodyDiagram(health: h, selected: $part) { p, medId in raid.session.useMed(itemId: medId, on: p); raid.overlay = .none }
                    .frame(width: 260, height: 440)
                VStack(alignment: .leading, spacing: 8) {
                    Text("HEALTH  \(Int(h.total))/\(Int(h.maxTotal))").font(Theme.title(22))
                    Text("Energy \(Int(h.energy)) · Water \(Int(h.hydration))").font(Theme.mono(12))
                    let st = h[part]
                    Text("\(part.rawValue.uppercased()): \(Int(st.hp))/\(Int(st.maxHP))\(st.destroyed ? " DESTROYED" : "")").font(Theme.mono(14, .bold))
                    Text(st.effects.map(\.rawValue).joined(separator: ", ").nilIfEmpty ?? "No effects").font(Theme.mono(12)).foregroundStyle(Theme.dim)
                    Text("MEDS").font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent).padding(.top, 8)
                    ForEach(meds, id: \.id) { m in
                        let def = s.content.items[m.defId]
                        Button { raid.session.useMed(itemId: m.id, on: part); raid.overlay = .none } label: {
                            HStack { Text(def?.name ?? m.defId).font(Theme.mono(12)); Spacer(); if let hp = m.med?.hpLeft, hp > 0 { Text("\(Int(hp)) HP").font(Theme.mono(11)) } }
                                .padding(8).background(Theme.panel, in: RoundedRectangle(cornerRadius: 3))
                        }
                        .buttonStyle(.plain)
                        .draggable(DragPayload.encode(m.id, "med"))
                    }
                    if meds.isEmpty { Text("No meds carried.").font(Theme.mono(12)).foregroundStyle(Theme.dim) }
                    ActionButton(title: "CLOSE", icon: "xmark") { raid.overlay = .none }
                }
                .frame(width: 360)
            }
        }
    }
}

struct BodyDiagram: View {
    let health: Health
    @Binding var selected: BodyPart
    var onDropMed: (BodyPart, String) -> Void
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let rects: [(BodyPart, CGRect)] = [
                (.head, CGRect(x: w * 0.4, y: 0, width: w * 0.2, height: h * 0.13)),
                (.thorax, CGRect(x: w * 0.3, y: h * 0.14, width: w * 0.4, height: h * 0.22)),
                (.stomach, CGRect(x: w * 0.32, y: h * 0.37, width: w * 0.36, height: h * 0.14)),
                (.leftArm, CGRect(x: w * 0.12, y: h * 0.14, width: w * 0.16, height: h * 0.36)),
                (.rightArm, CGRect(x: w * 0.72, y: h * 0.14, width: w * 0.16, height: h * 0.36)),
                (.leftLeg, CGRect(x: w * 0.32, y: h * 0.52, width: w * 0.17, height: h * 0.46)),
                (.rightLeg, CGRect(x: w * 0.51, y: h * 0.52, width: w * 0.17, height: h * 0.46)),
            ]
            ZStack(alignment: .topLeading) {
                ForEach(rects, id: \.0) { part, r in
                    let s = health[part]
                    RoundedRectangle(cornerRadius: 6)
                        .fill(s.destroyed ? Color.black : Color(hue: 0.33 * s.hp / max(1, s.maxHP), saturation: 0.7, brightness: 0.7))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(selected == part ? Theme.accent : .white.opacity(0.3), lineWidth: selected == part ? 3 : 1))
                        .overlay(VStack(spacing: 1) {
                            Text("\(Int(s.hp))").font(Theme.mono(11, .bold))
                            if s.effects.contains(.heavyBleed) { Image(systemName: "drop.fill").foregroundStyle(.red) }
                            else if s.effects.contains(.lightBleed) { Image(systemName: "drop").foregroundStyle(.red) }
                            if s.effects.contains(.fracture) { Image(systemName: "bolt.fill").foregroundStyle(.yellow) }
                        })
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                        .onTapGesture { selected = part }
                        .dropDestination(for: String.self) { p, _ in
                            guard let s = p.first, let (id, _) = DragPayload.decode(s) else { return false }
                            onDropMed(part, id); return true
                        }
                }
            }
        }
    }
}
