import Foundation

/// Errors are collected rather than thrown so a bad file never stops the game from booting.
public struct ContentIssue: Sendable, Equatable, CustomStringConvertible {
    public var file: String
    public var message: String
    public var description: String { "\(file): \(message)" }
}

/// Envelope used by every content JSON file: `{ "version": 1, "entries": [ ... ] }`.
public struct ContentFile<T: Codable & Sendable>: Codable, Sendable {
    public var version: Int
    public var entries: [T]
}

/// All static game data, keyed by id. Missing lookups return nil — callers must fall back safely.
public struct ContentDatabase: Sendable {
    public private(set) var items: [String: ItemDefinition] = [:]
    public private(set) var weapons: [String: WeaponDefinition] = [:]
    public private(set) var ammo: [String: AmmoDefinition] = [:]
    public private(set) var armor: [String: ArmorDefinition] = [:]
    public private(set) var meds: [String: MedDefinition] = [:]
    public private(set) var attachments: [String: AttachmentDefinition] = [:]
    public private(set) var grenades: [String: GrenadeDefinition] = [:]
    public private(set) var traders: [String: TraderDefinition] = [:]
    public private(set) var quests: [String: QuestDefinition] = [:]
    public private(set) var lootTables: [String: LootTable] = [:]
    public private(set) var facilities: [String: FacilityDefinition] = [:]
    public private(set) var recipes: [String: RecipeDefinition] = [:]
    public private(set) var maps: [String: MapDefinition] = [:]
    public private(set) var cutscenes: [String: CutsceneDefinition] = [:]
    public private(set) var bosses: [String: BossDefinition] = [:]
    public private(set) var assets: AssetManifest = AssetManifest(version: 1, entries: [])
    public private(set) var issues: [ContentIssue] = []

    public init() {}

    /// `loader` returns raw bytes for a file name (e.g. "items.json"), or nil if missing.
    public static func load(_ loader: (String) -> Data?) -> ContentDatabase {
        var db = ContentDatabase()
        db.items = db.decodeTable("items.json", loader, ItemDefinition.self)
        db.weapons = db.decodeTable("weapons.json", loader, WeaponDefinition.self)
        db.ammo = db.decodeTable("ammo.json", loader, AmmoDefinition.self)
        db.armor = db.decodeTable("armor.json", loader, ArmorDefinition.self)
        db.meds = db.decodeTable("meds.json", loader, MedDefinition.self)
        db.attachments = db.decodeTable("attachments.json", loader, AttachmentDefinition.self)
        db.grenades = db.decodeTable("grenades.json", loader, GrenadeDefinition.self)
        db.traders = db.decodeTable("traders.json", loader, TraderDefinition.self)
        db.quests = db.decodeTable("quests.json", loader, QuestDefinition.self)
        db.lootTables = db.decodeTable("loot.json", loader, LootTable.self)
        db.facilities = db.decodeTable("hideout.json", loader, FacilityDefinition.self)
        db.recipes = db.decodeTable("recipes.json", loader, RecipeDefinition.self)
        db.bosses = db.decodeTable("bosses.json", loader, BossDefinition.self)
        // Maps and cutscenes are one file each so they stay readable.
        for id in ["kessel", "harbor", "ridgeline", "station9", "ironvault", "halden"] {
            let file = "map_\(id).json"
            guard let data = loader(file) else { db.issues.append(ContentIssue(file: file, message: "missing")); continue }
            do { let m = try JSONDecoder().decode(MapDefinition.self, from: data); db.maps[m.id] = m }
            catch { db.issues.append(ContentIssue(file: file, message: "decode failed: \(error)")) }
        }
        for id in CutsceneDefinition.allIds {
            let file = "cut_\(id).json"
            guard let data = loader(file) else { db.issues.append(ContentIssue(file: file, message: "missing")); continue }
            do { let c = try JSONDecoder().decode(CutsceneDefinition.self, from: data); db.cutscenes[c.id] = c }
            catch { db.issues.append(ContentIssue(file: file, message: "decode failed: \(error)")) }
        }
        if let data = loader("assets.json") {
            do { db.assets = try JSONDecoder().decode(AssetManifest.self, from: data) }
            catch { db.issues.append(ContentIssue(file: "assets.json", message: "\(error)")) }
        } else { db.issues.append(ContentIssue(file: "assets.json", message: "missing")) }
        db.validate()
        return db
    }

    private mutating func decodeTable<T: Codable & Sendable & Identifiable>(
        _ file: String, _ loader: (String) -> Data?, _ type: T.Type) -> [String: T] where T.ID == String {
        guard let data = loader(file) else { issues.append(ContentIssue(file: file, message: "missing")); return [:] }
        do {
            let parsed = try JSONDecoder().decode(ContentFile<T>.self, from: data)
            var out: [String: T] = [:]
            for e in parsed.entries {
                if out[e.id] != nil { issues.append(ContentIssue(file: file, message: "duplicate id \(e.id)")) }
                out[e.id] = e
            }
            return out
        } catch {
            issues.append(ContentIssue(file: file, message: "decode failed: \(error)"))
            return [:]
        }
    }

    /// Cross-reference checks (weapon → item, ammo caliber, etc.).
    private mutating func validate() {
        for w in weapons.values where items[w.itemId] == nil {
            issues.append(ContentIssue(file: "weapons.json", message: "\(w.id) references unknown item \(w.itemId)"))
        }
        for a in ammo.values where items[a.itemId] == nil {
            issues.append(ContentIssue(file: "ammo.json", message: "\(a.id) references unknown item \(a.itemId)"))
        }
        for a in armor.values where !(1...6).contains(a.armorClass) {
            issues.append(ContentIssue(file: "armor.json", message: "\(a.id) armorClass out of 1...6"))
        }
        for q in quests.values {
            if traders[q.trader] == nil { issues.append(ContentIssue(file: "quests.json", message: "\(q.id) unknown trader \(q.trader)")) }
            for r in q.requires ?? [] where quests[r] == nil { issues.append(ContentIssue(file: "quests.json", message: "\(q.id) requires unknown \(r)")) }
            for it in q.rewards.items ?? [] where items[it.itemId] == nil { issues.append(ContentIssue(file: "quests.json", message: "\(q.id) rewards unknown item \(it.itemId)")) }
            for o in q.objectives where (o.kind == .handIn || o.kind == .findInRaid) && items[o.target ?? ""] == nil {
                issues.append(ContentIssue(file: "quests.json", message: "\(q.id) objective needs unknown item \(o.target ?? "nil")"))
            }
        }
        for t in traders.values { for o in t.stock where items[o.itemId] == nil { issues.append(ContentIssue(file: "traders.json", message: "\(t.id) sells unknown \(o.itemId)")) } }
        for l in lootTables.values { for e in l.entries where items[e.itemId] == nil { issues.append(ContentIssue(file: "loot.json", message: "\(l.id) unknown item \(e.itemId)")) } }
        for r in recipes.values where items[r.output] == nil { issues.append(ContentIssue(file: "recipes.json", message: "\(r.id) unknown output \(r.output)")) }
        for a in attachments.values where items[a.itemId] == nil { issues.append(ContentIssue(file: "attachments.json", message: "\(a.id) unknown item")) }
        for m in maps.values {
            for lp in m.lootPoints ?? [] where lootTables[lp.table] == nil { issues.append(ContentIssue(file: "map_\(m.id).json", message: "unknown loot table \(lp.table)")); break }
            if m.spawns.isEmpty { issues.append(ContentIssue(file: "map_\(m.id).json", message: "no spawns")) }
            for s in m.aiSpawns ?? [] where s.boss != nil && bosses[s.boss!] == nil { issues.append(ContentIssue(file: "map_\(m.id).json", message: "unknown boss \(s.boss!)")) }
        }
        let calibers = Set(ammo.values.map(\.caliber))
        for w in weapons.values where !calibers.contains(w.caliber) {
            issues.append(ContentIssue(file: "weapons.json", message: "\(w.id) has no ammo for caliber \(w.caliber)"))
        }
    }
}

extension ContentDatabase {
    /// Test/tooling hooks to build a database in code.
    public mutating func setAmmoForTesting(_ list: [AmmoDefinition]) { for a in list { ammo[a.id] = a } }
    public mutating func setItemsForTesting(_ list: [ItemDefinition]) { for a in list { items[a.id] = a } }
    public mutating func setWeaponsForTesting(_ list: [WeaponDefinition]) { for a in list { weapons[a.id] = a } }
    public mutating func setMedsForTesting(_ list: [MedDefinition]) { for a in list { meds[a.id] = a } }
    public mutating func setAttachmentsForTesting(_ list: [AttachmentDefinition]) { for a in list { attachments[a.id] = a } }
    public mutating func setArmorForTesting(_ list: [ArmorDefinition]) { for a in list { armor[a.id] = a } }
}
