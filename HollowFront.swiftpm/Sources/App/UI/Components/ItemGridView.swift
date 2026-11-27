import SwiftUI
import HollowCore

/// Payload dragged between grids: "<itemId>|<source>".
enum DragPayload {
    static func encode(_ id: String, _ src: String) -> String { "\(id)|\(src)" }
    static func decode(_ s: String) -> (id: String, src: String)? {
        let parts = s.split(separator: "|", maxSplits: 1).map(String.init)
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }
}

/// Serialises a GridRef for drag payloads.
extension GridRef {
    var key: String {
        switch self {
        case .stash: "stash"; case .pockets: "pockets"; case let .slot(s): "slot:\(s.rawValue)"; case let .container(i): "cont:\(i)"
        }
    }
    init?(key: String) {
        if key == "stash" { self = .stash } else if key == "pockets" { self = .pockets }
        else if key.hasPrefix("slot:"), let s = EquipmentSlot(rawValue: String(key.dropFirst(5))) { self = .slot(s) }
        else if key.hasPrefix("cont:"), let i = Int(key.dropFirst(5)) { self = .container(i) }
        else if key.hasPrefix("equip:") { return nil }
        else { return nil }
    }
}

struct ItemTile: View {
    let item: ItemInstance
    let content: ContentDatabase
    let w: Int, h: Int
    let cell: CGFloat
    var selected = false
    var hidden = false
    var body: some View {
        let def = content.items[item.defId]
        ZStack(alignment: .topLeading) {
            Rectangle().fill(hidden ? Color.black.opacity(0.6) : Theme.rarity(def?.rarity ?? .common).opacity(0.35))
            Rectangle().stroke(selected ? Theme.accent : Color.white.opacity(0.25), lineWidth: selected ? 2 : 1)
            if hidden {
                Image(systemName: "questionmark").font(.system(size: cell * 0.4)).foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Image(systemName: icon(def?.category)).font(.system(size: min(CGFloat(w), CGFloat(h)) * cell * 0.38)).foregroundStyle(.white.opacity(0.25))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Text(def?.shortName ?? item.defId).font(Theme.mono(max(8, cell * 0.2), .bold)).foregroundStyle(.white).padding(3).lineLimit(1)
                VStack {
                    Spacer()
                    HStack {
                        if item.foundInRaid { Image(systemName: "checkmark.seal.fill").font(.system(size: cell * 0.18)).foregroundStyle(.white.opacity(0.7)) }
                        Spacer()
                        if item.count > 1 { Text("\(item.count)").font(Theme.mono(max(8, cell * 0.2), .bold)).foregroundStyle(.white) }
                        if let d = item.durability { Text(String(format: "%.0f", d)).font(Theme.mono(max(8, cell * 0.18))).foregroundStyle(.yellow) }
                        if let m = item.magazine { Text("\(m.count)").font(Theme.mono(max(8, cell * 0.18))).foregroundStyle(.white.opacity(0.8)) }
                    }
                    .padding(3)
                }
            }
        }
        .frame(width: CGFloat(w) * cell - 1, height: CGFloat(h) * cell - 1)
    }

    func icon(_ c: ItemCategory?) -> String {
        switch c {
        case .weapon: "scope"; case .ammo: "circle.grid.3x3.fill"; case .armor: "shield.fill"; case .helmet: "shield.lefthalf.filled"
        case .medical: "cross.case.fill"; case .food: "takeoutbag.and.cup.and.straw.fill"; case .key: "key.fill"; case .valuable: "diamond.fill"
        case .rig, .backpack, .container: "bag.fill"; case .attachment: "wrench.and.screwdriver.fill"; case .grenade: "circle.circle.fill"
        case .quest: "star.fill"; case .info: "doc.text.fill"; case .headset: "headphones"; case .melee: "scissors"; default: "cube.fill"
        }
    }
}

/// Tetris inventory grid with drag & drop, tap to select, double tap for quick-move.
struct ItemGridView: View {
    let grid: ItemGrid
    let ref: GridRef
    let content: ContentDatabase
    var cell: CGFloat = 44
    var revealed: Int? = nil                  // container search: only the first N items are visible
    @Binding var selection: String?
    var onDrop: (_ itemId: String, _ from: String, _ x: Int, _ y: Int) -> Bool
    var onDoubleTap: (_ itemId: String) -> Void = { _ in }
    var onLongPress: (_ itemId: String) -> Void = { _ in }
    @State private var rotateNext = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Cells
            Canvas { ctx, size in
                for y in 0..<grid.height { for x in 0..<grid.width {
                    let r = CGRect(x: CGFloat(x) * cell, y: CGFloat(y) * cell, width: cell - 1, height: cell - 1)
                    ctx.fill(Path(r), with: .color(Color.white.opacity(0.04)))
                    ctx.stroke(Path(r), with: .color(Color.white.opacity(0.08)), lineWidth: 0.5)
                } }
            }
            .frame(width: CGFloat(grid.width) * cell, height: CGFloat(grid.height) * cell)
            ForEach(Array(grid.items.enumerated()), id: \.element.item.id) { idx, p in
                let s = ItemGrid.size(of: p.item, content, rotated: p.rotated)
                let hidden = revealed.map { idx >= $0 } ?? false
                ItemTile(item: p.item, content: content, w: s.w, h: s.h, cell: cell, selected: selection == p.item.id, hidden: hidden)
                    .offset(x: CGFloat(p.x) * cell, y: CGFloat(p.y) * cell)
                    .onTapGesture(count: 2) { if !hidden { onDoubleTap(p.item.id) } }
                    .onTapGesture { if !hidden { selection = selection == p.item.id ? nil : p.item.id } }
                    .onLongPressGesture(minimumDuration: 0.45) { if !hidden { onLongPress(p.item.id) } }
                    .draggable(DragPayload.encode(p.item.id, ref.key)) {
                        ItemTile(item: p.item, content: content, w: s.w, h: s.h, cell: cell, selected: true).opacity(0.85)
                    }
                    .allowsHitTesting(true)
            }
        }
        .frame(width: CGFloat(grid.width) * cell, height: CGFloat(grid.height) * cell, alignment: .topLeading)
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { payloads, location in
            guard let s = payloads.first, let (id, src) = DragPayload.decode(s) else { return false }
            let x = max(0, Int(location.x / cell)), y = max(0, Int(location.y / cell))
            return onDrop(id, src, x, y)
        }
        // Tap on an empty cell places the selected item there (alternative to drag & drop).
        .simultaneousGesture(SpatialTapGesture().onEnded { v in
            guard let sel = selection, grid.find(sel) == nil else { return }
            let x = Int(v.location.x / cell), y = Int(v.location.y / cell)
            if onDrop(sel, "selected", x, y) { selection = nil }
        })
    }
}

/// Equipment slot drop target.
struct SlotView: View {
    let slot: EquipmentSlot
    let item: ItemInstance?
    let content: ContentDatabase
    var size: CGSize = CGSize(width: 120, height: 64)
    @Binding var selection: String?
    var onDrop: (_ itemId: String, _ from: String) -> Bool
    var onTap: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(slot.rawValue.uppercased()).font(Theme.mono(9, .bold)).foregroundStyle(Theme.dim)
            ZStack {
                Rectangle().fill(Color.white.opacity(0.04)).overlay(Rectangle().stroke(Color.white.opacity(0.12)))
                if let item {
                    let def = content.items[item.defId]
                    ItemTile(item: item, content: content, w: 1, h: 1, cell: min(size.width, size.height), selected: selection == item.id)
                        .frame(width: size.width, height: size.height)
                        .background(Theme.rarity(def?.rarity ?? .common).opacity(0.2))
                        .draggable(DragPayload.encode(item.id, "equip:\(slot.rawValue)"))
                        .onTapGesture { selection = selection == item.id ? nil : item.id; onTap() }
                }
            }
            .frame(width: size.width, height: size.height)
            .dropDestination(for: String.self) { payloads, _ in
                guard let s = payloads.first, let (id, src) = DragPayload.decode(s) else { return false }
                return onDrop(id, src)
            }
            .onTapGesture { if let sel = selection, item == nil { if onDrop(sel, "selected") { selection = nil } } }
        }
    }
}

/// Details for an item: stats, description, examine.
struct ItemDetail: View {
    let item: ItemInstance
    let content: ContentDatabase
    var body: some View {
        let def = content.items[item.defId]
        VStack(alignment: .leading, spacing: 6) {
            Text(def?.name ?? item.defId).font(Theme.mono(15, .bold)).foregroundStyle(Theme.rarity(def?.rarity ?? .common))
            Text(def?.description ?? "").font(Theme.mono(11)).foregroundStyle(Theme.dim)
            HStack(spacing: 14) {
                Text(String(format: "%.2f kg", item.weight(content))); Text(Theme.credits(item.value(content)))
                if let d = def { Text("\(d.width)×\(d.height)") }
                if item.foundInRaid { Text("FOUND IN RAID").foregroundStyle(Theme.good) }
            }
            .font(Theme.mono(11)).foregroundStyle(Theme.text)
            if let w = content.weapons.values.first(where: { $0.itemId == item.defId }), let b = Gunsmith.build(item, content: content) {
                Text("\(w.caliber) · \(Int(b.def.fireRateRPM)) RPM · MV \(Int(b.def.muzzleVelocity)) m/s · \(b.def.fireModes.map(\.rawValue).joined(separator: "/"))").font(Theme.mono(11))
                StatBar(label: "Ergonomics", value: b.def.ergonomics, max: 100)
                StatBar(label: "Recoil (V)", value: b.def.recoilVertical, max: 700)
                StatBar(label: "Accuracy MOA", value: b.def.accuracyMOA, max: 12)
            }
            if let a = content.ammo.values.first(where: { $0.itemId == item.defId }) {
                Text("Damage \(Int(a.damage)) · Armor dmg \(Int(a.armorDamage)) · Pen \(a.penetration) · Frag \(Int(a.fragmentationChance * 100))%\(a.tracer ? " · Tracer" : "")").font(Theme.mono(11))
            }
            if let a = content.armor.values.first(where: { $0.itemId == item.defId }) {
                Text("Class \(a.armorClass) · \(a.material.rawValue) · \(a.zones.map(\.rawValue).joined(separator: ", ")) · \(Int(item.durability ?? a.maxDurability))/\(Int(a.maxDurability))").font(Theme.mono(11))
            }
            if let m = content.meds.values.first(where: { $0.itemId == item.defId }) {
                Text("Cures: \(m.cures.map(\.rawValue).joined(separator: ", "))\(m.hpPool > 0 ? " · HP \(Int(item.med?.hpLeft ?? m.hpPool))" : "")\(m.restoresDestroyed ? " · Restores destroyed limbs" : "")").font(Theme.mono(11))
            }
        }
        .foregroundStyle(Theme.text)
    }
}
