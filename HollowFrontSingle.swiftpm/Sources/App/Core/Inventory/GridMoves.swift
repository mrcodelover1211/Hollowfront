/// Identifies a grid the UI can drag items between.
public enum GridRef: Hashable, Sendable {
    case stash, pockets, slot(EquipmentSlot), container(Int)
}

extension PlayerInventory {
    public func grid(_ r: GridRef) -> ItemGrid? {
        switch r {
        case .pockets: return pockets
        case let .slot(s): return equipment[s]?.grid
        default: return nil
        }
    }
    public mutating func setGrid(_ r: GridRef, _ g: ItemGrid) {
        switch r {
        case .pockets: pockets = g
        case let .slot(s): equipment[s]?.grid = g
        default: break
        }
    }
}

public enum GridMoves {
    /// Move between two grids held in a closure-accessible store. Returns true on success; on failure nothing changes.
    public static func move(_ itemId: String, from: inout ItemGrid, to: inout ItemGrid, x: Int, y: Int, rotated: Bool, content: ContentDatabase) -> Bool {
        guard let item = from.find(itemId) else { return false }
        // Merge onto a matching stack under the drop point.
        if let target = to.items.first(where: { $0.item.defId == item.defId && $0.item.id != item.id && $0.x == x && $0.y == y }),
           let maxStack = content.items[item.defId]?.maxStack, maxStack > 1, target.item.count < maxStack {
            let n = min(maxStack - target.item.count, item.count)
            to.modify(target.item.id) { $0.count += n }
            if n == item.count { from.remove(itemId) } else { from.modify(itemId) { $0.count -= n } }
            return true
        }
        let original = from.placement(of: itemId)
        from.remove(itemId)
        if to.place(item, x: x, y: y, rotated: rotated, content) { return true }
        if let o = original { from.place(o.item, x: o.x, y: o.y, rotated: o.rotated, content) }
        return false
    }

    /// Same-grid move (reposition / rotate).
    public static func reposition(_ itemId: String, in g: inout ItemGrid, x: Int, y: Int, rotated: Bool, content: ContentDatabase) -> Bool {
        guard let item = g.find(itemId) else { return false }
        return g.place(item, x: x, y: y, rotated: rotated, content)
    }
}

extension Profile {
    public func grid(_ r: GridRef) -> ItemGrid? { r == .stash ? stash : loadout.grid(r) }

    public mutating func moveItem(_ itemId: String, from: GridRef, to: GridRef, x: Int, y: Int, rotated: Bool, content: ContentDatabase) -> Bool {
        guard var src = grid(from), grid(to) != nil else { return false }
        if from == to {
            guard GridMoves.reposition(itemId, in: &src, x: x, y: y, rotated: rotated, content: content) else { return false }
            set(from, src); return true
        }
        // Can't put a container inside itself.
        if case let .slot(s) = to, loadout.equipment[s]?.id == itemId { return false }
        var dst = grid(to)!
        guard GridMoves.move(itemId, from: &src, to: &dst, x: x, y: y, rotated: rotated, content: content) else { return false }
        set(from, src); set(to, dst); return true
    }

    private mutating func set(_ r: GridRef, _ g: ItemGrid) { if r == .stash { stash = g } else { loadout.setGrid(r, g) } }
}

extension RaidSession {
    public func grid(_ r: GridRef) -> ItemGrid? {
        if case let .container(id) = r { return container(id)?.grid }
        return inventory.grid(r)
    }

    public mutating func moveItem(_ itemId: String, from: GridRef, to: GridRef, x: Int, y: Int, rotated: Bool) -> Bool {
        guard var src = grid(from), var dst = grid(to) else { return false }
        if from == to {
            guard GridMoves.reposition(itemId, in: &src, x: x, y: y, rotated: rotated, content: content) else { return false }
            setGrid(from, src); return true
        }
        guard GridMoves.move(itemId, from: &src, to: &dst, x: x, y: y, rotated: rotated, content: content) else { return false }
        setGrid(from, src); setGrid(to, dst)
        return true
    }
}

extension RaidSession {
    mutating func setGrid(_ r: GridRef, _ g: ItemGrid) {
        if case let .container(id) = r { setContainerGrid(id, g) } else { inventory.setGrid(r, g) }
    }
}
