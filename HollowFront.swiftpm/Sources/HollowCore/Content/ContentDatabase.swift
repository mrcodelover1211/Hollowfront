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
    public mutating func setArmorForTesting(_ list: [ArmorDefinition]) { for a in list { armor[a.id] = a } }
}
