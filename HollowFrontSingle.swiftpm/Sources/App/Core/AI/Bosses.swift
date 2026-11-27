/// Boss archetypes with unique behaviour knobs, loaded from bosses.json.
public struct BossDefinition: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var faction: Faction
    public var weapon: String?
    public var armorClass: Int
    public var health: Double             // multiplier on base HP
    public var guards: Int
    public var guardKind: Actor.Kind
    public var behaviour: String          // "anchor" (holds area), "hunter" (roams with party), "commander" (directs squad)
    public var loot: [String]             // guaranteed item ids
    public var spawnChance: Double
    public var bark: String?
}
