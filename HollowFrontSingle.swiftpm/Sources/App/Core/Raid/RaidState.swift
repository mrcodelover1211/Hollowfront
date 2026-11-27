public enum RaidMode: String, Codable, Sendable, CaseIterable {
    case standard, lockdown, blackout, training
    public var lootQuality: Double { switch self { case .standard: 1; case .lockdown: 1.25; case .blackout: 1.45; case .training: 1 } }
    public var aiAccuracy: Double { switch self { case .standard: 1; case .lockdown: 1.3; case .blackout: 1.5; case .training: 0.8 } }
    public var minGearValue: Int { switch self { case .lockdown: 150_000; case .blackout: 250_000; default: 0 } }
    public var forcesNight: Bool { self == .blackout }
    public var keepsGearOnDeath: Bool { self == .training }
}

public enum TimeOfDay: String, Codable, Sendable, CaseIterable { case dawn, day, dusk, night
    /// 0 = dark, 1 = full daylight (affects AI vision).
    public var light: Double { switch self { case .dawn: 0.6; case .day: 1; case .dusk: 0.55; case .night: 0.18 } }
}

public enum Weather: String, Codable, Sendable, CaseIterable { case clear, overcast, rain, fog
    public var visibility: Double { switch self { case .clear: 1; case .overcast: 0.9; case .rain: 0.7; case .fog: 0.45 } }
}

public enum RaidOutcome: String, Codable, Sendable { case inProgress, extracted, killed, missingInAction }

public struct HitLogEntry: Codable, Sendable, Equatable {
    public var time: Double
    public var part: BodyPart
    public var damage: Double
    public var attacker: String
    public var outgoing: Bool
}

/// Rules of one raid: timer, extracts, switches, extraction countdown. Pure logic.
public struct RaidState: Sendable {
    public let mapId: String
    public let mode: RaidMode
    public let timeOfDay: TimeOfDay
    public let weather: Weather
    public let timeLimit: Double
    public let spawnSide: String
    public private(set) var elapsed: Double = 0
    public private(set) var extracts: [ExtractDefinition]
    public private(set) var openRandom: Set<String> = []
    public var switches: Set<String> = []
    public var paidExtracts: Set<String> = []
    public private(set) var extractProgress: (id: String, remaining: Double)?
    public private(set) var outcome: RaidOutcome = .inProgress
    public private(set) var extractedAt: String?
    public var kills: [(name: String, kind: Actor.Kind)] = []
    public var hitLog: [HitLogEntry] = []
    public var killer: (name: String, ammoId: String, part: BodyPart)?
    public var looted: Set<Int> = []    // loot point indices opened

    public init(map: MapDefinition, mode: RaidMode, timeOfDay: TimeOfDay, weather: Weather, spawnSide: String, rng: inout SeededRNG) {
        mapId = map.id; self.mode = mode; self.timeOfDay = mode.forcesNight ? .night : timeOfDay; self.weather = weather
        timeLimit = map.raidMinutes * 60
        self.spawnSide = spawnSide
        extracts = map.extracts.filter { ($0.sides?.contains(spawnSide) ?? true) && !($0.storyOnly ?? false) }
        for e in extracts where e.kind == .random { if rng.chance(e.chance ?? 0.5) { openRandom.insert(e.id) } }
    }

    public var remaining: Double { max(0, timeLimit - elapsed) }

    public enum Availability: Equatable { case open, mayBeAvailable, needsPayment(Int), needsItem(String), needsSwitch(String), noBackpack, departed, closed }

    /// Availability as the player sees it (random extracts show "may be available").
    public func availability(_ e: ExtractDefinition, hasItem: (String) -> Bool, wearingBackpack: Bool) -> Availability {
        switch e.kind {
        case .alwaysOpen: return .open
        case .random: return .mayBeAvailable
        case .paid: return paidExtracts.contains(e.id) ? .open : .needsPayment(e.cost ?? 0)
        case .vehicle:
            if let t = e.departsAt, elapsed > t { return .departed }
            return paidExtracts.contains(e.id) ? .open : .needsPayment(e.cost ?? 0)
        case .conditional:
            if let s = e.requiresSwitch, !switches.contains(s) { return .needsSwitch(s) }
            if let i = e.requiresItem, !hasItem(i) { return .needsItem(i) }
            if e.noBackpack == true && wearingBackpack { return .noBackpack }
            return .open
        }
    }

    private func usable(_ e: ExtractDefinition, hasItem: (String) -> Bool, wearingBackpack: Bool) -> Bool {
        switch availability(e, hasItem: hasItem, wearingBackpack: wearingBackpack) {
        case .open: return true
        case .mayBeAvailable: return openRandom.contains(e.id)
        default: return false
        }
    }

    /// Advance timers. `playerPos` is used for extraction; `damagedThisFrame` resets the countdown.
    /// Returns the extract id when the player successfully extracts this frame.
    @discardableResult
    public mutating func tick(dt: Double, playerPos: Vec3, damagedThisFrame: Bool, alive: Bool,
                              hasItem: (String) -> Bool, wearingBackpack: Bool) -> String? {
        guard outcome == .inProgress else { return nil }
        elapsed += dt
        if !alive { outcome = .killed; return nil }
        if elapsed >= timeLimit { outcome = .missingInAction; extractProgress = nil; return nil }
        let inside = extracts.first { (Vec3(playerPos.x, 0, playerPos.z) - Vec3($0.pos.x, 0, $0.pos.z)).length <= $0.radius
            && usable($0, hasItem: hasItem, wearingBackpack: wearingBackpack) }
        guard let e = inside else { extractProgress = nil; return nil }
        if damagedThisFrame || extractProgress?.id != e.id { extractProgress = (e.id, e.seconds ?? 8); return nil }
        let left = (extractProgress?.remaining ?? 8) - dt
        if left <= 0 { outcome = .extracted; extractedAt = e.id; extractProgress = nil; return e.id }
        extractProgress = (e.id, left)
        return nil
    }

    public mutating func markKilled(by name: String, ammoId: String, part: BodyPart) {
        killer = (name, ammoId, part); outcome = .killed
    }
}

/// What the post-raid screen shows and what the meta game applies.
public struct RaidResult: Codable, Sendable, Equatable {
    public var mapId: String
    public var mode: RaidMode
    public var outcome: RaidOutcome
    public var extractName: String?
    public var duration: Double
    public var kills: Int
    public var killsByKind: [String: Int]
    public var killerName: String?
    public var killerAmmo: String?
    public var killedPart: BodyPart?
    public var hitLog: [HitLogEntry]
    public var lootValue: Int
    public var xp: Int
    public var survived: Bool { outcome == .extracted }
    /// Item defs found in raid that were extracted (for quests).
    public var extractedFoundInRaid: [String: Int]
    public var damageDealt: Double
    public var healed: Double
    public var bossesKilled: [String]

    public init(mapId: String, mode: RaidMode, outcome: RaidOutcome, extractName: String? = nil, duration: Double, kills: Int,
                killsByKind: [String: Int] = [:], killerName: String? = nil, killerAmmo: String? = nil, killedPart: BodyPart? = nil,
                hitLog: [HitLogEntry] = [], lootValue: Int = 0, xp: Int = 0, extractedFoundInRaid: [String: Int] = [:],
                damageDealt: Double = 0, healed: Double = 0, bossesKilled: [String] = []) {
        self.mapId = mapId; self.mode = mode; self.outcome = outcome; self.extractName = extractName; self.duration = duration
        self.kills = kills; self.killsByKind = killsByKind; self.killerName = killerName; self.killerAmmo = killerAmmo
        self.killedPart = killedPart; self.hitLog = hitLog; self.lootValue = lootValue; self.xp = xp
        self.extractedFoundInRaid = extractedFoundInRaid; self.damageDealt = damageDealt; self.healed = healed; self.bossesKilled = bossesKilled
    }

    /// XP formula: kills, survival, loot, time; extraction multiplies.
    public static func computeXP(kills: [Actor.Kind], extracted: Bool, lootValue: Int, duration: Double, healed: Double) -> Int {
        var xp = 0.0
        for k in kills {
            switch k { case .boss: xp += 1000; case .rivalOperator: xp += 300; case .directorate: xp += 180; default: xp += 100 }
        }
        xp += Double(lootValue) / 1000 * 2
        xp += healed * 0.5
        xp += min(duration, 1800) / 60 * 10
        if extracted { xp = xp * 1.3 + 400 }
        return Int(xp)
    }
}
