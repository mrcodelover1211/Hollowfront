public struct AttachmentDefinition: Codable, Sendable, Identifiable, Equatable {
    public struct Mods: Codable, Sendable, Equatable {
        public var recoil: Double?          // fraction, −0.12 = −12 % (both axes)
        public var ergonomics: Double?
        public var accuracy: Double?        // fraction on MOA, −0.1 = 10 % tighter
        public var velocity: Double?        // fraction on muzzle velocity
        public var magazineCapacity: Int?   // magazines
        public var zoom: Double?            // optics (ADS FOV divisor)
        public var suppressor: Bool?
        public var nightVision: Bool?
        public var thermal: Bool?
        public var light: Bool?
        public var laser: Bool?
    }
    public var id: String
    public var itemId: String
    public var name: String
    public var slot: String
    public var fits: [String]              // mount families or weapon ids; "picatinny" for rail parts
    public var provides: [String]?         // slots this part adds (e.g. handguard → foregrip, tactical)
    public var conflicts: [String]?        // attachment ids or slot names that can't coexist
    public var mods: Mods
    public var weightKg: Double
}

public struct WeaponBuild: Sendable, Equatable {
    public var def: WeaponDefinition
    public var zoom: Double
    public var suppressed: Bool
    public var nightVision: Bool
    public var thermal: Bool
    public var light: Bool
    public var laser: Bool
    public var weightKg: Double
}

public enum GunsmithError: Error, Equatable { case noSuchSlot(String), doesNotFit, conflict(String), unknownAttachment }

public enum Gunsmith {
    public static let defaultSlots = ["muzzle", "barrel", "handguard", "stock", "pistolGrip", "magazine", "optic"]

    /// Attachments installed on a weapon item, by slot.
    public static func installed(_ weapon: ItemInstance, content: ContentDatabase) -> [String: AttachmentDefinition] {
        var out: [String: AttachmentDefinition] = [:]
        for (slot, inst) in weapon.attachments ?? [:] {
            if let a = content.attachments.values.first(where: { $0.itemId == inst.defId }) { out[slot] = a }
        }
        return out
    }

    /// Slots currently available: base slots + slots provided by installed parts.
    public static func availableSlots(_ w: WeaponDefinition, installed: [String: AttachmentDefinition]) -> [String] {
        var s = w.slots ?? defaultSlots
        for a in installed.values { for p in a.provides ?? [] where !s.contains(p) { s.append(p) } }
        return s
    }

    public static func fits(_ a: AttachmentDefinition, _ w: WeaponDefinition) -> Bool {
        a.fits.contains(w.id) || a.fits.contains(w.mount ?? "-") || a.fits.contains("universal")
            || (a.fits.contains("picatinny") && (w.mount == "ar15" || w.mount == "scar" || w.mount == "picatinny"))
    }

    public static func canAttach(_ a: AttachmentDefinition, to w: WeaponDefinition, installed: [String: AttachmentDefinition]) -> Result<Void, GunsmithError> {
        guard availableSlots(w, installed: installed).contains(a.slot) else { return .failure(.noSuchSlot(a.slot)) }
        // Rail-mounted parts (optic/tactical/foregrip) fit if the slot is provided by a rail handguard.
        let providedByPart = installed.values.contains { ($0.provides ?? []).contains(a.slot) }
        guard fits(a, w) || (providedByPart && a.fits.contains("picatinny")) else { return .failure(.doesNotFit) }
        for other in installed.values where other.slot != a.slot {
            if (a.conflicts ?? []).contains(other.id) || (a.conflicts ?? []).contains(other.slot) { return .failure(.conflict(other.name)) }
            if (other.conflicts ?? []).contains(a.id) || (other.conflicts ?? []).contains(a.slot) { return .failure(.conflict(other.name)) }
        }
        return .success(())
    }

    /// Attach (replacing whatever was in the slot). Children whose slot disappeared are returned as loose items.
    public static func attach(_ attachmentItem: ItemInstance, to weapon: inout ItemInstance, content: ContentDatabase) throws -> [ItemInstance] {
        guard let a = content.attachments.values.first(where: { $0.itemId == attachmentItem.defId }),
              let w = content.weapons.values.first(where: { $0.itemId == weapon.defId }) else { throw GunsmithError.unknownAttachment }
        var inst = installed(weapon, content: content)
        inst[a.slot] = nil
        if case let .failure(e) = canAttach(a, to: w, installed: inst) { throw e }
        var removed: [ItemInstance] = []
        if let old = weapon.attachments?[a.slot] { removed.append(old) }
        weapon.attachments = weapon.attachments ?? [:]
        weapon.attachments?[a.slot] = attachmentItem
        removed += prune(&weapon, content: content)
        return removed
    }

    public static func detach(slot: String, from weapon: inout ItemInstance, content: ContentDatabase) -> [ItemInstance] {
        guard let part = weapon.attachments?.removeValue(forKey: slot) else { return [] }
        return [part] + prune(&weapon, content: content)
    }

    /// Remove parts whose slot is no longer available (e.g. foregrip after removing the rail handguard).
    static func prune(_ weapon: inout ItemInstance, content: ContentDatabase) -> [ItemInstance] {
        guard let w = content.weapons.values.first(where: { $0.itemId == weapon.defId }) else { return [] }
        var removed: [ItemInstance] = []
        var changed = true
        while changed {
            changed = false
            let inst = installed(weapon, content: content)
            let slots = availableSlots(w, installed: inst)
            for (slot, part) in weapon.attachments ?? [:] where !slots.contains(slot) {
                weapon.attachments?[slot] = nil; removed.append(part); changed = true
            }
        }
        return removed
    }

    /// Effective stats for a configured weapon item.
    public static func build(_ weapon: ItemInstance, content: ContentDatabase) -> WeaponBuild? {
        guard let base = content.weapons.values.first(where: { $0.itemId == weapon.defId }) else { return nil }
        return build(base, attachments: Array(installed(weapon, content: content).values), baseWeight: content.items[base.itemId]?.weightKg ?? 3)
    }

    public static func build(_ base: WeaponDefinition, attachments: [AttachmentDefinition], baseWeight: Double = 3) -> WeaponBuild {
        var d = base
        var recoil = 0.0, acc = 0.0, vel = 0.0, zoom = 1.0, w = baseWeight
        var b = WeaponBuild(def: d, zoom: 1, suppressed: base.suppressed ?? false, nightVision: false, thermal: false, light: false, laser: false, weightKg: w)
        for a in attachments {
            recoil += a.mods.recoil ?? 0; acc += a.mods.accuracy ?? 0; vel += a.mods.velocity ?? 0
            d.ergonomics += a.mods.ergonomics ?? 0
            if let m = a.mods.magazineCapacity { d.magazineCapacity = m }
            if let z = a.mods.zoom { zoom = max(zoom, z) }
            if a.mods.suppressor == true { b.suppressed = true }
            if a.mods.nightVision == true { b.nightVision = true }
            if a.mods.thermal == true { b.thermal = true }
            if a.mods.light == true { b.light = true }
            if a.mods.laser == true { b.laser = true }
            w += a.weightKg
        }
        d.recoilVertical *= max(0.3, 1 + recoil)
        d.recoilHorizontal *= max(0.3, 1 + recoil)
        d.accuracyMOA *= max(0.3, 1 + acc)
        d.muzzleVelocity *= max(0.5, 1 + vel)
        d.ergonomics = clamp(d.ergonomics, 1, 100)
        b.def = d; b.zoom = zoom; b.weightKg = w
        return b
    }

    /// Attachment items in a preset that the stash doesn't contain (for "buy all missing parts").
    public static func missingParts(preset: ItemInstance, stash: ItemGrid) -> [String] {
        var need: [String: Int] = [:]
        for a in preset.attachments?.values.map({ $0 }) ?? [] { need[a.defId, default: 0] += 1 }
        return need.flatMap { id, n in Array(repeating: id, count: max(0, n - stash.count(of: id))) }.sorted()
    }
}
