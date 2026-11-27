import Foundation

/// A lootable container in the raid (map loot point or a body).
public struct RaidContainer: Sendable {
    public var id: Int
    public var pos: Vec3
    public var kind: String
    public var name: String
    public var grid: ItemGrid
    public var locked: String?
    public var opened = false
    public var revealed = 0                 // items revealed by searching
    var _progress = 0.0
    public var isBody: Bool
}

public struct RaidConfig: Sendable {
    public var mapId: String
    public var mode: RaidMode
    public var timeOfDay: TimeOfDay
    public var weather: Weather
    public var seed: UInt64
    public var spawnIndex: Int?
    public var operatorCount: Int?
    public var difficulty: Double
    public init(mapId: String, mode: RaidMode = .standard, timeOfDay: TimeOfDay = .day, weather: Weather = .clear, seed: UInt64 = 1,
                spawnIndex: Int? = nil, operatorCount: Int? = nil, difficulty: Double = 1) {
        self.mapId = mapId; self.mode = mode; self.timeOfDay = timeOfDay; self.weather = weather; self.seed = seed
        self.spawnIndex = spawnIndex; self.operatorCount = operatorCount; self.difficulty = difficulty
    }
}

/// Player input for one raid frame (already merged from touch / controller / keyboard).
public struct RaidInput: Sendable {
    public var move: MovementInput
    public var trigger: Bool
    public var ads: Bool
    public var lean: Double                 // −1 left … +1 right
    public var flashlight: Bool
    public init(move: MovementInput = MovementInput(), trigger: Bool = false, ads: Bool = false, lean: Double = 0, flashlight: Bool = false) {
        self.move = move; self.trigger = trigger; self.ads = ads; self.lean = lean; self.flashlight = flashlight
    }
}

public enum RaidNotice: Sendable, Equatable {
    case message(String)
    case hitMarker(HitOutcome, kill: Bool)
    case playerHit(BodyPart, Double)
    case explosion(Vec3, GrenadeDefinition.Kind)
    case blinded(Double)
    case extracted(String)
    case died
    case questProgress(String)
    case sound(String, Vec3)
}

/// Complete raid orchestration in pure Swift: world, AI, grenades, loot, extraction, quests, results.
public struct RaidSession: Sendable {
    public let content: ContentDatabase
    public let config: RaidConfig
    public let map: MapDefinition
    public var world: CombatWorld
    public var ai = AISystem()
    public var grenades = GrenadeSystem()
    public var state: RaidState
    public var player = PlayerMovement()
    public var inventory: PlayerInventory
    public private(set) var containers: [RaidContainer] = []
    public private(set) var blocks: [MapBlock]
    public var notices: [RaidNotice] = []
    public var questEvents: [QuestEvent] = []
    public private(set) var activeSlot: EquipmentSlot = .primary
    public private(set) var weapons: [EquipmentSlot: WeaponState] = [:]
    public private(set) var builds: [EquipmentSlot: WeaponBuild] = [:]
    public private(set) var time: Double = 0
    public private(set) var blindTime: Double = 0
    public private(set) var medUse: (itemId: String, part: BodyPart, remaining: Double)?
    public private(set) var visitedMarkers: Set<String> = []
    public var creditsSpent = 0
    public var creditsAvailable: Int
    public var skills: SkillsState
    public var ads = false
    public var lean = 0.0
    public var flashlight = false
    public private(set) var bossIds: [Int: String] = [:]
    public private(set) var killLog: [(Actor.Kind, String?)] = []
    public private(set) var damageDealt = 0.0
    public private(set) var healed = 0.0
    public private(set) var footstepTimer = 0.0
    private var damagedThisFrame = false
    private let questMarkers: [(id: String, pos: Vec3, radius: Double)]
    public var gasExposure = 0.0

    public init(content: ContentDatabase, config: RaidConfig, inventory: PlayerInventory, credits: Int = 0, skills: SkillsState = SkillsState(),
                questMarkers: [(id: String, pos: Vec3, radius: Double)] = []) {
        self.content = content; self.config = config
        self.map = content.maps[config.mapId] ?? Self.fallbackMap
        self.inventory = inventory; self.creditsAvailable = credits; self.skills = skills
        self.questMarkers = questMarkers
        var rng = SeededRNG(seed: config.seed)
        let spawn = map.spawns.isEmpty ? SpawnPoint(pos: .zero, side: "south", yaw: 0)
            : map.spawns[(config.spawnIndex ?? rng.int(0...(map.spawns.count - 1))) % map.spawns.count]
        state = RaidState(map: map, mode: config.mode, timeOfDay: config.timeOfDay, weather: config.weather, spawnSide: spawn.side, rng: &rng)
        blocks = map.allBlocks()
        world = CombatWorld(content: content, seed: config.seed &+ 99)
        world.colliders = blocks.colliders
        world.spawn(.player, faction: .player, name: "Ghostline", at: spawn.pos, id: CombatWorld.playerId)
        player.bounds = max(map.size.x, map.size.y) / 2 - 1
        player.place(at: spawn.pos, yaw: spawn.yaw ?? 0)
        world.update(CombatWorld.playerId) { [inventory] a in
            a.armor = Self.armorPiece(inventory.equipment[.armor], content)
            a.helmet = Self.armorPiece(inventory.equipment[.helmet], content)
        }
        setupWeapons()
        setupLoot(rng: &rng)
        spawnAI(rng: &rng)
        if map.id == Self.fallbackMap.id {
            // Shooting range: training dummies, some armored.
            for (i, p) in TestArena.dummyPositions.enumerated() {
                let id = world.spawn(.dummy, faction: .neutral, name: "Dummy \(i + 1)", at: p)
                if i % 2 == 1, let vest = content.armor["armor.vest_aramid3"] { world.update(id) { $0.armor = ArmorPiece(def: vest) } }
            }
        }
    }

    public static let rangeMapId = "map.fallback"


    static let fallbackMap = MapDefinition(id: "map.fallback", name: "Fallback", description: "", size: Vec2(200, 200), raidMinutes: 20,
        groundTexture: nil, groundColor: nil, fogColor: nil, blocks: TestArena.blocks(), buildings: nil, zones: nil,
        spawns: [SpawnPoint(pos: Vec3(0, 0, 6), side: "south", yaw: 0)],
        extracts: [ExtractDefinition(id: "ext.fb", name: "Exit", kind: .alwaysOpen, pos: Vec3(0, 0, 35), radius: 4)],
        lootPoints: nil, aiSpawns: nil, routes: nil, switches: nil)

    static func armorPiece(_ item: ItemInstance?, _ content: ContentDatabase) -> ArmorPiece? {
        guard let item, let def = content.armor.values.first(where: { $0.itemId == item.defId }) else { return nil }
        return ArmorPiece(def: def, durability: item.durability)
    }

    // MARK: setup
    private mutating func setupWeapons() {
        for slot in [EquipmentSlot.primary, .primary2, .secondary] {
            guard let item = inventory.equipment[slot], let build = Gunsmith.build(item, content: content) else { continue }
            var mag = item.magazine ?? Magazine(capacity: build.def.magazineCapacity)
            if mag.capacity != build.def.magazineCapacity { var m = Magazine(capacity: build.def.magazineCapacity); for r in mag.rounds.prefix(build.def.magazineCapacity) { m.load(r, count: 1) }; mag = m }
            if item.magazine == nil { fillFromInventory(&mag, caliber: build.def.caliber) }
            var ws = WeaponState(def: build.def, magazine: mag, seed: UInt64(slot.hashValue & 0xffff) | 1)
            if build.def.fireModes.contains(.auto) { ws.fireMode = .auto }
            weapons[slot] = ws; builds[slot] = build
        }
        activeSlot = weapons[.primary] != nil ? .primary : weapons[.secondary] != nil ? .secondary : .primary2
    }

    private mutating func setupLoot(rng: inout SeededRNG) {
        for (i, lp) in (map.lootPoints ?? []).enumerated() {
            let (w, h) = ContainerKind.grid(for: lp.container)
            containers.append(RaidContainer(id: i, pos: lp.pos, kind: lp.container, name: lp.container.replacingOccurrences(of: "_", with: " ").capitalized,
                                            grid: ItemGrid(width: w, height: h), locked: lp.locked, isBody: false))
        }
    }

    private func zoneQuality(_ p: Vec3) -> Double {
        (map.zones ?? []).contains { $0.hot == true && ($0.center - p).horizontalLength < $0.radius } ? 1.3 : 1
    }

    private mutating func spawnAI(rng: inout SeededRNG) {
        guard config.mode != .training || !(map.aiSpawns ?? []).isEmpty else { return }
        var squadId = 1
        var operatorsLeft = config.operatorCount ?? rng.int(4...8)
        let extractsPos = map.extracts.map(\.pos)
        for sp in map.aiSpawns ?? [] {
            var kind = sp.kind
            var count = sp.count ?? 1
            if config.mode == .blackout && kind == .raider { kind = .directorate }
            if config.mode == .lockdown || config.mode == .blackout { count += kind == .boss ? 0 : 1 }
            if kind == .rivalOperator { count = min(count, operatorsLeft); operatorsLeft -= count }
            if kind == .boss {
                guard let bid = sp.boss, let boss = content.bosses[bid], rng.chance(config.mode == .standard ? boss.spawnChance : 1) else { continue }
                let squad = squadId; squadId += 1
                let id = spawnOne(.boss, faction: boss.faction, name: boss.name, at: sp.pos, squad: squad, role: 0, route: sp.route, weapon: boss.weapon, rng: &rng)
                bossIds[id] = bid
                world.update(id) { a in
                    for p in BodyPart.allCases { if var s = a.health.parts[p] { s.maxHP *= boss.health; s.hp = s.maxHP; a.health.parts[p] = s } }
                    if let armor = content.armor.values.filter({ $0.armorClass == boss.armorClass && !$0.zones.contains(.head) }).sorted(by: { $0.id < $1.id }).first { a.armor = ArmorPiece(def: armor) }
                }
                ai.modify(id) { ag in
                    ag.inventory += boss.loot.filter { content.items[$0] != nil }.map { ItemInstance.make($0, content: content, foundInRaid: true) }
                    if boss.behaviour == "anchor" || boss.behaviour == "commander" { ag.state = .guard_ }
                }
                for g in 0..<boss.guards {
                    let off = Vec3(Double(g % 2 == 0 ? 3 : -3) * Double(g / 2 + 1), 0, Double(g) * 1.5)
                    _ = spawnOne(boss.guardKind, faction: boss.faction, name: "\(boss.name)'s guard", at: sp.pos + off, squad: squad, role: g + 1,
                                 route: boss.behaviour == "hunter" ? sp.route : nil, weapon: nil, rng: &rng, guardState: boss.behaviour != "hunter")
                }
                continue
            }
            let squad: Int? = (kind == .directorate || (kind == .rivalOperator && count > 1)) ? { defer { squadId += 1 }; return squadId }() : nil
            for n in 0..<count {
                let p = sp.pos + Vec3(rng.range(-6...6), 0, rng.range(-6...6))
                let faction: Faction = kind == .directorate ? .directorate : kind == .rivalOperator ? .operatorAI : .raider
                let id = spawnOne(kind, faction: faction, name: Self.name(for: kind, rng: &rng), at: p, squad: squad, role: n, route: sp.route, weapon: nil, rng: &rng)
                if kind == .rivalOperator, !extractsPos.isEmpty {
                    ai.modify(id) { $0.extractPoint = extractsPos[rng.int(0...(extractsPos.count - 1))] }
                }
            }
        }
    }

    private mutating func spawnOne(_ kind: Actor.Kind, faction: Faction, name: String, at p: Vec3, squad: Int?, role: Int, route: String?,
                                   weapon: String?, rng: inout SeededRNG, guardState: Bool = false) -> Int {
        var pos = p
        // Never spawn inside geometry.
        var tries = 0
        while AISystem.blocked(pos, world.colliders) && tries < 12 { pos = p + Vec3(rng.range(-8...8), 0, rng.range(-8...8)); tries += 1 }
        pos.y = AISystem.ground(at: pos, world.colliders, current: 50)
        if pos.y > 4 { pos.y = 0 }
        let id = world.spawn(kind, faction: faction, name: name, at: pos)
        var r = AILoadouts.make(kind: kind, actorId: id, home: pos, content: content, rng: &rng, weaponOverride: weapon)
        r.agent.squad = squad; r.agent.squadRole = role
        if let route, let pts = map.routes?[route] { r.agent.route = pts; r.agent.routeIndex = rng.int(0...max(0, pts.count - 1)) }
        if guardState { r.agent.state = .guard_ }
        if config.mode == .blackout || config.mode == .lockdown { r.agent.profile.reaction *= 0.8 }
        world.update(id) { a in a.armor = r.armor; a.helmet = r.helmet; a.yaw = rng.range(-3...3) }
        ai.add(r.agent)
        return id
    }

    static func name(for kind: Actor.Kind, rng: inout SeededRNG) -> String {
        let first = ["Yuri", "Petr", "Anton", "Lev", "Oskar", "Danil", "Matis", "Ivo", "Kostya", "Emil", "Radek", "Taras"]
        let call = ["Fox", "Hatchet", "Saint", "Vulture", "Moth", "Grizzly", "Echo", "Rust", "Patch", "Cinder", "Halo", "Viper"]
        switch kind {
        case .rivalOperator: return call[rng.int(0...(call.count - 1))]
        case .directorate: return "Directorate \(["Pvt.", "Cpl.", "Sgt."][rng.int(0...2)]) \(first[rng.int(0...(first.count - 1))])"
        default: return "Raider \(first[rng.int(0...(first.count - 1))])"
        }
    }

    // MARK: helpers
    public var activeWeapon: WeaponState? { weapons[activeSlot] }
    public var activeBuild: WeaponBuild? { builds[activeSlot] }
    public var playerActor: Actor? { world.player }
    public var light: Double { flashlight ? max(state.timeOfDay.light, 0.5) : state.timeOfDay.light }
    public var weight: Double { inventory.totalWeight(content) }
    public var encumbrance: Encumbrance { Encumbrance.of(weightKg: weight, strengthLevel: skills.level(.strength)) }

    private func ammoIds(for caliber: String) -> [String] {
        content.ammo.values.filter { $0.caliber == caliber }.map(\.itemId)
    }

    /// Count of carried rounds for a caliber.
    public func carriedAmmo(_ caliber: String) -> Int { ammoIds(for: caliber).reduce(0) { $0 + inventory.count(of: $1) } }

    private mutating func fillFromInventory(_ mag: inout Magazine, caliber: String) {
        // Prefer the highest-penetration ammo the player carries.
        let ids = content.ammo.values.filter { $0.caliber == caliber }.sorted { $0.penetration > $1.penetration }
        for a in ids where !mag.isFull {
            let want = mag.capacity - mag.count
            let got = inventory.take(a.itemId, count: want)
            if got > 0 { mag.load(a.id, count: got) }
        }
    }

    private func ammoItem(for ammoId: String) -> String? { content.ammo[ammoId]?.itemId }

    // MARK: actions
    public mutating func switchWeapon() {
        let order: [EquipmentSlot] = [.primary, .primary2, .secondary]
        guard let i = order.firstIndex(of: activeSlot) else { return }
        for k in 1...3 { let s = order[(i + k) % 3]; if weapons[s] != nil { activeSlot = s; notices.append(.sound("click", player.position)); return } }
    }

    public mutating func toggleFireMode() {
        guard var w = weapons[activeSlot], w.def.fireModes.count > 1, let i = w.def.fireModes.firstIndex(of: w.fireMode) else { return }
        w.fireMode = w.def.fireModes[(i + 1) % w.def.fireModes.count]; weapons[activeSlot] = w
        notices.append(.message(w.fireMode.rawValue.uppercased()))
    }

    /// Reload: leftover rounds from the old magazine go back into the inventory as loose ammo.
    public mutating func reload() {
        guard var w = weapons[activeSlot], !w.isReloading else { return }
        guard carriedAmmo(w.def.caliber) > 0 else { notices.append(.message("No \(w.def.caliber) ammo")); return }
        var fresh = Magazine(capacity: w.def.magazineCapacity)
        // Return old rounds first, then refill (mixed ammo stays in order).
        if let old = w.magazine {
            var counts: [String: Int] = [:]; for r in old.rounds { counts[r, default: 0] += 1 }
            for (aid, n) in counts { if let iid = ammoItem(for: aid) { _ = inventory.quickAdd(ItemInstance.make(iid, count: n, content: content, foundInRaid: false), content) } }
        }
        fillFromInventory(&fresh, caliber: w.def.caliber)
        _ = w.beginReload(with: fresh)
        weapons[activeSlot] = w
        notices.append(.sound("reload", player.position))
    }

    public func magazineEstimate() -> String {
        guard let w = activeWeapon, let m = w.magazine else { return "No magazine" }
        let f = Double(m.count) / Double(m.capacity)
        return m.count == 0 ? "Empty" : f > 0.9 ? "Full" : f > 0.5 ? "More than half" : f > 0.2 ? "Less than half" : "Almost empty"
    }

    /// Start using a med item from the inventory on a body part.
    public mutating func useMed(itemId: String, on part: BodyPart) {
        guard medUse == nil, let item = inventory.allItems.first(where: { $0.id == itemId }),
              let def = content.meds.values.first(where: { $0.itemId == item.defId }) else { return }
        let speed = 1 - 0.02 * Double(skills.level(.medical))
        medUse = (itemId, part, def.useTime * speed)
        notices.append(.message("Using \(content.items[item.defId]?.shortName ?? "med")…"))
    }

    /// Best med for the current worst problem (quick-slot button).
    public mutating func quickHeal() {
        guard let h = playerActor?.health else { return }
        let items = inventory.allItems.filter { it in content.meds.values.contains(where: { m in m.itemId == it.defId }) }
        func find(_ cure: StatusEffect?) -> ItemInstance? {
            items.first { it in
                guard let m = content.meds.values.first(where: { $0.itemId == it.defId }) else { return false }
                return cure.map { m.cures.contains($0) } ?? (m.hpPool > 0)
            }
        }
        let part = BodyPart.allCases.first { h[$0].effects.contains(.heavyBleed) } ?? BodyPart.allCases.first { h[$0].effects.contains(.lightBleed) }
            ?? BodyPart.allCases.first { h[$0].effects.contains(.fracture) } ?? BodyPart.allCases.min { h[$0].hp / h[$0].maxHP < h[$1].hp / h[$1].maxHP } ?? .thorax
        let item = (h[part].effects.contains(.heavyBleed) ? find(.heavyBleed) : nil) ?? (h[part].effects.contains(.lightBleed) ? find(.lightBleed) : nil)
            ?? (h[part].effects.contains(.fracture) ? find(.fracture) : nil) ?? find(nil)
        if let item { useMed(itemId: item.id, on: part) } else { notices.append(.message("No suitable meds")) }
    }

    private mutating func finishMed() {
        guard let use = medUse else { return }
        medUse = nil
        guard var item = inventory.allItems.first(where: { $0.id == use.itemId }),
              let def = content.meds.values.first(where: { $0.itemId == item.defId }) else { return }
        var st = item.med ?? MedState(def: def)
        var health = world.player?.health ?? Health()
        let before = health.total
        do {
            try Medical.apply(def, state: &st, to: use.part, health: &health)
            healed += max(0, health.total - before)
            skills.add(.medical, 8)
            world.update(CombatWorld.playerId) { $0.health = health }
            item.med = st
            _ = inventory.removeAnywhere(item.id)
            if !st.depleted { _ = inventory.quickAdd(item, content, allowPouch: true) }
        } catch {
            notices.append(.message("Nothing to treat"))
        }
    }

    public mutating func throwGrenade(cooked: Double = 0) {
        guard let it = inventory.allItems.first(where: { i in content.grenades.values.contains { $0.itemId == i.defId } }),
              let def = content.grenades.values.first(where: { $0.itemId == it.defId }) else { notices.append(.message("No grenades")); return }
        inventory.take(it.defId, count: 1)
        let eye = player.position + Vec3(0, player.eyeHeight, 0)
        let dir = Vec3(-sin(player.yaw) * cos(player.pitch), sin(player.pitch), -cos(player.yaw) * cos(player.pitch))
        grenades.throwGrenade(def, from: eye + dir * 0.5, toward: eye + dir * 22, thrower: CombatWorld.playerId, cooked: cooked)
    }

    /// The nearest interactable within reach.
    public enum Interactable: Sendable, Equatable { case container(Int), switchOn(String), payExtract(String, Int), door }
    public func nearestInteractable() -> (Interactable, String)? {
        let p = player.position
        var best: (Interactable, String, Double)?
        for c in containers where (c.pos - p).horizontalLength < 2.2 && abs(c.pos.y - p.y) < 2 {
            let d = (c.pos - p).horizontalLength
            let label = c.locked != nil && !c.opened ? "Unlock \(c.name)" : (c.isBody ? "Search \(c.name)" : "Search \(c.name)")
            if d < (best?.2 ?? .infinity) { best = (.container(c.id), label, d) }
        }
        for s in map.switches ?? [] where (s.pos - p).horizontalLength < 2.5 && !state.switches.contains(s.id) {
            best = (.switchOn(s.id), "Turn on \(s.name)", 0)
        }
        for e in state.extracts where (e.kind == .paid || e.kind == .vehicle) && !state.paidExtracts.contains(e.id) && (e.pos - p).horizontalLength < e.radius + 2 {
            best = (.payExtract(e.id, e.cost ?? 0), "Pay \(e.cost ?? 0) VC — \(e.name)", 0)
        }
        return best.map { ($0.0, $0.1) }
    }

    /// Returns the container id if one was opened (UI shows the loot screen).
    @discardableResult
    public mutating func interact() -> Int? {
        guard let (it, _) = nearestInteractable() else { return nil }
        switch it {
        case let .container(id):
            guard let i = containers.firstIndex(where: { $0.id == id }) else { return nil }
            if let key = containers[i].locked, !containers[i].opened {
                guard inventory.count(of: key) > 0 else { notices.append(.message("Locked — needs \(content.items[key]?.name ?? key)")); return nil }
                notices.append(.sound("door", containers[i].pos))
            }
            if !containers[i].opened && !containers[i].isBody {
                containers[i].opened = true
                state.looted.insert(id)
                var rng = world.rng
                if let lp = map.lootPoints?[safe: id], let table = content.lootTables[lp.table] {
                    for item in table.roll(content, rng: &rng, quality: config.mode.lootQuality * zoneQuality(lp.pos)) { containers[i].grid.add(item, content) }
                }
                world.rng = rng
            }
            containers[i].opened = true
            return id
        case let .switchOn(sid):
            state.switches.insert(sid)
            questEvents.append(.switchUsed(map: map.id, id: sid))
            notices.append(.message("Power restored")); notices.append(.sound("door", player.position))
            return nil
        case let .payExtract(eid, cost):
            guard creditsAvailable - creditsSpent >= cost else { notices.append(.message("Not enough VC")); return nil }
            creditsSpent += cost; state.paidExtracts.insert(eid)
            notices.append(.message("Paid. Get to the extraction point."))
            return nil
        case .door: return nil
        }
    }

    public func container(_ id: Int) -> RaidContainer? { containers.first { $0.id == id } }
    mutating func setContainerGrid(_ id: Int, _ g: ItemGrid) {
        if let i = containers.firstIndex(where: { $0.id == id }) { containers[i].grid = g }
    }
    /// Unequip a slot into a grid position (drag from slot onto a grid).
    public mutating func unequip(_ slot: EquipmentSlot, to r: GridRef, x: Int, y: Int, rotated: Bool) -> Bool {
        guard slot != .pouch, let item = inventory.equipment[slot], var g = grid(r) else { return false }
        if case let .slot(s) = r, s == slot { return false }
        guard g.place(item, x: x, y: y, rotated: rotated, content) else { return false }
        inventory.equipment[slot] = nil
        setGrid(r, g)
        refreshWeaponsAfterChange()
        return true
    }
    /// Equip from any grid onto a slot (drag onto slot).
    public mutating func equip(_ itemId: String, fromGrid r: GridRef, slot: EquipmentSlot) -> Bool {
        guard var g = grid(r), let item = g.find(itemId), inventory.equipment[slot] == nil, inventory.canEquip(item, in: slot, content) else { return false }
        g.remove(itemId); setGrid(r, g)
        inventory.equip(item, in: slot, content)
        refreshWeaponsAfterChange()
        return true
    }
    /// Discard into the world: drop at the player's feet as a loose container.
    public mutating func drop(_ itemId: String) {
        guard let item = inventory.removeAnywhere(itemId) else { return }
        var g = ItemGrid(width: 6, height: 6); g.add(item, content)
        containers.append(RaidContainer(id: 20_000 + containers.count, pos: player.position, kind: "loose", name: "Dropped", grid: g, locked: nil,
                                        opened: true, revealed: 1, _progress: 1, isBody: true))
        refreshWeaponsAfterChange()
    }

    /// Reveal items progressively (search animation). Call each frame while the loot screen is open.
    public mutating func search(_ id: Int, dt: Double) {
        guard let i = containers.firstIndex(where: { $0.id == id }) else { return }
        let per = ContainerKind.searchTimePerItem(containers[i].kind) * (1 - 0.03 * Double(skills.level(.search)))
        let total = containers[i].grid.items.count
        if containers[i].revealed < total {
            containers[i].revealedProgress += dt / max(0.05, per)
            containers[i].revealed = min(total, Int(containers[i].revealedProgress))
            skills.add(.search, dt * 0.5)
        }
    }

    /// Move an item from a container into the player's inventory (quick-move). Returns false if no space.
    @discardableResult
    public mutating func take(_ itemId: String, from containerId: Int) -> Bool {
        guard let i = containers.firstIndex(where: { $0.id == containerId }), let item = containers[i].grid.find(itemId) else { return false }
        if inventory.quickAdd(item, content) { containers[i].grid.remove(itemId); return true }
        notices.append(.message("No space")); return false
    }

    /// Drop / move an item from the player into a container.
    @discardableResult
    public mutating func put(_ itemId: String, into containerId: Int) -> Bool {
        guard let i = containers.firstIndex(where: { $0.id == containerId }), let item = inventory.allItems.first(where: { $0.id == itemId }) else { return false }
        guard containers[i].grid.firstFit(item, content) != nil else { return false }
        guard let removed = inventory.removeAnywhere(itemId) else { return false }
        containers[i].grid.add(removed, content)
        if inventory.equipment[activeSlot] == nil || weapons.keys.contains(where: { inventory.equipment[$0] == nil }) { refreshWeaponsAfterChange() }
        return true
    }

    /// Equip from container (e.g. take a body's rifle into an empty primary slot).
    @discardableResult
    public mutating func equip(_ itemId: String, from containerId: Int, slot: EquipmentSlot) -> Bool {
        guard let i = containers.firstIndex(where: { $0.id == containerId }), let item = containers[i].grid.find(itemId),
              inventory.equipment[slot] == nil, inventory.canEquip(item, in: slot, content) else { return false }
        containers[i].grid.remove(itemId)
        inventory.equip(item, in: slot, content)
        refreshWeaponsAfterChange()
        return true
    }

    public mutating func refreshWeaponsAfterChange() {
        for slot in [EquipmentSlot.primary, .primary2, .secondary] {
            if inventory.equipment[slot] == nil { weapons[slot] = nil; builds[slot] = nil; continue }
            if weapons[slot] == nil, let item = inventory.equipment[slot], let b = Gunsmith.build(item, content: content) {
                var ws = WeaponState(def: b.def, magazine: item.magazine ?? Magazine(capacity: b.def.magazineCapacity), seed: 7)
                if b.def.fireModes.contains(.auto) { ws.fireMode = .auto }
                weapons[slot] = ws; builds[slot] = b
            }
        }
        if weapons[activeSlot] == nil { switchWeapon() }
        world.update(CombatWorld.playerId) { [inventory, content] a in
            a.armor = Self.armorPiece(inventory.equipment[.armor], content)
            a.helmet = Self.armorPiece(inventory.equipment[.helmet], content)
        }
    }

    // MARK: frame
    public mutating func tick(dt rawDt: Double, input: RaidInput) {
        let dt = clamp(rawDt, 0, 0.1)
        time += dt
        damagedThisFrame = false
        guard state.outcome == .inProgress else { return }
        let health = world.player?.health ?? Health()
        let alive = health.isDead == false
        ads = input.ads; lean = clamp(input.lean, -1, 1); flashlight = input.flashlight
        blindTime = max(0, blindTime - dt)

        // Movement modifiers: injuries, weight, healing, skills.
        player.carriedWeightKg = weight - Double(skills.level(.strength)) * 0.5
        player.canSprint = health.canSprint && !ads && medUse == nil && encumbrance != .overweight
        player.injurySpeedFactor = (health.canSprint ? 1 : 0.55) * (medUse != nil ? 0.5 : 1) * (encumbrance == .overweight ? 0.6 : 1)
        player.tuning.maxStamina = 100 * (1 + 0.02 * Double(skills.level(.endurance)))
        if alive {
            let before = player.position
            player.step(input.move, dt: dt, colliders: world.colliders(near: player.position, radius: 6))
            let moved = (player.position - before).horizontalLength
            if player.isSprinting { skills.add(.endurance, dt * 0.6) }
            if weight > 25 && moved > 0 { skills.add(.strength, dt * 0.2) }
            // Footstep noise heard by AI.
            if player.onGround && moved > 0.001 {
                footstepTimer -= moved
                if footstepTimer <= 0 {
                    footstepTimer = 1.6
                    let stealth = 1 - 0.02 * Double(skills.level(.stealth))
                    let kind: Noise.Kind = player.isSprinting ? .sprint : (player.stance == .standing && !input.move.slowWalk ? .walk : .crouchWalk)
                    if stealth > 0.7 || kind != .crouchWalk { ai.emit(Noise(kind: kind, pos: player.position, source: CombatWorld.playerId)) }
                    notices.append(.sound(kind == .sprint ? "step_run" : "step", player.position))
                    if kind != .crouchWalk { skills.add(.stealth, 0) } else { skills.add(.stealth, 0.3) }
                }
            }
        }
        world.update(CombatWorld.playerId) { [player] a in
            a.position = player.position; a.crouched = player.stance != .standing; a.yaw = player.yaw
        }

        // Meds
        if var m = medUse {
            m.remaining -= dt; medUse = m
            if m.remaining <= 0 { finishMed() }
        }

        // Weapon
        if alive, var w = weapons[activeSlot] {
            let firing = input.trigger && !player.isSprinting && medUse == nil
            if let round = w.update(dt: dt, triggerDown: firing) {
                let eye = player.position + Vec3(0, player.eyeHeight, 0) + Vec3(cos(player.yaw), 0, -sin(player.yaw)) * (lean * 0.35)
                let recoilMul = 1 - 0.015 * Double(skills.level(.recoilControl))
                let sway = health.swayMultiplier * (blindTime > 0 ? 3 : 1)
                let dir = aimDirection(recoil: w.recoil)
                world.fire(shooter: CombatWorld.playerId, origin: eye, direction: dir, ammoId: round, muzzleVelocity: w.def.muzzleVelocity,
                           spread: w.spread(ads: ads) * sway)
                let suppressed = builds[activeSlot]?.suppressed ?? false
                ai.emit(Noise(kind: suppressed ? .walk : .gunshot, pos: eye, source: CombatWorld.playerId))
                notices.append(.sound(suppressed ? "suppressed" : (w.def.weaponClass == .pistol ? "pistol" : "rifle"), eye))
                skills.add(.recoilControl, 0.4)
                // Permanent muzzle climb.
                player.step(MovementInput(lookDelta: Vec2(0, -w.def.recoilVertical / 100_000 * 0.9 * recoilMul * (ads ? 0.8 : 1))), dt: 0)
            }
            if w.isReloading { skills.add(.ammoHandling, dt * 0.5) }
            weapons[activeSlot] = w
        }

        // AI + world
        let ctx = AIContext(time: time, light: light * (blindTime > 0 ? 1 : 1), visibility: state.weather.visibility,
                            accuracyScale: config.mode.aiAccuracy * config.difficulty, playerPos: player.position,
                            playerMoving: player.velocity.horizontalLength > 0.5, playerStance: player.stance, playerFlashlight: flashlight)
        ai.update(dt: dt, world: &world, ctx: ctx)
        for g in ai.pendingGrenades {
            if let def = content.grenades["gren.frag"] { grenades.throwGrenade(def, from: g.from, toward: g.to, thrower: g.thrower) }
        }
        ai.pendingGrenades.removeAll()
        grenades.step(dt: dt, world: &world)
        world.step(dt: dt)
        if map.id == Self.fallbackMap.id { world.resetDummies(after: 4) }
        for e in world.drainEvents() { handle(e) }
        for e in grenades.drainEvents() {
            switch e {
            case let .exploded(at, kind, _):
                notices.append(.explosion(at, kind))
                if kind != .smoke { ai.emit(Noise(kind: .explosion, pos: at, source: -1)) }
            case let .blinded(actor, secs):
                if actor == CombatWorld.playerId { blindTime = max(blindTime, secs); notices.append(.blinded(secs)) }
                else { ai.modify(actor) { $0.awareness.removeAll(); $0.state = .search } }
            }
        }

        // Gas zone (Halden) without a mask hurts.
        if let z = (map.zones ?? []).first(where: { $0.gasMask == true && ($0.center - player.position).horizontalLength < $0.radius }), inventory.equipment[.faceCover]?.defId != "item.gasmask" {
            _ = z
            gasExposure += dt
            if gasExposure > 1 { gasExposure = 0; var rng = world.rng; world.update(CombatWorld.playerId) { $0.health.damage(2, to: .thorax, rng: &rng, canBleed: false) }; world.rng = rng; damagedThisFrame = true }
        }

        // Quest markers
        for m in questMarkers where !visitedMarkers.contains(m.id) && (m.pos - player.position).horizontalLength < m.radius {
            visitedMarkers.insert(m.id)
            questEvents.append(.visited(map: map.id, marker: m.id))
            notices.append(.questProgress("Location found"))
        }

        // Raid rules
        let hasBackpack = inventory.equipment[.backpack] != nil
        let inv = inventory
        let extracted = state.tick(dt: dt, playerPos: player.position, damagedThisFrame: damagedThisFrame, alive: world.player?.alive ?? false,
                                   hasItem: { inv.count(of: $0) > 0 }, wearingBackpack: hasBackpack)
        if let e = extracted {
            questEvents.append(.extracted(map: map.id)); questEvents.append(.survived(map: map.id))
            notices.append(.extracted(e))
        }
        if state.outcome == .killed && !notices.contains(.died) { notices.append(.died) }
    }

    public func aimDirection(recoil: Vec2 = .zero) -> Vec3 {
        let yaw = player.yaw - recoil.x, pitch = player.pitch + recoil.y
        return Vec3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
    }

    private mutating func handle(_ e: CombatEvent) {
        switch e {
        case let .hit(target, shooter, part, outcome, dmg, _):
            if shooter == CombatWorld.playerId {
                notices.append(.hitMarker(outcome, kill: false)); damageDealt += dmg
                state.hitLog.append(HitLogEntry(time: time, part: part, damage: dmg, attacker: world.actors[target]?.name ?? "?", outgoing: true))
            }
            if target == CombatWorld.playerId {
                damagedThisFrame = true
                notices.append(.playerHit(part, dmg))
                state.hitLog.append(HitLogEntry(time: time, part: part, damage: dmg, attacker: world.actors[shooter]?.name ?? "Unknown", outgoing: false))
            }
        case let .kill(target, shooter, part, ammoId):
            guard let victim = world.actors[target] else { return }
            if target == CombatWorld.playerId {
                state.markKilled(by: world.actors[shooter]?.name ?? "Unknown", ammoId: ammoId, part: part)
                return
            }
            if shooter == CombatWorld.playerId {
                notices.append(.hitMarker(.penetrated, kill: true))
                state.kills.append((victim.name, victim.kind))
                killLog.append((victim.kind, bossIds[target]))
                let wc = activeWeapon?.def.weaponClass.rawValue
                questEvents.append(.kill(kind: victim.kind == .boss ? .boss : victim.kind, map: map.id, weaponClass: wc, part: part, bossId: bossIds[target]))
                notices.append(.message("\(victim.name) eliminated"))
            }
            makeBody(for: victim)
            ai.remove(target)
        case let .impact(at, material):
            notices.append(.sound("impact_\(material.rawValue)", at))
        case let .shot(shooter, origin, _):
            if shooter != CombatWorld.playerId, let ag = ai.agent(shooter) {
                notices.append(.sound(ag.weapon.def.weaponClass == .pistol ? "ai_pistol" : "ai_rifle", origin))
            }
        }
    }

    private mutating func makeBody(for victim: Actor) {
        var grid = ItemGrid(width: 6, height: 6)
        for item in ai.agent(victim.id)?.inventory ?? [] { grid.add(item, content) }
        for piece in [victim.armor, victim.helmet].compactMap({ $0 }) {
            var it = ItemInstance.make(piece.def.itemId, content: content, foundInRaid: true); it.durability = piece.durability
            if content.items[piece.def.itemId] != nil { grid.add(it, content) }
        }
        containers.append(RaidContainer(id: 10_000 + victim.id, pos: victim.position, kind: "body", name: victim.name, grid: grid,
                                        locked: nil, opened: true, revealed: 0, _progress: 0, isBody: true))
    }

    // MARK: results
    /// Final inventory to keep (extracted) or what survives death; plus the result summary.
    public func finish() -> (result: RaidResult, kept: PlayerInventory, lost: [ItemInstance]) {
        var inv = inventory
        // Write weapon magazine state back into the weapon items.
        for (slot, w) in weapons { inv.equipment[slot]?.magazine = w.magazine }
        // Armor durability back into items.
        if let a = world.player?.armor { inv.equipment[.armor]?.durability = a.durability }
        if let h = world.player?.helmet { inv.equipment[.helmet]?.durability = h.durability }
        let extracted = state.outcome == .extracted
        let lootValue = inv.allItems.filter(\.foundInRaid).reduce(0) { $0 + (content.items[$1.defId]?.basePrice ?? 0) * $1.count }
        var fir: [String: Int] = [:]
        if extracted { for it in inv.allItems where it.foundInRaid { fir[it.defId, default: 0] += it.count } }
        var byKind: [String: Int] = [:]; for k in killLog { byKind[k.0.rawValue, default: 0] += 1 }
        let xp = RaidResult.computeXP(kills: killLog.map(\.0), extracted: extracted, lootValue: extracted ? lootValue : 0, duration: state.elapsed, healed: healed)
        let result = RaidResult(mapId: map.id, mode: config.mode, outcome: state.outcome == .inProgress ? .missingInAction : state.outcome,
            extractName: state.extractedAt.flatMap { id in map.extracts.first { $0.id == id }?.name }, duration: state.elapsed,
            kills: killLog.count, killsByKind: byKind, killerName: state.killer?.name, killerAmmo: state.killer.flatMap { content.items[content.ammo[$0.ammoId]?.itemId ?? ""]?.name ?? $0.ammoId },
            killedPart: state.killer?.part, hitLog: state.hitLog, lootValue: extracted ? lootValue : 0, xp: xp, extractedFoundInRaid: fir,
            damageDealt: damageDealt, healed: healed, bossesKilled: killLog.compactMap(\.1))
        if extracted || config.mode.keepsGearOnDeath { return (result, inv, []) }
        let (kept, lost) = inv.afterDeath()
        return (result, kept, lost)
    }
}

extension RaidContainer {
    public var revealedProgress: Double {
        get { _progress }
        set { _progress = newValue }
    }
}

extension Array {
    public subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
