import XCTest
@testable import HollowCore

final class GunsmithCutsceneTests: XCTestCase {
    var content: ContentDatabase = {
        var db = ContentDatabase()
        db.setItemsForTesting(["m4", "brake", "rail", "grip", "scope", "can", "stockA"].map {
            ItemDefinition(id: $0, name: $0, shortName: $0, category: $0 == "m4" ? .weapon : .attachment, width: 1, height: 1, weightKg: 0.2, basePrice: 1000, rarity: .common) })
        db.setWeaponsForTesting([WeaponDefinition(id: "wpn.m4", itemId: "m4", weaponClass: .assaultRifle, caliber: "5.56", fireRateRPM: 800, fireModes: [.auto],
            muzzleVelocity: 900, recoilVertical: 100, recoilHorizontal: 200, ergonomics: 50, accuracyMOA: 3, effectiveRange: 400, magazineCapacity: 30,
            slots: ["muzzle", "handguard", "stock", "optic"], mount: "ar15")])
        db.setAttachmentsForTesting([
            AttachmentDefinition(id: "a.brake", itemId: "brake", name: "Brake", slot: "muzzle", fits: ["ar15"], provides: nil, conflicts: nil, mods: .init(recoil: -0.1, ergonomics: -2), weightKg: 0.1),
            AttachmentDefinition(id: "a.can", itemId: "can", name: "Can", slot: "muzzle", fits: ["ar15"], provides: nil, conflicts: nil, mods: .init(recoil: -0.05, velocity: 0.02, suppressor: true), weightKg: 0.4),
            AttachmentDefinition(id: "a.rail", itemId: "rail", name: "Rail", slot: "handguard", fits: ["ar15"], provides: ["foregrip", "tactical"], conflicts: nil, mods: .init(ergonomics: 4), weightKg: 0.3),
            AttachmentDefinition(id: "a.grip", itemId: "grip", name: "Grip", slot: "foregrip", fits: ["picatinny"], provides: nil, conflicts: ["a.stock"], mods: .init(recoil: -0.04, ergonomics: 3), weightKg: 0.1),
            AttachmentDefinition(id: "a.stock", itemId: "stockA", name: "Stock", slot: "stock", fits: ["ar15"], provides: nil, conflicts: nil, mods: .init(recoil: -0.2), weightKg: 0.3),
            AttachmentDefinition(id: "a.scope", itemId: "scope", name: "Scope", slot: "optic", fits: ["picatinny"], provides: nil, conflicts: nil, mods: .init(zoom: 4), weightKg: 0.5),
        ])
        return db
    }()

    func testAttachChangesStatsAndProvidesSlots() throws {
        var gun = ItemInstance(defId: "m4")
        XCTAssertThrowsError(try Gunsmith.attach(ItemInstance(defId: "grip"), to: &gun, content: content))   // no foregrip slot yet
        _ = try Gunsmith.attach(ItemInstance(defId: "rail"), to: &gun, content: content)
        _ = try Gunsmith.attach(ItemInstance(defId: "grip"), to: &gun, content: content)
        _ = try Gunsmith.attach(ItemInstance(defId: "brake"), to: &gun, content: content)
        _ = try Gunsmith.attach(ItemInstance(defId: "scope"), to: &gun, content: content)
        let b = Gunsmith.build(gun, content: content)!
        XCTAssertEqual(b.def.recoilVertical, 100 * (1 - 0.14), accuracy: 0.001)
        XCTAssertEqual(b.def.ergonomics, 55)
        XCTAssertEqual(b.zoom, 4)
        // Swapping the muzzle returns the old one.
        let removed = try Gunsmith.attach(ItemInstance(defId: "can"), to: &gun, content: content)
        XCTAssertEqual(removed.map(\.defId), ["brake"])
        XCTAssertTrue(Gunsmith.build(gun, content: content)!.suppressed)
    }

    func testConflictAndPruning() throws {
        var gun = ItemInstance(defId: "m4")
        _ = try Gunsmith.attach(ItemInstance(defId: "rail"), to: &gun, content: content)
        _ = try Gunsmith.attach(ItemInstance(defId: "grip"), to: &gun, content: content)
        XCTAssertThrowsError(try Gunsmith.attach(ItemInstance(defId: "stockA"), to: &gun, content: content)) {
            guard case GunsmithError.conflict = $0 else { return XCTFail() }
        }
        let removed = Gunsmith.detach(slot: "handguard", from: &gun, content: content)
        XCTAssertEqual(Set(removed.map(\.defId)), ["rail", "grip"])
    }

    func testMissingParts() throws {
        var gun = ItemInstance(defId: "m4")
        _ = try Gunsmith.attach(ItemInstance(defId: "brake"), to: &gun, content: content)
        _ = try Gunsmith.attach(ItemInstance(defId: "stockA"), to: &gun, content: content)
        var stash = ItemGrid(width: 5, height: 5); stash.add(ItemInstance(defId: "brake"), content)
        XCTAssertEqual(Gunsmith.missingParts(preset: gun, stash: stash), ["stockA"])
    }

    func testCutsceneEvaluation() {
        let c = CutsceneDefinition(id: "x", title: "X", duration: 10, letterbox: true, environment: "night_sea",
            camera: [CameraKey(t: 0, pos: Vec3(0, 0, 0), lookAt: Vec3(0, 0, -1), fov: 60, ease: nil, shake: nil),
                     CameraKey(t: 10, pos: Vec3(10, 0, 0), lookAt: Vec3(0, 0, -1), fov: 40, ease: .linear, shake: nil)],
            actors: [CutsceneActor(id: "h", kind: "helicopter", color: nil, size: nil, armband: nil, keys: [ActorKey(t: 0, pos: .zero, yaw: 0, pose: nil, ease: nil), ActorKey(t: 4, pos: Vec3(0, 0, -40), yaw: nil, pose: nil, ease: nil)])],
            events: [CutsceneEvent(t: 2, type: "subtitle", duration: 2, speaker: "Pilot", text: "Hold on"),
                     CutsceneEvent(t: 6, type: "slowmo", duration: 1, value: 0.3),
                     CutsceneEvent(t: 8, type: "fade", duration: 1, value: 1)], music: nil)
        let e = CutsceneEvaluator(c)
        XCTAssertEqual(e.camera(at: 5).pos.x, 5, accuracy: 1e-9)
        XCTAssertEqual(e.camera(at: 5).fov, 50, accuracy: 1e-9)
        XCTAssertEqual(e.camera(at: 99).pos.x, 10)
        XCTAssertEqual(e.actor(c.actors![0], at: 2).pos.z, -20, accuracy: 1e-9)
        XCTAssertEqual(e.subtitle(at: 3)?.speaker, "Pilot"); XCTAssertNil(e.subtitle(at: 4.5))
        XCTAssertEqual(e.timeScale(at: 6.5), 0.3); XCTAssertEqual(e.timeScale(at: 7.5), 1)
        XCTAssertEqual(e.fade(at: 0), 1); XCTAssertEqual(e.fade(at: 5), 0); XCTAssertEqual(e.fade(at: 8.5), 0.5, accuracy: 1e-9); XCTAssertEqual(e.fade(at: 9.5), 1)
        XCTAssertEqual(e.events(from: 1, to: 2).count, 1)
        XCTAssertEqual(Ease.outBack.apply(1), 1, accuracy: 1e-9)
    }
}
