import Foundation
import Observation
import HollowCore

/// One live raid (or training session). Owns the Core simulation and turns input into actions.
@MainActor
@Observable
final class RaidController {
    let content: ContentDatabase
    @ObservationIgnored let audio: GameAudio
    var settings: Settings

    // Simulation
    @ObservationIgnored var world: CombatWorld
    @ObservationIgnored var blocks: [MapBlock]
    @ObservationIgnored private var colliders: [Collider]
    var player = PlayerMovement()
    var weapons: [WeaponState] = []
    var currentWeapon = 0
    @ObservationIgnored var spareMags: [String: [Magazine]] = [:]   // by weapon id
    var ads = false
    var frameStats = FrameStats()

    // Input accumulators (touch / controller / keyboard)
    @ObservationIgnored var touchMove: Vec2 = .zero
    @ObservationIgnored var pendingLook: Vec2 = .zero
    @ObservationIgnored var triggerDown = false
    @ObservationIgnored var crouchRequested = false
    @ObservationIgnored var jumpRequested = false
    @ObservationIgnored let hardware = HardwareInput()

    // Presentation state read by HUD / renderer
    enum Marker { case penetrated, blocked, kill }
    var hitMarker: (kind: Marker, time: Double)?
    var damageFlash: Double = 0
    var message: (text: String, time: Double)?
    var time: Double = 0
    @ObservationIgnored var muzzleFlashTime: Double = -1
    @ObservationIgnored var pendingImpacts: [Vec3] = []
    @ObservationIgnored var viewKick: Double = 0
    @ObservationIgnored private var footstepTimer = 0.0
    @ObservationIgnored private var adsBlend = 0.0
    var adsAmount: Double { adsBlend }

    init(content: ContentDatabase, audio: GameAudio, settings: Settings) {
        self.content = content; self.audio = audio; self.settings = settings
        blocks = TestArena.blocks()
        colliders = blocks.colliders
        world = CombatWorld(content: content, seed: UInt64(Date().timeIntervalSince1970))
        world.colliders = colliders
        world.spawn(.player, faction: .player, name: "Ghostline", at: Vec3(0, 0, 6), id: CombatWorld.playerId)
        player.place(at: Vec3(0, 0, 6))
        for (i, p) in TestArena.dummyPositions.enumerated() {
            let id = world.spawn(.dummy, faction: .neutral, name: "Dummy \(i + 1)", at: p)
            if i % 2 == 1, let vest = content.armor["armor.vest_aramid3"] { world.update(id) { $0.armor = ArmorPiece(def: vest) } }
        }
        for wid in ["wpn.ak74n", "wpn.glock17"] { if let def = content.weapons[wid] { equip(def) } }
        if weapons.isEmpty { equip(Self.fallbackWeapon) }
    }

    static let fallbackWeapon = WeaponDefinition(id: "wpn.fallback", itemId: "item.ak74n", weaponClass: .assaultRifle, caliber: "5.45x39",
        fireRateRPM: 600, fireModes: [.auto, .single], muzzleVelocity: 880, recoilVertical: 140, recoilHorizontal: 300,
        ergonomics: 45, accuracyMOA: 3.5, effectiveRange: 300, magazineCapacity: 30)

    private func defaultAmmo(for caliber: String) -> String {
        content.ammo.values.filter { $0.caliber == caliber }.sorted { $0.penetration < $1.penetration }.first?.id ?? "ammo.unknown"
    }

    private func fullMag(_ def: WeaponDefinition) -> Magazine {
        var m = Magazine(capacity: def.magazineCapacity); m.load(defaultAmmo(for: def.caliber), count: def.magazineCapacity); return m
    }

    private func equip(_ def: WeaponDefinition) {
        weapons.append(WeaponState(def: def, magazine: fullMag(def), seed: UInt64(weapons.count + 7)))
        spareMags[def.id] = (0..<4).map { _ in fullMag(def) }
    }

    var weapon: WeaponState? { weapons.indices.contains(currentWeapon) ? weapons[currentWeapon] : nil }
    var playerActor: Actor? { world.player }

    // MARK: actions
    func reload() {
        guard weapons.indices.contains(currentWeapon) else { return }
        let id = weapons[currentWeapon].def.id
        guard var mags = spareMags[id], !mags.isEmpty, !weapons[currentWeapon].isReloading else { flash("No spare magazines"); return }
        mags.sort { $0.count > $1.count }
        let fresh = mags.removeFirst()
        if let old = weapons[currentWeapon].beginReload(with: fresh), old.count > 0 { mags.append(old) }
        spareMags[id] = mags
        audio.play(.reload, at: listener, volume: 0.6)
    }

    func checkMag() {
        guard let w = weapon else { return }
        let n = w.magazine?.count ?? 0, cap = w.magazine?.capacity ?? 1
        let f = Double(n) / Double(cap)
        flash(n == 0 ? "Empty" : f > 0.9 ? "Full" : f > 0.5 ? "More than half" : f > 0.2 ? "Less than half" : "Almost empty")
    }

    func switchWeapon() {
        guard weapons.count > 1 else { return }
        currentWeapon = (currentWeapon + 1) % weapons.count
        audio.play(.click, at: listener)
    }

    func toggleFireMode() {
        guard weapons.indices.contains(currentWeapon) else { return }
        let modes = weapons[currentWeapon].def.fireModes
        guard modes.count > 1, let i = modes.firstIndex(of: weapons[currentWeapon].fireMode) else { return }
        weapons[currentWeapon].fireMode = modes[(i + 1) % modes.count]
        audio.play(.click, at: listener)
        flash(weapons[currentWeapon].fireMode.rawValue.uppercased())
    }

    func flash(_ text: String) { message = (text, time) }

    private var listener: Vec3 { player.position + Vec3(0, player.eyeHeight, 0) }

    /// Aim direction including recoil offset.
    var aimDirection: Vec3 {
        let r = weapon?.recoil ?? .zero
        let yaw = player.yaw - r.x, pitch = player.pitch + r.y
        return Vec3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
    }

    // MARK: frame
    func tick(dt: Double) {
        time += dt
        frameStats.add(frameTime: dt)
        let hw = hardware.poll(dt: dt)
        if hw.fire { triggerDown = true } else if hw.fireReleased { triggerDown = false }
        if hw.ads { ads.toggle() }
        if hw.reload { reload() }
        if hw.swap { switchWeapon() }

        var move = touchMove
        if hw.move.length > move.length { move = hw.move }
        let sens = settings.lookSensitivity * (ads ? settings.adsSensitivity : 1)
        let look = Vec2((pendingLook.x + hw.look.x) * sens, (pendingLook.y + hw.look.y) * sens)

        let health = world.player?.health ?? Health()
        player.canSprint = health.canSprint && !ads
        player.injurySpeedFactor = health.canSprint ? 1 : 0.55
        let input = MovementInput(move: move, lookDelta: look, sprint: hw.sprint && !ads,
                                  crouchToggled: crouchRequested || hw.crouch, jump: jumpRequested || hw.jump, slowWalk: hw.slowWalk)
        pendingLook = .zero; crouchRequested = false; jumpRequested = false
        let alive = world.player?.alive ?? false
        if alive { player.step(input, dt: dt, colliders: colliders) }
        world.update(CombatWorld.playerId) { $0.position = player.position; $0.crouched = player.stance != .standing }

        adsBlend += ((ads ? 1 : 0) - adsBlend) * min(1, dt * 12)

        // Weapon
        if alive, weapons.indices.contains(currentWeapon) {
            let wasReloading = weapons[currentWeapon].isReloading
            let firing = triggerDown && !player.isSprinting
            if firing, weapons[currentWeapon].roundsAvailable == 0, !wasReloading {
                if triggerDown { audio.play(.empty, at: listener, volume: 0.5); triggerDown = false }
            }
            if let ammo = weapons[currentWeapon].update(dt: dt, triggerDown: firing) {
                let w = weapons[currentWeapon]
                let muzzle = listener + aimDirection * 0.6
                let sway = health.swayMultiplier
                world.fire(shooter: CombatWorld.playerId, origin: listener, direction: aimDirection, ammoId: ammo,
                           muzzleVelocity: w.def.muzzleVelocity, spread: w.spread(ads: ads) * sway)
                audio.play(w.def.weaponClass == .pistol ? .pistol : .rifle, at: muzzle, volume: 1)
                muzzleFlashTime = time
                viewKick = min(1, viewKick + 0.35)
                // Part of the recoil becomes permanent muzzle climb.
                pendingLook.y -= w.def.recoilVertical / 100_000 * 0.9 * (ads ? 0.8 : 1)
            }
            if wasReloading && !weapons[currentWeapon].isReloading { audio.play(.reload, at: listener, volume: 0.5) }
        }
        viewKick = max(0, viewKick - dt * 6)

        // Footsteps
        let speed = player.velocity.horizontalLength
        if player.onGround && speed > 0.5 {
            footstepTimer -= dt * speed / 1.6
            if footstepTimer <= 0 {
                footstepTimer = 1
                audio.play(.footstep, at: player.position, volume: player.stance == .standing ? (player.isSprinting ? 0.9 : 0.5) : 0.25)
            }
        }

        world.step(dt: dt)
        world.resetDummies(after: 4)
        for e in world.drainEvents() { handle(e) }

        damageFlash = max(0, damageFlash - dt * 1.5)
        audio.setListener(position: listener, yaw: player.yaw, pitch: player.pitch)
    }

    private func handle(_ e: CombatEvent) {
        switch e {
        case let .hit(target, shooter, _, outcome, _, at):
            if shooter == CombatWorld.playerId {
                hitMarker = (outcome == .blocked ? .blocked : .penetrated, time)
                audio.play(.hitmarker, at: listener, volume: 0.5, pitchVariance: 0)
            }
            if target == CombatWorld.playerId { damageFlash = 1 }
            pendingImpacts.append(at)
        case let .kill(target, shooter, part, _):
            if shooter == CombatWorld.playerId {
                hitMarker = (.kill, time)
                flash("\(world.actors[target]?.name ?? "Target") down · \(part.rawValue)")
            }
        case let .impact(at, _):
            pendingImpacts.append(at)
            let occluded = !world.lineOfSight(from: listener, to: at + Vec3(0, 0.05, 0))
            audio.play(.impact, at: at, volume: 0.6, occluded: occluded)
        case .shot: break
        }
        if pendingImpacts.count > 32 { pendingImpacts.removeFirst(pendingImpacts.count - 32) }
    }
}
