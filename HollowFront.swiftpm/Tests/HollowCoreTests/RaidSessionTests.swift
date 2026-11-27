import XCTest
import Foundation
@testable import HollowCore

final class RaidSessionTests: XCTestCase {
    static let content: ContentDatabase = {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/App/Resources/Content")
        return ContentDatabase.load { try? Data(contentsOf: dir.appendingPathComponent($0)) }
    }()
    var content: ContentDatabase { Self.content }

    func loadout() -> PlayerInventory {
        var inv = PlayerInventory()
        inv.equip(ItemInstance.make("item.ak74n", content: content), in: .primary, content)
        inv.equip(ItemInstance.make("item.glock17", content: content), in: .secondary, content)
        inv.equip(ItemInstance.make("item.rig_assault", content: content), in: .rig, content)
        inv.equip(ItemInstance.make("item.backpack_medium", content: content), in: .backpack, content)
        inv.equip(ItemInstance.make("item.vest_aramid3", content: content), in: .armor, content)
        inv.quickAdd(ItemInstance.make("item.545x39_ps", count: 60, content: content), content)
        inv.quickAdd(ItemInstance.make("item.545x39_ps", count: 60, content: content), content)
        inv.quickAdd(ItemInstance.make("item.9x19_pst", count: 50, content: content), content)
        inv.quickAdd(ItemInstance.make("item.medkit_small", content: content), content)
        inv.quickAdd(ItemInstance.make("item.bandage", content: content), content)
        inv.quickAdd(ItemInstance.make("item.frag", content: content), content)
        return inv
    }

    func testStarterProfileItemsExist() {
        let p = Profile.newGame(content: content)
        XCTAssertGreaterThan(p.stash.items.count, 10)
        XCTAssertGreaterThan(p.stash.count(of: "item.545x39_ps"), 0)
    }

    func testEveryMapRunsHeadlessWithAI() {
        for id in content.maps.keys.sorted() {
            var s = RaidSession(content: content, config: RaidConfig(mapId: id, seed: 5), inventory: loadout(), credits: 50_000)
            XCTAssertNotEqual(s.map.id, "map.fallback", id)
            XCTAssertGreaterThan(s.ai.agents.count, 5, "\(id) AI count")
            XCTAssertNotNil(s.activeWeapon, id)
            XCTAssertEqual(s.activeWeapon?.roundsAvailable, 30, "\(id) loaded from carried ammo")
            // Spawn must not be inside geometry.
            XCTAssertFalse(s.world.colliders.contains { PlayerMovement.overlaps($0.box, s.player.position + Vec3(0, 0.05, 0), 1.7, stepUp: false) }, "\(id) spawn blocked")
            for _ in 0..<(30 * 90) { s.tick(dt: 1.0 / 30, input: RaidInput()) }
            XCTAssertTrue([.inProgress, .killed].contains(s.state.outcome), "\(id) \(s.state.outcome)")
            let moved = s.ai.agents.values.contains { ($0.home - (s.world.actors[$0.actorId]?.position ?? $0.home)).horizontalLength > 3 }
            XCTAssertTrue(moved, "\(id): AI should move")
        }
    }

    func testReloadUsesCarriedAmmoAndReturnsLeftovers() {
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", seed: 1), inventory: loadout())
        let before = s.carriedAmmo("5.45x39")
        for _ in 0..<10 { s.tick(dt: 1.0 / 30, input: RaidInput(trigger: true)) }
        let fired = 30 - (s.activeWeapon?.roundsAvailable ?? 0)
        XCTAssertGreaterThan(fired, 0)
        s.reload()
        for _ in 0..<120 { s.tick(dt: 1.0 / 30, input: RaidInput()) }
        XCTAssertEqual(s.carriedAmmo("5.45x39") + (s.activeWeapon?.roundsAvailable ?? 0), before + 30 - fired)
    }

    func testLootExtractAndDeathFlow() {
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", mode: .standard, seed: 3, spawnIndex: 0), inventory: loadout())
        // Open the first unlocked container by walking next to it.
        guard let c = s.containers.first(where: { $0.locked == nil && !$0.isBody }) else { return XCTFail() }
        s.player.place(at: c.pos)
        let opened = s.interact()
        XCTAssertEqual(opened, c.id)
        for _ in 0..<200 { s.search(c.id, dt: 0.05) }
        let items = s.container(c.id)!.grid.items.map(\.item.id)
        for i in items { s.take(i, from: c.id) }
        // Walk into an always-open extract for this side and wait.
        guard let e = s.state.extracts.first(where: { $0.kind == .alwaysOpen }) else { return XCTFail("no extract") }
        s.ai = AISystem()   // no AI interference
        s.player.place(at: e.pos)
        for _ in 0..<(30 * 12) { s.tick(dt: 1.0 / 30, input: RaidInput()) }
        XCTAssertEqual(s.state.outcome, .extracted)
        let (result, kept, lost) = s.finish()
        XCTAssertTrue(result.survived); XCTAssertTrue(lost.isEmpty)
        XCTAssertNotNil(kept.equipment[.primary])
        XCTAssertTrue(s.questEvents.contains(.extracted(map: "map.kessel")))

        var d = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", seed: 4), inventory: loadout())
        d.ai = AISystem()
        var rng = SeededRNG(seed: 1)
        d.world.update(0) { $0.health.damage(500, to: .head, rng: &rng) }
        d.tick(dt: 0.1, input: RaidInput())
        XCTAssertEqual(d.state.outcome, .killed)
        let (r2, kept2, lost2) = d.finish()
        XCTAssertFalse(r2.survived); XCTAssertNil(kept2.equipment[.primary]); XCTAssertFalse(lost2.isEmpty)
    }

    func testPlayerCanKillRaiderAndLootBody() {
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", seed: 8), inventory: loadout())
        s.ai = AISystem()
        for id in s.world.actors.keys where id != 0 { s.world.remove(id) }
        s.player.place(at: Vec3(0, 0, 150))
        let id = s.world.spawn(.raider, faction: .raider, name: "Target", at: Vec3(0, 0, 140))
        for _ in 0..<(30 * 4) { s.tick(dt: 1.0 / 30, input: RaidInput(trigger: true, ads: true)) }
        XCTAssertFalse(s.world.actors[id]?.alive ?? true)
        XCTAssertTrue(s.containers.contains { $0.isBody })
        XCTAssertTrue(s.questEvents.contains { if case .kill(.raider, "map.kessel", _, _, _) = $0 { return true }; return false })
    }

    func testMedUseStopsBleed() {
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", seed: 9), inventory: loadout())
        s.ai = AISystem()
        s.world.update(0) { $0.health.addEffect(.lightBleed, .leftArm) }
        s.quickHeal()
        for _ in 0..<(30 * 4) { s.tick(dt: 1.0 / 30, input: RaidInput()) }
        XCTAssertFalse(s.playerActor!.health.bleeding)
    }

    func testPaidAndConditionalInteractions() {
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.ridgeline", seed: 2), inventory: loadout(), credits: 20_000)
        s.ai = AISystem()
        let sw = s.map.switches!.first!
        s.player.place(at: sw.pos)
        XCTAssertNotNil(s.nearestInteractable())
        s.interact()
        XCTAssertTrue(s.state.switches.contains("dam_power"))
        XCTAssertTrue(s.questEvents.contains(.switchUsed(map: "map.ridgeline", id: "dam_power")))
    }
}

final class MetaGameTests: XCTestCase {
    var content: ContentDatabase { RaidSessionTests.content }

    func testFullLoopNewGameToExtraction() {
        var p = Profile.newGame(content: content)
        _ = MetaGame.boot(&p, content: content, now: 1000)
        XCTAssertEqual(p.quests["quest.mara_01"]?.state, .available)
        XCTAssertTrue(QuestEngine.accept("quest.mara_01", profile: &p, quests: Array(content.quests.values)))
        // Equip starter kit from stash.
        for (def, slot) in [("item.ak74n", EquipmentSlot.primary), ("item.rig_light", .rig), ("item.vest_aramid3", .armor), ("item.backpack_small", .backpack)] {
            let id = p.stash.items.first { $0.item.defId == def }!.item.id
            XCTAssertTrue(MetaGame.equipFromStash(id, slot: slot, profile: &p, content: content), def)
        }
        let ammo = p.stash.items.first { $0.item.defId == "item.545x39_ps" }!.item.id
        XCTAssertTrue(MetaGame.moveToLoadout(ammo, profile: &p, content: content))
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", seed: 7), inventory: p.loadout)
        s.ai = AISystem()
        s.player.place(at: s.state.extracts.first { $0.kind == .alwaysOpen }!.pos)
        for _ in 0..<(30 * 12) { s.tick(dt: 1.0 / 30, input: RaidInput()) }
        let (result, kept, lost) = s.finish()
        let ach = MetaGame.applyRaid(result: result, kept: kept, lost: lost, questEvents: s.questEvents, creditsSpent: 0, skills: s.skills, profile: &p, content: content, now: 2000)
        XCTAssertEqual(p.stats.survived, 1)
        XCTAssertTrue(ach.contains("first_extract"))
        let q = content.quests["quest.mara_01"]!
        XCTAssertTrue(QuestEngine.isReady(q, p))
        XCTAssertTrue(QuestEngine.complete(q, profile: &p, content: content, quests: Array(content.quests.values)))
        XCTAssertEqual(p.quests["quest.doc_01"]?.state, .available)
        // Save round trip of a real profile.
        let data = try! JSONEncoder().encode(SaveEnvelope(version: 1, savedAt: 0, profile: p))
        XCTAssertEqual(try SaveStore.decode(data), p)
    }

    func testDeathWithInsurance() {
        var p = Profile.newGame(content: content)
        let id = p.stash.items.first { $0.item.defId == "item.ak74n" }!.item.id
        _ = MetaGame.equipFromStash(id, slot: .primary, profile: &p, content: content)
        p.insured[id] = .premium
        var s = RaidSession(content: content, config: RaidConfig(mapId: "map.kessel", seed: 2), inventory: p.loadout)
        s.ai = AISystem()
        var rng = SeededRNG(seed: 1)
        s.world.update(0) { $0.health.damage(999, to: .thorax, rng: &rng) }
        s.tick(dt: 0.1, input: RaidInput())
        let (result, kept, lost) = s.finish()
        MetaGame.applyRaid(result: result, kept: kept, lost: lost, questEvents: [], creditsSpent: 0, skills: s.skills, profile: &p, content: content, now: 0)
        XCTAssertNil(p.loadout.equipment[.primary]); XCTAssertNotNil(p.loadout.equipment[.pouch])
        XCTAssertEqual(p.stats.deaths, 1)
        XCTAssertLessThanOrEqual(p.claims.count, 1)
    }

    func testAllQuestsReachableWithoutContradictions() {
        // Every quest must be unlockable by completing its prerequisites (no cycles / dangling requirements).
        let qs = content.quests
        var done = Set<String>(), changed = true
        while changed {
            changed = false
            for q in qs.values where !done.contains(q.id) && (q.requires ?? []).allSatisfy(done.contains) { done.insert(q.id); changed = true }
        }
        XCTAssertEqual(done.count, qs.count)
        XCTAssertGreaterThanOrEqual(qs.count, 40)
        XCTAssertGreaterThanOrEqual(content.weapons.count, 25)
        XCTAssertEqual(content.maps.count, 6); XCTAssertEqual(content.cutscenes.count, 8)
    }
}
