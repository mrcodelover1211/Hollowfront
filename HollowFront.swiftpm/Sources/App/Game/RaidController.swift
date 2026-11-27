import Foundation
import Observation
import HollowCore

/// App-side wrapper around a Core `RaidSession`: merges input, plays sounds, exposes HUD state.
@MainActor
@Observable
final class RaidController {
    @ObservationIgnored var session: RaidSession
    @ObservationIgnored unowned let app: AppModel
    var content: ContentDatabase { session.content }
    var settings: GameSettings { app.settings }

    // Input accumulators
    @ObservationIgnored var touchMove: Vec2 = .zero
    @ObservationIgnored var pendingLook: Vec2 = .zero
    @ObservationIgnored var triggerDown = false
    @ObservationIgnored var crouchRequested = false
    @ObservationIgnored var proneRequested = false
    @ObservationIgnored var jumpRequested = false
    @ObservationIgnored var slowWalk = false
    @ObservationIgnored let hardware = HardwareInput()
    @ObservationIgnored let gyro = GyroAim()

    // UI state
    var ads = false
    var lean = 0.0
    var flashlight = false
    var paused = false
    enum Overlay: Equatable { case none, inventory, loot(Int), map, health }
    var overlay: Overlay = .none
    var frameStats = FrameStats()
    enum Marker { case penetrated, blocked, kill }
    var hitMarker: (kind: Marker, time: Double)?
    var damageFlash = 0.0
    var message: (text: String, time: Double)?
    var time = 0.0
    var interactLabel: String?
    var finished = false
    @ObservationIgnored var muzzleFlashTime = -1.0
    @ObservationIgnored var pendingImpacts: [Vec3] = []
    @ObservationIgnored var pendingExplosions: [(Vec3, GrenadeDefinition.Kind)] = []
    @ObservationIgnored var viewKick = 0.0
    @ObservationIgnored private var adsBlend = 0.0
    @ObservationIgnored private var endTimer = 0.0
    @ObservationIgnored private var hudTick = 0.0
    var adsAmount: Double { adsBlend }

    // Snapshots for SwiftUI (refreshed ~10×/s so the HUD doesn't re-render every frame)
    var hud = HUDSnapshot()

    init(session: RaidSession, app: AppModel) {
        self.session = session
        self.app = app
        gyro.enabled = app.settings.gyroAim
        if session.state.mode != .training { flash(session.map.name.uppercased() + " · " + session.state.timeOfDay.rawValue.uppercased()) }
    }

    func flash(_ text: String) { message = (text, time) }

    // MARK: actions (buttons)
    func reload() { session.reload() }
    func checkMag() { flash(session.magazineEstimate()) }
    func switchWeapon() { session.switchWeapon() }
    func toggleFireMode() { session.toggleFireMode() }
    func quickHeal() { session.quickHeal() }
    func grenade() { session.throwGrenade() }
    func toggleFlashlight() { flashlight.toggle(); app.audio.play(.click, at: listener, volume: 0.3) }
    func interact() {
        if let id = session.interact() { overlay = .loot(id); triggerDown = false }
    }
    func toggleInventory() { overlay = overlay == .inventory ? .none : .inventory; triggerDown = false }
    func toggleMap() { overlay = overlay == .map ? .none : .map }
    func setLean(_ v: Double) { lean = lean == v ? 0 : v }

    var listener: Vec3 { session.player.position + Vec3(0, session.player.eyeHeight, 0) }

    // MARK: frame
    func tick(dt: Double) {
        guard !paused else { return }
        time += dt
        frameStats.add(frameTime: dt)
        let hw = hardware.poll(dt: dt)
        if overlay == .none {
            if hw.fire { triggerDown = true } else if hw.fireReleased { triggerDown = false }
            if hw.ads { ads.toggle() }
            if hw.reload { reload() }
            if hw.swap { switchWeapon() }
            if hw.interact { interact() }
            if hw.meds { quickHeal() }
        }
        if hw.inventory { toggleInventory() }

        var move = touchMove
        if hw.move.length > move.length { move = hw.move }
        let sens = settings.lookSensitivity * (ads ? settings.adsSensitivity : 1) / max(1, (session.activeBuild?.zoom ?? 1) * adsBlend + (1 - adsBlend))
        var look = Vec2((pendingLook.x + hw.look.x) * sens, (pendingLook.y + hw.look.y) * sens * (settings.invertY ? -1 : 1))
        if settings.gyroAim { let g = gyro.consume(); look.x += g.x * settings.gyroSensitivity; look.y += g.y * settings.gyroSensitivity }
        pendingLook = .zero
        if overlay != .none { move = .zero; look = .zero; triggerDown = false }

        var mi = MovementInput(move: move, lookDelta: look, sprint: hw.sprint && !ads, crouchToggled: crouchRequested || hw.crouch,
                               jump: jumpRequested || hw.jump, slowWalk: slowWalk || hw.slowWalk)
        if proneRequested { session.player.setStance(session.player.stance == .prone ? .standing : .prone); mi.crouchToggled = false }
        crouchRequested = false; jumpRequested = false; proneRequested = false

        let input = RaidInput(move: mi, trigger: triggerDown, ads: ads, lean: lean, flashlight: flashlight)
        session.tick(dt: dt, input: input)
        adsBlend += ((ads ? 1 : 0) - adsBlend) * min(1, dt * 12)
        viewKick = max(0, viewKick - dt * 6)
        damageFlash = max(0, damageFlash - dt * 1.5)
        handleNotices()
        app.audio.setListener(position: listener, yaw: session.player.yaw, pitch: session.player.pitch)

        hudTick -= dt
        if hudTick <= 0 {
            hudTick = 0.1
            hud = HUDSnapshot(session: session)
            interactLabel = session.nearestInteractable()?.1
        }
        if session.state.outcome != .inProgress && !finished {
            endTimer += dt
            if endTimer > (session.state.outcome == .extracted ? 1.0 : 3.0) { finished = true; app.finishRaid() }
        }
    }

    private func handleNotices() {
        for n in session.notices {
            switch n {
            case let .message(t): flash(t)
            case let .hitMarker(outcome, kill):
                hitMarker = (kill ? .kill : (outcome == .blocked ? .blocked : .penetrated), time)
                app.audio.play(.hitmarker, at: listener, volume: 0.5, pitchVariance: 0)
            case let .playerHit(_, dmg): damageFlash = min(1, damageFlash + dmg / 30)
            case let .explosion(at, kind):
                pendingExplosions.append((at, kind))
                app.audio.play(kind == .smoke ? .impact : .rifle, at: at, volume: kind == .smoke ? 0.4 : 1.6,
                               occluded: !session.world.lineOfSight(from: listener, to: at + Vec3(0, 0.5, 0)), pitchVariance: 0.2)
            case let .blinded(s): flash(String(format: "Blinded %.0fs", s))
            case let .extracted(id): flash("Extracted — \(session.map.extracts.first { $0.id == id }?.name ?? "")")
            case .died: flash("KILLED IN ACTION")
            case let .questProgress(t): flash("Quest: \(t)")
            case let .sound(name, at):
                let occluded = (at - listener).length > 3 && !session.world.lineOfSight(from: listener, to: at + Vec3(0, 0.3, 0))
                switch name {
                case "rifle": app.audio.play(.rifle, at: at, occluded: occluded); markShot(at)
                case "pistol": app.audio.play(.pistol, at: at, occluded: occluded); markShot(at)
                case "suppressed": app.audio.play(.pistol, at: at, volume: 0.25, occluded: occluded); markShot(at)
                case "reload": app.audio.play(.reload, at: at, volume: 0.6)
                case "click": app.audio.play(.click, at: at, volume: 0.4)
                case "door": app.audio.play(.door, at: at, occluded: occluded)
                case "step": app.audio.play(.footstep, at: at, volume: 0.45)
                case "step_run": app.audio.play(.footstep, at: at, volume: 0.8)
                case "ai_rifle": app.audio.play(.rifle, at: at, volume: 0.9, occluded: occluded)
                case "ai_pistol": app.audio.play(.pistol, at: at, volume: 0.9, occluded: occluded)
                default:
                    if name.hasPrefix("impact") { pendingImpacts.append(at); app.audio.play(.impact, at: at, volume: 0.5, occluded: occluded) }
                }
            }
        }
        session.notices.removeAll(keepingCapacity: true)
        if pendingImpacts.count > 32 { pendingImpacts.removeFirst(pendingImpacts.count - 32) }
    }

    private func markShot(_ at: Vec3) {
        if (at - listener).length < 2 { muzzleFlashTime = time; viewKick = min(1, viewKick + 0.35) }
    }
}

/// Throttled copy of everything the SwiftUI HUD needs.
struct HUDSnapshot {
    var health = Health()
    var stamina = 1.0
    var exhausted = false
    var stance = "STAND"
    var weaponName = ""
    var fireMode = ""
    var reloading = false
    var carriedAmmo = 0
    var raidTime = ""
    var extractText: String?
    var extracts: [(name: String, status: String, distance: Int)] = []
    var compass = 0.0
    var weight = 0.0
    var overweight = false
    var usingMed: String?
    var blind = 0.0
    var outcome: RaidOutcome = .inProgress
    var bleeding = false
    var training = false

    init() {}
    @MainActor init(session s: RaidSession) {
        health = s.playerActor?.health ?? Health()
        stamina = s.player.stamina / max(1, s.player.tuning.maxStamina)
        exhausted = s.player.exhausted
        stance = s.player.stance == .prone ? "PRONE" : s.player.stance == .crouching ? "CROUCH" : (s.player.isSprinting ? "SPRINT" : "STAND")
        if let w = s.activeWeapon {
            weaponName = s.content.items[w.def.itemId]?.shortName ?? w.def.id
            fireMode = w.fireMode.rawValue.uppercased()
            reloading = w.isReloading
            carriedAmmo = s.carriedAmmo(w.def.caliber)
        }
        let r = Int(s.state.remaining)
        raidTime = String(format: "%02d:%02d", r / 60, r % 60)
        if let p = s.state.extractProgress { extractText = String(format: "EXTRACTING  %.1f", p.remaining) }
        let inv = s.inventory
        extracts = s.state.extracts.map { e in
            let st: String
            switch s.state.availability(e, hasItem: { inv.count(of: $0) > 0 }, wearingBackpack: inv.equipment[.backpack] != nil) {
            case .open: st = "OPEN"
            case .mayBeAvailable: st = "MAY BE AVAILABLE"
            case let .needsPayment(c): st = "PAY \(c) VC"
            case let .needsItem(i): st = "NEEDS \(s.content.items[i]?.shortName ?? i)"
            case .needsSwitch: st = "NEEDS POWER"
            case .noBackpack: st = "NO BACKPACK"
            case .departed: st = "DEPARTED"
            case .closed: st = "CLOSED"
            }
            return (e.name, st, Int((e.pos - s.player.position).horizontalLength))
        }
        compass = s.player.yaw
        weight = s.weight
        overweight = s.encumbrance == .overweight
        usingMed = s.medUse.flatMap { u in s.inventory.allItems.first { $0.id == u.itemId }.flatMap { s.content.items[$0.defId]?.shortName } }
        blind = s.blindTime
        outcome = s.state.outcome
        bleeding = health.bleeding
        training = s.state.mode == .training
    }
}
