public struct DialogueLine: Codable, Sendable, Equatable {
    public var speaker: String
    public var text: String
}

public struct QuestChoice: Codable, Sendable, Equatable {
    public var id: String
    public var text: String
    public var setsFlags: [String]
    public var rep: [String: Double]?
}

public struct QuestObjective: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable { case extract, survive, kill, killBoss, handIn, findInRaid, visit, useSwitch, hideoutLevel, playerLevel }
    public var kind: Kind
    public var text: String
    public var count: Int?
    public var map: String?
    public var target: String?        // actor kind ("raider"), boss id, item id, switch id, facility id, marker id
    public var weaponClass: String?
    public var bodyPart: String?
    public var pos: Vec3?
    public var radius: Double?
    public var needed: Int { max(1, count ?? 1) }
}

public struct QuestReward: Codable, Sendable, Equatable {
    public var xp: Int
    public var credits: Int
    public var items: [TraderDefinition.BarterCost]?
    public var rep: [String: Double]?
    public var flags: [String]?
}

public struct QuestDefinition: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var trader: String
    public var act: Int
    public var title: String
    public var description: String
    public var requires: [String]?
    public var requiresFlags: [String]?
    public var blockedByFlags: [String]?
    public var minLevel: Int?
    public var objectives: [QuestObjective]
    public var rewards: QuestReward
    public var dialogueStart: [DialogueLine]?
    public var dialogueEnd: [DialogueLine]?
    public var choices: [QuestChoice]?
    public var cutscene: String?          // played on completion
    public var story: Bool?
}

public struct QuestProgress: Codable, Sendable, Equatable {
    public enum State: String, Codable, Sendable { case locked, available, active, completed }
    public var state: State
    public var progress: [Int]
    public var choice: String?
}

/// Things that happen in raids / hideout that advance objectives.
public enum QuestEvent: Sendable, Equatable {
    case kill(kind: Actor.Kind, map: String, weaponClass: String?, part: BodyPart, bossId: String?)
    case extracted(map: String)
    case survived(map: String)
    case visited(map: String, marker: String)
    case switchUsed(map: String, id: String)
}

public enum QuestEngine {
    /// Unlock quests whose prerequisites are met.
    public static func refresh(_ profile: inout Profile, quests: [QuestDefinition]) {
        for q in quests {
            let st = profile.quests[q.id]?.state ?? .locked
            guard st == .locked else { continue }
            let reqOK = (q.requires ?? []).allSatisfy { profile.quests[$0]?.state == .completed }
            let flagsOK = (q.requiresFlags ?? []).allSatisfy { profile.flags.contains($0) }
            let notBlocked = !(q.blockedByFlags ?? []).contains { profile.flags.contains($0) }
            if reqOK && flagsOK && notBlocked && profile.level >= (q.minLevel ?? 1) {
                profile.quests[q.id] = QuestProgress(state: .available, progress: Array(repeating: 0, count: q.objectives.count))
            }
        }
        // Passive objectives (level / hideout) update any time.
        for q in quests where profile.quests[q.id]?.state == .active {
            for (i, o) in q.objectives.enumerated() {
                switch o.kind {
                case .playerLevel: setProgress(&profile, q, i, profile.level >= o.needed ? o.needed : profile.level)
                case .hideoutLevel: setProgress(&profile, q, i, min(o.needed, profile.hideout.level(of: o.target ?? "")))
                default: break
                }
            }
        }
    }

    public static func accept(_ id: String, profile: inout Profile, quests: [QuestDefinition]) -> Bool {
        guard profile.quests[id]?.state == .available else { return false }
        profile.quests[id]?.state = .active
        refresh(&profile, quests: quests)
        return true
    }

    private static func setProgress(_ p: inout Profile, _ q: QuestDefinition, _ i: Int, _ v: Int) {
        guard var st = p.quests[q.id], st.progress.indices.contains(i) else { return }
        st.progress[i] = min(q.objectives[i].needed, max(st.progress[i], v)); p.quests[q.id] = st
    }
    private static func bump(_ p: inout Profile, _ q: QuestDefinition, _ i: Int, by n: Int = 1) {
        guard var st = p.quests[q.id], st.progress.indices.contains(i) else { return }
        st.progress[i] = min(q.objectives[i].needed, st.progress[i] + n); p.quests[q.id] = st
    }

    public static func apply(_ event: QuestEvent, profile: inout Profile, quests: [QuestDefinition]) {
        for q in quests where profile.quests[q.id]?.state == .active {
            for (i, o) in q.objectives.enumerated() {
                if let m = o.map, m != eventMap(event) { continue }
                switch (o.kind, event) {
                case let (.kill, .kill(kind, _, wc, part, _)):
                    if let t = o.target, t != "any", t != kind.rawValue { continue }
                    if let w = o.weaponClass, w != wc { continue }
                    if let bp = o.bodyPart, bp != part.rawValue { continue }
                    bump(&profile, q, i)
                case let (.killBoss, .kill(_, _, _, _, boss)) where boss != nil && boss == o.target: bump(&profile, q, i)
                case (.extract, .extracted): bump(&profile, q, i)
                case (.survive, .survived): bump(&profile, q, i)
                case let (.visit, .visited(_, marker)) where marker == o.target: bump(&profile, q, i)
                case let (.useSwitch, .switchUsed(_, id)) where id == o.target: bump(&profile, q, i)
                default: break
                }
            }
        }
    }

    private static func eventMap(_ e: QuestEvent) -> String {
        switch e {
        case let .kill(_, m, _, _, _), let .extracted(m), let .survived(m), let .visited(m, _), let .switchUsed(m, _): m
        }
    }

    /// Hand in items from the stash for a handIn / findInRaid objective. Returns count handed in.
    @discardableResult
    public static func handIn(questId: String, objective i: Int, profile: inout Profile, quests: [QuestDefinition]) -> Int {
        guard let q = quests.first(where: { $0.id == questId }), profile.quests[questId]?.state == .active,
              q.objectives.indices.contains(i), let item = q.objectives[i].target else { return 0 }
        let o = q.objectives[i]
        guard o.kind == .handIn || o.kind == .findInRaid else { return 0 }
        let have = profile.quests[questId]?.progress[i] ?? 0
        let want = o.needed - have
        guard want > 0 else { return 0 }
        var taken = 0
        for p in profile.stash.items where p.item.defId == item && (o.kind == .handIn || p.item.foundInRaid) && taken < want {
            let n = min(want - taken, p.item.count)
            profile.stash.modify(p.item.id) { $0.count -= n }
            if (profile.stash.find(p.item.id)?.count ?? 0) <= 0 { profile.stash.remove(p.item.id) }
            taken += n
        }
        bump(&profile, q, i, by: taken)
        return taken
    }

    public static func isReady(_ q: QuestDefinition, _ profile: Profile) -> Bool {
        guard let st = profile.quests[q.id], st.state == .active else { return false }
        return zip(q.objectives, st.progress).allSatisfy { $1 >= $0.needed }
    }

    /// Complete and grant rewards. `choice` is required when the quest has choices.
    public static func complete(_ q: QuestDefinition, choice: String? = nil, profile: inout Profile, content: ContentDatabase, quests: [QuestDefinition]) -> Bool {
        guard isReady(q, profile) else { return false }
        if let cs = q.choices, !cs.isEmpty {
            guard let c = cs.first(where: { $0.id == choice }) else { return false }
            for f in c.setsFlags { profile.flags.insert(f) }
            for (t, r) in c.rep ?? [:] { profile.traderRep[t, default: 0] += r }
            profile.quests[q.id]?.choice = c.id
        }
        profile.quests[q.id]?.state = .completed
        profile.addXP(q.rewards.xp)
        profile.credits += q.rewards.credits
        for (t, r) in q.rewards.rep ?? [:] { profile.traderRep[t, default: 0] += r }
        for f in q.rewards.flags ?? [] { profile.flags.insert(f) }
        for it in q.rewards.items ?? [] {
            let item = ItemInstance.make(it.itemId, count: it.count, content: content)
            if profile.stash.add(item, content) != 0 { profile.mailbox.append(item) }
        }
        profile.stats.questsCompleted += 1
        refresh(&profile, quests: quests)
        return true
    }
}
