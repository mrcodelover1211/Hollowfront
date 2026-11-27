import XCTest
import Foundation
@testable import HollowCore

final class MetaTests: XCTestCase {
    var content: ContentDatabase = {
        var db = ContentDatabase()
        db.setItemsForTesting([
            ItemDefinition(id: "gun", name: "Gun", shortName: "G", category: .weapon, width: 4, height: 2, weightKg: 3, basePrice: 30000, rarity: .common),
            ItemDefinition(id: "bolts", name: "Bolts", shortName: "B", category: .barter, width: 1, height: 1, weightKg: 0.2, basePrice: 2000, rarity: .common, maxStack: 5),
            ItemDefinition(id: "tag", name: "Tag", shortName: "T", category: .quest, width: 1, height: 1, weightKg: 0, basePrice: 0, rarity: .exotic),
            ItemDefinition(id: "kit", name: "Kit", shortName: "K", category: .medical, width: 2, height: 1, weightKg: 0.5, basePrice: 9000, rarity: .common),
        ])
        return db
    }()

    var trader: TraderDefinition {
        TraderDefinition(id: "mara", name: "Mara", title: "", description: "", buys: [.weapon, .barter], buyRate: 0.5, markup: 1.2,
            loyalty: [.init(level: 2, minPlayerLevel: 5, minRep: 0.1, minSpent: 50000)],
            stock: [.init(itemId: "gun", price: nil, loyalty: 1, limit: 2, barter: nil, questUnlock: nil),
                    .init(itemId: "kit", price: 5000, loyalty: 2, limit: nil, barter: nil, questUnlock: nil),
                    .init(itemId: "gun", price: nil, loyalty: 1, limit: nil, barter: [.init(itemId: "bolts", count: 3)], questUnlock: nil)],
            restockMinutes: 60, insuranceRate: nil, portraitColor: nil)
    }

    func testBuySellAndLimits() throws {
        var p = Profile(); p.credits = 100_000
        try Economy.buy(trader.stock[0], from: trader, profile: &p, content: content)
        XCTAssertEqual(p.credits, 100_000 - 36000)
        XCTAssertEqual(p.stash.count(of: "gun"), 1)
        try Economy.buy(trader.stock[0], from: trader, profile: &p, content: content)
        XCTAssertThrowsError(try Economy.buy(trader.stock[0], from: trader, profile: &p, content: content)) { XCTAssertEqual($0 as? TradeError, .soldOut) }
        XCTAssertThrowsError(try Economy.buy(trader.stock[1], from: trader, profile: &p, content: content)) { XCTAssertEqual($0 as? TradeError, .loyaltyTooLow) }
        Economy.restockIfNeeded(&p, traders: [trader], now: 10_000)
        XCTAssertEqual(Economy.remaining(trader.stock[0], trader: trader, profile: p), 2)
        let id = p.stash.items.first { $0.item.defId == "gun" }!.item.id
        let got = try Economy.sell(id, to: trader, profile: &p, content: content)
        XCTAssertEqual(got, 15000)
    }

    func testBarterAndLoyalty() throws {
        var p = Profile()
        p.stash.add(ItemInstance(defId: "bolts", count: 3), content)
        try Economy.buy(trader.stock[2], from: trader, profile: &p, content: content)
        XCTAssertEqual(p.stash.count(of: "bolts"), 0)
        XCTAssertEqual(p.stash.count(of: "gun"), 1)
        p.level = 5; p.traderRep["mara"] = 0.2; p.traderSpent["mara"] = 60000
        XCTAssertEqual(Economy.loyaltyLevel(trader, profile: p), 2)
    }

    func testTraderWontBuyQuestItem() {
        XCTAssertNil(Economy.sellPrice(ItemInstance(defId: "tag"), to: trader, content: content))
    }

    func testFleaListingFeeAndSale() throws {
        var p = Profile(); p.credits = 10000
        p.stash.add(ItemInstance(defId: "bolts", count: 1), content)
        let id = p.stash.items[0].item.id
        let cheapFee = p.flea.fee(for: p.stash.items[0].item, price: 2000, content)
        let greedyFee = p.flea.fee(for: p.stash.items[0].item, price: 8000, content)
        XCTAssertGreaterThan(greedyFee, cheapFee * 3)
        try FleaMarket.list(id, price: 1800, profile: &p, content: content, now: 0)
        var rng = SeededRNG(seed: 1)
        let r = FleaMarket.resolve(profile: &p, content: content, now: 3600, rng: &rng)
        XCTAssertEqual(r.sold.count, 1)
        XCTAssertLessThan(p.flea.demand["bolts"] ?? 1, 1)
    }

    func testInsuranceClaims() {
        var p = Profile()
        let gun = ItemInstance(defId: "gun")
        p.insured[gun.id] = .premium
        var rng = SeededRNG(seed: 4)
        var returned = 0
        for _ in 0..<100 {
            var q = p
            Insurance.fileClaims(lost: [gun], profile: &q, now: 0, rng: &rng)
            XCTAssertNil(q.insured[gun.id])
            XCTAssertTrue(Insurance.collect(profile: &q, now: 60).isEmpty)
            returned += Insurance.collect(profile: &q, now: 601).count
        }
        XCTAssertTrue((55...80).contains(returned), "\(returned)")   // 0.8 × 0.85 ≈ 68 %
    }

    func testInsuranceCostModifiers() {
        var p = Profile()
        let base = Insurance.cost(ItemInstance(defId: "gun"), tier: .basic, content: content, profile: p)
        p.flags.insert("kreel_kept")
        XCTAssertLessThan(Insurance.cost(ItemInstance(defId: "gun"), tier: .basic, content: content, profile: p), base)
    }

    func testSaveRoundTripAndCorruptionFallback() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SaveStore(directory: dir)
        XCTAssertNil(try store.load())
        var p = Profile(); p.credits = 1234; p.flags.insert("act2")
        p.stash.add(ItemInstance(defId: "bolts", count: 4), content)
        try store.save(p)
        p.credits = 999
        try store.save(p)
        XCTAssertEqual(try store.load()?.credits, 999)
        // Corrupt the main file: loader falls back to the backup (previous save).
        try Data("{garbage".utf8).write(to: dir.appendingPathComponent("profile.json"))
        XCTAssertEqual(try store.load()?.credits, 1234)
    }

    func testMigrationFromV0AndMissingKeys() throws {
        let old = #"{"credits": 42, "level": 3, "xp": 5000}"#
        let p = try SaveStore.decode(Data(old.utf8))
        XCTAssertEqual(p.credits, 42); XCTAssertEqual(p.level, 3)
        XCTAssertEqual(p.stash.width, 10)    // defaulted
        XCTAssertThrowsError(try SaveStore.decode(Data(#"{"version": 99, "profile": {}}"#.utf8)))
    }

    func testQuestFlow() {
        let q = QuestDefinition(id: "q1", trader: "mara", act: 1, title: "T", description: "", requires: nil, requiresFlags: nil, blockedByFlags: nil, minLevel: nil,
            objectives: [QuestObjective(kind: .kill, text: "", count: 2, map: "farm", target: "raider", weaponClass: nil, bodyPart: nil, pos: nil, radius: nil),
                         QuestObjective(kind: .findInRaid, text: "", count: 1, map: nil, target: "tag", weaponClass: nil, bodyPart: nil, pos: nil, radius: nil),
                         QuestObjective(kind: .extract, text: "", count: 1, map: "farm", target: nil, weaponClass: nil, bodyPart: nil, pos: nil, radius: nil)],
            rewards: QuestReward(xp: 1500, credits: 10000, items: [.init(itemId: "kit", count: 1)], rep: ["mara": 0.05], flags: ["act2"]),
            dialogueStart: nil, dialogueEnd: nil, choices: nil, cutscene: nil, story: true)
        let q2 = QuestDefinition(id: "q2", trader: "mara", act: 2, title: "T2", description: "", requires: ["q1"], requiresFlags: nil, blockedByFlags: nil, minLevel: nil,
            objectives: [], rewards: QuestReward(xp: 0, credits: 0, items: nil, rep: nil, flags: nil), dialogueStart: nil, dialogueEnd: nil,
            choices: [QuestChoice(id: "keep", text: "", setsFlags: ["kreel_kept"], rep: ["doc": -0.2]), QuestChoice(id: "expose", text: "", setsFlags: ["kreel_exposed"], rep: nil)],
            cutscene: nil, story: true)
        let all = [q, q2]
        var p = Profile()
        QuestEngine.refresh(&p, quests: all)
        XCTAssertEqual(p.quests["q1"]?.state, .available); XCTAssertNil(p.quests["q2"])
        XCTAssertTrue(QuestEngine.accept("q1", profile: &p, quests: all))
        QuestEngine.apply(.kill(kind: .raider, map: "harbor", weaponClass: nil, part: .head, bossId: nil), profile: &p, quests: all)
        QuestEngine.apply(.kill(kind: .raider, map: "farm", weaponClass: nil, part: .head, bossId: nil), profile: &p, quests: all)
        QuestEngine.apply(.kill(kind: .directorate, map: "farm", weaponClass: nil, part: .head, bossId: nil), profile: &p, quests: all)
        XCTAssertEqual(p.quests["q1"]?.progress[0], 1)
        QuestEngine.apply(.kill(kind: .raider, map: "farm", weaponClass: nil, part: .head, bossId: nil), profile: &p, quests: all)
        QuestEngine.apply(.extracted(map: "farm"), profile: &p, quests: all)
        p.stash.add(ItemInstance(defId: "tag", foundInRaid: false), content)
        XCTAssertEqual(QuestEngine.handIn(questId: "q1", objective: 1, profile: &p, quests: all), 0)   // not FIR
        p.stash.add(ItemInstance(defId: "tag", foundInRaid: true), content)
        XCTAssertEqual(QuestEngine.handIn(questId: "q1", objective: 1, profile: &p, quests: all), 1)
        XCTAssertTrue(QuestEngine.complete(q, profile: &p, content: content, quests: all))
        XCTAssertEqual(p.credits, 85_000); XCTAssertTrue(p.flags.contains("act2")); XCTAssertEqual(p.stash.count(of: "kit"), 1)
        XCTAssertEqual(p.quests["q2"]?.state, .available)
        _ = QuestEngine.accept("q2", profile: &p, quests: all)
        XCTAssertFalse(QuestEngine.complete(q2, profile: &p, content: content, quests: all))   // choice required
        XCTAssertTrue(QuestEngine.complete(q2, choice: "keep", profile: &p, content: content, quests: all))
        XCTAssertTrue(p.flags.contains("kreel_kept")); XCTAssertEqual(p.traderRep["doc"], -0.2)
    }

    func testHideoutUpgradeAndCraftOffline() throws {
        let gen = FacilityDefinition(id: "generator", name: "Gen", description: "", needsPower: false, levels: [.init(level: 1, credits: 10000, items: [.init(itemId: "bolts", count: 2)], requires: nil, minutes: 30, bonus: "")])
        let med = FacilityDefinition(id: "medstation", name: "Med", description: "", needsPower: true, levels: [.init(level: 1, credits: 0, items: [], requires: ["generator": 1], minutes: 0, bonus: "")])
        let recipe = RecipeDefinition(id: "r", facility: "medstation", level: 1, inputs: [.init(itemId: "bolts", count: 1)], output: "kit", count: 1, minutes: 60)
        var p = Profile()
        p.stash.add(ItemInstance(defId: "bolts", count: 5), content)
        if case .failure(.missingRequirement) = Hideout.canUpgrade(med, profile: p) {} else { XCTFail() }
        try Hideout.startUpgrade(gen, profile: &p, now: 0)
        XCTAssertThrowsError(try Hideout.startUpgrade(med, profile: &p, now: 0))   // busy
        Hideout.update(profile: &p, recipes: [recipe], content: content, now: 1801)
        XCTAssertEqual(p.hideout.level(of: "generator"), 1)
        try Hideout.startUpgrade(med, profile: &p, now: 1801)
        Hideout.update(profile: &p, recipes: [recipe], content: content, now: 1801)
        try Hideout.startCraft(recipe, facilities: [gen, med], profile: &p, now: 2000)
        XCTAssertEqual(Hideout.update(profile: &p, recipes: [recipe], content: content, now: 2000 + 3600 * 5), ["kit"])  // finished while "closed"
        XCTAssertEqual(p.stash.count(of: "kit"), 1)
    }

    func testSkillsLevelingAchievements() {
        var s = SkillsState()
        s.add(.endurance, 100); XCTAssertEqual(s.level(.endurance), 1)
        s.add(.endurance, 300); XCTAssertEqual(s.level(.endurance), 2)
        XCTAssertEqual(Leveling.level(forXP: 0), 1)
        XCTAssertGreaterThan(Leveling.level(forXP: 50_000), 5)
        var p = Profile(); p.stats.survived = 1
        XCTAssertEqual(Achievements.update(&p), ["first_extract"])
        XCTAssertTrue(Achievements.update(&p).isEmpty)
    }
}
