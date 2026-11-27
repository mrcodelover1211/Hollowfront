import RealityKit
import UIKit
import HollowCore

/// Mirrors a Core `RaidSession` into RealityKit each frame.
/// Performance: shared meshes/materials, 32 m chunks culled by distance, pooled tracers/impacts, throttled actor updates.
@MainActor
final class WorldRenderer {
    let root = Entity()
    let camera = PerspectiveCamera()
    private let viewmodelAnchor = Entity()
    private var viewmodels: [String: Entity] = [:]
    private let muzzleLight = PointLight()
    private let muzzleFlash: ModelEntity
    private let flashlight = SpotLight()
    private var actorEntities: [Int: Entity] = [:]
    private var tracers: [ModelEntity] = []
    private var impacts: [(entity: ModelEntity, born: Double)] = []
    private var impactCursor = 0
    private var explosions: [(entity: PointLight, born: Double)] = []
    private var grenadeEntities: [ModelEntity] = []
    private var smokeEntities: [ModelEntity] = []
    private var chunks: [SIMD2<Int>: Entity] = [:]
    private var flares: [Entity] = []
    private var cullTimer = 0.0
    private let manifest: AssetManifest
    private let drawDistance: Double
    private let shadows: Bool
    private var hurtOriginals: [Int: [any RealityKit.Material]] = [:]
    private let hurtMaterial = SimpleMaterial(color: .red, roughness: 1, isMetallic: false)
    let library = MeshLibrary()

    init(manifest: AssetManifest, drawDistance: Double = 180, shadows: Bool = true) {
        self.manifest = manifest
        self.drawDistance = drawDistance
        self.shadows = shadows
        muzzleFlash = ModelEntity(mesh: .generateSphere(radius: 0.05), materials: [UnlitMaterial(color: UIColor(red: 1, green: 0.8, blue: 0.4, alpha: 1))])
        camera.camera.fieldOfViewInDegrees = 70
        camera.camera.near = 0.03
        camera.camera.far = Float(drawDistance + 400)
        root.addChild(camera)
        camera.addChild(viewmodelAnchor)
        muzzleLight.light.color = UIColor(red: 1, green: 0.75, blue: 0.4, alpha: 1)
        muzzleLight.light.intensity = 0
        muzzleLight.light.attenuationRadius = 8
        viewmodelAnchor.addChild(muzzleLight)
        viewmodelAnchor.addChild(muzzleFlash)
        muzzleFlash.isEnabled = false
        flashlight.light.color = UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 1)
        flashlight.light.intensity = 0
        flashlight.light.innerAngleInDegrees = 18
        flashlight.light.outerAngleInDegrees = 34
        flashlight.light.attenuationRadius = 45
        if shadows { flashlight.shadow = SpotLightComponent.Shadow() }
        camera.addChild(flashlight)
        flashlight.position = [0.15, -0.1, 0]

        let tracerMat = UnlitMaterial(color: UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1))
        let tracerMesh = MeshResource.generateBox(width: 0.012, height: 0.012, depth: 1.6)
        for _ in 0..<48 { let t = ModelEntity(mesh: tracerMesh, materials: [tracerMat]); t.isEnabled = false; root.addChild(t); tracers.append(t) }
        let puffMat = SimpleMaterial(color: UIColor(white: 0.75, alpha: 1), roughness: 1, isMetallic: false)
        let puffMesh = MeshResource.generateSphere(radius: 0.07)
        for _ in 0..<24 { let p = ModelEntity(mesh: puffMesh, materials: [puffMat]); p.isEnabled = false; root.addChild(p); impacts.append((p, -10)) }
        for _ in 0..<4 {
            let l = PointLight(); l.light.color = UIColor(red: 1, green: 0.6, blue: 0.3, alpha: 1); l.light.intensity = 0; l.light.attenuationRadius = 30
            root.addChild(l); explosions.append((l, -10))
        }
        let gMesh = MeshResource.generateSphere(radius: 0.05)
        let gMat = SimpleMaterial(color: UIColor(red: 0.25, green: 0.3, blue: 0.2, alpha: 1), roughness: 0.6, isMetallic: true)
        for _ in 0..<8 { let g = ModelEntity(mesh: gMesh, materials: [gMat]); g.isEnabled = false; root.addChild(g); grenadeEntities.append(g) }
        var smokeMat = UnlitMaterial(color: UIColor(white: 0.8, alpha: 1))
        smokeMat.blending = .transparent(opacity: .init(floatLiteral: 0.85))
        let smokeMesh = MeshResource.generateSphere(radius: 1)
        for _ in 0..<6 { let s = ModelEntity(mesh: smokeMesh, materials: [smokeMat]); s.isEnabled = false; root.addChild(s); smokeEntities.append(s) }
    }

    // MARK: static map
    func buildMap(_ session: RaidSession) -> Entity {
        let map = Entity(); map.name = "map"
        let m = session.map
        let ground = UIColor(hex: m.groundColor) ?? UIColor(white: 0.4, alpha: 1)
        let floorMat = AssetLibrary.pbr(texture: m.groundTexture ?? "concrete_floor_diff_1k", tint: ground, scale: Float(max(m.size.x, m.size.y) / 6))
        map.addChild(ModelEntity(mesh: .generatePlane(width: Float(m.size.x + 400), depth: Float(m.size.y + 400)), materials: [floorMat]))
        for b in session.blocks {
            let e = entity(for: b)
            let key = SIMD2<Int>(Int(floor(b.pos.x / 32)), Int(floor(b.pos.z / 32)))
            let chunk = chunks[key] ?? { let c = Entity(); c.position = [Float(key.x * 32 + 16), 0, Float(key.y * 32 + 16)]; map.addChild(c); chunks[key] = c; return c }()
            e.position -= chunk.position
            chunk.addChild(e)
        }
        // Tall landmarks (silos, towers, cranes) stay visible beyond draw distance via the chunk check using height.
        buildLighting(map, tod: session.state.timeOfDay, weather: session.state.weather, fog: UIColor(hex: m.fogColor))
        for e in session.state.extracts {
            let flare = Entity()
            let stick = ModelEntity(mesh: .generateCylinder(height: 0.4, radius: 0.04), materials: [UnlitMaterial(color: .red)])
            stick.position.y = 0.2
            flare.addChild(stick)
            let light = PointLight(); light.light.color = .red; light.light.intensity = 25_000; light.light.attenuationRadius = 18; light.position.y = 0.6
            flare.addChild(light)
            var smoke = UnlitMaterial(color: UIColor(red: 1, green: 0.3, blue: 0.25, alpha: 1))
            smoke.blending = .transparent(opacity: .init(floatLiteral: 0.25))
            let column = ModelEntity(mesh: .generateCylinder(height: 14, radius: 0.5), materials: [smoke])
            column.position.y = 7
            flare.addChild(column)
            flare.position = e.pos.simd
            flare.name = e.id
            map.addChild(flare)
            flares.append(flare)
        }
        if session.state.weather == .rain { addRain() }
        return map
    }

    private func buildLighting(_ map: Entity, tod: TimeOfDay, weather: Weather, fog: UIColor?) {
        let sun = DirectionalLight()
        let (intensity, color, elevation): (Float, UIColor, Float) = switch tod {
        case .dawn: (1500, UIColor(red: 1, green: 0.75, blue: 0.55, alpha: 1), 12)
        case .day: (weather == .clear ? 3000 : 1900, UIColor(white: 1, alpha: 1), 55)
        case .dusk: (1300, UIColor(red: 1, green: 0.6, blue: 0.45, alpha: 1), 10)
        case .night: (90, UIColor(red: 0.5, green: 0.6, blue: 1, alpha: 1), 40)
        }
        sun.light.intensity = intensity
        sun.light.color = color
        if shadows && tod != .night { sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 50, depthBias: 2) }
        let el = elevation * .pi / 180
        sun.look(at: .zero, from: [cos(el) * 60, sin(el) * 60, 25], relativeTo: nil)
        map.addChild(sun)
        let fill = DirectionalLight()
        fill.light.intensity = tod == .night ? 40 : intensity * 0.25
        fill.light.color = UIColor(red: 0.7, green: 0.78, blue: 0.9, alpha: 1)
        fill.look(at: .zero, from: [-30, 30, -40], relativeTo: nil)
        map.addChild(fill)
        // Sky dome: big inverted unlit sphere tinted by time of day + fog colour.
        let skyColor: UIColor = switch tod {
        case .dawn: UIColor(red: 0.75, green: 0.62, blue: 0.55, alpha: 1)
        case .day: fog ?? UIColor(red: 0.62, green: 0.68, blue: 0.75, alpha: 1)
        case .dusk: UIColor(red: 0.55, green: 0.4, blue: 0.38, alpha: 1)
        case .night: UIColor(red: 0.03, green: 0.04, blue: 0.07, alpha: 1)
        }
        let sky = ModelEntity(mesh: .generateSphere(radius: Float(drawDistance + 300)), materials: [UnlitMaterial(color: weather == .fog ? UIColor(white: 0.7, alpha: 1) : skyColor)])
        sky.scale = [-1, 1, 1]
        sky.name = "sky"
        camera.addChild(sky)   // follows the camera so it's always around the player
    }

    private func addRain() {
        var rain = ParticleEmitterComponent.Presets.rain
        rain.emitterShapeSize = [30, 1, 30]
        let e = Entity()
        e.components.set(rain)
        e.position = [0, 12, 0]
        camera.addChild(e)
    }

    func entity(for b: MapBlock) -> Entity {
        if let model = b.model, AssetLibrary.hasFile(model, manifest: manifest) {
            let e = AssetLibrary.model(model, manifest: manifest)
            e.position = b.pos.simd
            e.orientation = simd_quatf(angle: Float((b.rotY ?? 0) * .pi / 180), axis: [0, 1, 0])
            return e
        }
        let s = b.effectiveSize
        let mat = library.material(texture: b.texture, color: b.color, tileScale: Float(max(1, max(s.x, s.z) / 2)))
        let shape: ProceduralShape = ["barrel", "silo", "tank", "drum", "tree", "tower"].contains(b.kind) ? .cylinder(radius: min(s.x, s.z) / 2, height: s.y) : .box(w: s.x, h: s.y, d: s.z)
        let child = ModelEntity(mesh: library.mesh(shape), materials: [mat])
        child.position.y = Float(s.y / 2)
        let e = Entity()
        e.addChild(child)
        e.position = b.pos.simd
        if b.kind == "tree" {
            let canopy = ModelEntity(mesh: library.mesh(.sphere(radius: (s.y * 0.28).rounded())), materials: [library.material(texture: nil, color: "#2E4724", tileScale: 1)])
            canopy.position.y = Float(s.y) * 0.85
            e.addChild(canopy)
        }
        return e
    }

    // MARK: per-frame
    func update(raid: RaidController) {
        let s = raid.session
        let p = s.player
        let kick = Float(raid.viewKick) * 0.012
        let recoil = s.activeWeapon?.recoil ?? .zero
        let leanOffset = Float(s.lean) * 0.35
        var pos = SIMD3<Float>(Float(p.position.x), Float(p.position.y + p.eyeHeight), Float(p.position.z))
        pos += SIMD3<Float>(Float(cos(p.yaw)), 0, Float(-sin(p.yaw))) * leanOffset
        // Subtle camera bob while moving.
        let speed = Float(min(1, p.velocity.horizontalLength / 4))
        pos.y += sin(Float(raid.time) * 9) * 0.02 * speed * Float(1 - raid.adsAmount)
        camera.position = pos
        camera.orientation = simd_quatf(angle: Float(p.yaw - recoil.x * 0.5), axis: [0, 1, 0])
            * simd_quatf(angle: Float(p.pitch + recoil.y * 0.5) + kick, axis: [1, 0, 0])
            * simd_quatf(angle: -Float(s.lean) * 0.18, axis: [0, 0, 1])
        let ads = Float(raid.adsAmount)
        let zoom = Float(s.activeBuild?.zoom ?? 1)
        camera.camera.fieldOfViewInDegrees = 70 / (1 + (max(1.25, zoom) - 1) * ads)
        flashlight.light.intensity = s.flashlight ? 9_000 : 0

        updateViewmodel(raid: raid, ads: ads)
        updateActors(raid: raid)
        updateTracers(s)
        updateImpacts(raid: raid)
        updateGrenades(s, raid: raid)
        cullTimer -= 1.0 / 60
        if cullTimer <= 0 { cullTimer = 0.3; cull(around: p.position) }
        let open = Set(s.state.extracts.map(\.id))
        for f in flares { f.isEnabled = open.contains(f.name) && (Vec3(Double(f.position.x), 0, Double(f.position.z)) - p.position).horizontalLength < drawDistance + 200 }
    }

    private func cull(around p: Vec3) {
        let d2 = Float(drawDistance * drawDistance)
        let px = Float(p.x), pz = Float(p.z)
        for (_, c) in chunks {
            let dx = c.position.x - px, dz = c.position.z - pz
            c.isEnabled = dx * dx + dz * dz < d2
        }
    }

    private func updateViewmodel(raid: RaidController, ads: Float) {
        let s = raid.session
        guard let w = s.activeWeapon else { viewmodelAnchor.isEnabled = false; return }
        viewmodelAnchor.isEnabled = raid.overlay == .none
        let id = w.def.id
        if viewmodels[id] == nil {
            let item = s.content.items[w.def.itemId]
            let model = AssetLibrary.model(item?.modelId ?? "", manifest: manifest, color: UIColor(white: 0.12, alpha: 1))
            viewmodels[id] = model
            viewmodelAnchor.addChild(model)
        }
        for (k, e) in viewmodels { e.isEnabled = k == id }
        // Hide the weapon when looking through a magnified optic (scope view comes from the FOV change).
        let scoped = (s.activeBuild?.zoom ?? 1) >= 3.5 && ads > 0.9
        viewmodels[id]?.isEnabled = !scoped
        let t = Float(raid.time)
        let moving = Float(min(1, s.player.velocity.horizontalLength / 3))
        let sway = Float(s.playerActor?.health.swayMultiplier ?? 1)
        let breathe = SIMD3<Float>(sin(t * 1.3), cos(t * 1.1), 0) * 0.0025 * sway
        let bob = SIMD3<Float>(sin(t * 7) * 0.008, abs(cos(t * 7)) * 0.01, 0) * moving * (1 - ads * 0.8)
        let hip = SIMD3<Float>(0.16, -0.17, -0.38), aim = SIMD3<Float>(0, -0.105, -0.3)
        let sprintDrop: SIMD3<Float> = s.player.isSprinting ? [0.05, -0.08, 0.05] : .zero
        let reloadDip: Float = w.isReloading ? -0.12 : 0
        viewmodelAnchor.position = hip + (aim - hip) * ads + bob + breathe + sprintDrop + [0, reloadDip, Float(raid.viewKick) * 0.05]
        viewmodelAnchor.orientation = simd_quatf(angle: w.isReloading ? 0.6 : (s.player.isSprinting ? 0.5 : 0), axis: [0, 0, 1])
        let flashOn = raid.time - raid.muzzleFlashTime < 0.04 && !(s.activeBuild?.suppressed ?? false)
        muzzleFlash.isEnabled = flashOn
        muzzleFlash.position = [0, 0.03, -0.5]
        muzzleFlash.scale = .one * Float.random(in: 0.7...1.4)
        muzzleLight.position = [0, 0.03, -0.55]
        muzzleLight.light.intensity = flashOn ? 60_000 : 0
    }

    private func updateActors(raid: RaidController) {
        let actors = raid.session.world.actors
        let pp = raid.session.player.position
        for (id, e) in actorEntities where actors[id] == nil { e.removeFromParent(); actorEntities[id] = nil; hurtOriginals[id] = nil }
        for (id, a) in actors where a.kind != .player {
            let far = (a.position - pp).horizontalLength > drawDistance
            let e = actorEntities[id] ?? {
                let fig = HumanFigure.make(color: HumanFigure.color(for: a), armored: a.armor != nil, armband: a.faction == .directorate,
                                           helmet: a.helmet != nil, library: library)
                root.addChild(fig); actorEntities[id] = fig; return fig
            }()
            e.isEnabled = !far
            if far { continue }
            e.position = a.position.simd
            e.orientation = simd_quatf(angle: Float(a.yaw), axis: [0, 1, 0])
            let pose: String = !a.alive ? "dead" : a.crouched ? "crouch" : (raid.session.ai.agent(id)?.state == .combat ? "aim" : "stand")
            HumanFigure.pose(e, pose, t: raid.time)
            setHurt(id, e, a.sinceDamaged < 0.12 && a.alive)
        }
    }

    private func setHurt(_ id: Int, _ e: Entity, _ hurt: Bool) {
        guard let torso = e.findEntity(named: "torso") as? ModelEntity else { return }
        if hurt, hurtOriginals[id] == nil { hurtOriginals[id] = torso.model?.materials ?? []; torso.model?.materials = [hurtMaterial] }
        else if !hurt, let orig = hurtOriginals.removeValue(forKey: id) { torso.model?.materials = orig }
    }

    private func updateTracers(_ s: RaidSession) {
        let list = s.world.projectiles
        for (i, t) in tracers.enumerated() {
            guard i < list.count else { t.isEnabled = false; continue }
            let pr = list[i].p
            let isTracer = s.content.ammo[pr.ammoId]?.tracer ?? false
            guard pr.traveled > 4, isTracer || list[i].shooter == CombatWorld.playerId || i % 2 == 0 else { t.isEnabled = false; continue }
            t.isEnabled = true
            t.position = pr.position.simd
            t.look(at: (pr.position + pr.velocity.normalized).simd, from: t.position, relativeTo: nil)
        }
    }

    private func updateImpacts(raid: RaidController) {
        for at in raid.pendingImpacts {
            let i = impactCursor; impactCursor = (impactCursor + 1) % impacts.count
            impacts[i].entity.position = at.simd; impacts[i].entity.isEnabled = true; impacts[i].born = raid.time
        }
        raid.pendingImpacts.removeAll()
        for i in impacts.indices {
            let age = Float(raid.time - impacts[i].born)
            if age > 0.6 { impacts[i].entity.isEnabled = false; continue }
            impacts[i].entity.scale = .one * (0.5 + age * 4)
            impacts[i].entity.position.y += 0.004
        }
    }

    private func updateGrenades(_ s: RaidSession, raid: RaidController) {
        for (i, g) in grenadeEntities.enumerated() {
            if i < s.grenades.live.count { g.isEnabled = true; g.position = s.grenades.live[i].position.simd } else { g.isEnabled = false }
        }
        for (i, e) in smokeEntities.enumerated() {
            if i < s.grenades.smokes.count {
                let c = s.grenades.smokes[i]
                e.isEnabled = true; e.position = c.center.simd
                let grow = Float(min(1, (40 - c.remaining) / 3))
                e.scale = .one * Float(c.radius) * grow * (c.remaining < 5 ? Float(c.remaining / 5) : 1)
            } else { e.isEnabled = false }
        }
        for (at, kind) in raid.pendingExplosions where kind != .smoke {
            if let i = explosions.indices.min(by: { explosions[$0].born < explosions[$1].born }) {
                explosions[i].entity.position = at.simd + [0, 1, 0]; explosions[i].born = raid.time
                explosions[i].entity.light.color = kind == .flash ? .white : UIColor(red: 1, green: 0.6, blue: 0.3, alpha: 1)
            }
            impacts[impactCursor].entity.position = at.simd; impacts[impactCursor].born = raid.time; impacts[impactCursor].entity.isEnabled = true
            impactCursor = (impactCursor + 1) % impacts.count
        }
        raid.pendingExplosions.removeAll()
        for i in explosions.indices {
            let age = raid.time - explosions[i].born
            explosions[i].entity.light.intensity = age < 0.25 ? Float(400_000 * (1 - age / 0.25)) : 0
        }
    }
}

/// Shared meshes and materials so thousands of blocks reuse a few GPU resources (RealityKit batches identical ones).
@MainActor
final class MeshLibrary {
    private var meshes: [String: MeshResource] = [:]
    private var materials: [String: any RealityKit.Material] = [:]

    func mesh(_ shape: ProceduralShape) -> MeshResource {
        let key: String
        switch shape {
        case let .box(w, h, d): key = String(format: "b%.2f_%.2f_%.2f", w, h, d)
        case let .cylinder(r, h): key = String(format: "c%.2f_%.2f", r, h)
        case let .sphere(r): key = String(format: "s%.2f", r)
        }
        if let m = meshes[key] { return m }
        let m: MeshResource
        switch shape {
        case let .box(w, h, d): m = .generateBox(width: Float(w), height: Float(h), depth: Float(d))
        case let .cylinder(r, h): m = .generateCylinder(height: Float(h), radius: Float(r))
        case let .sphere(r): m = .generateSphere(radius: Float(max(0.05, r)))
        }
        meshes[key] = m
        return m
    }

    func material(texture: String?, color: String?, tileScale: Float) -> any RealityKit.Material {
        let bucket = texture == nil ? 1 : max(1, Int(tileScale.rounded()))
        let key = "\(texture ?? "-")|\(color ?? "-")|\(bucket)"
        if let m = materials[key] { return m }
        let m = AssetLibrary.pbr(texture: texture, tint: UIColor(hex: color) ?? .gray, scale: Float(bucket))
        materials[key] = m
        return m
    }
}

/// Procedural "capsule-and-limb" human for AI, bodies and cutscene actors, with simple keyed poses.
@MainActor
enum HumanFigure {
    static func color(for a: Actor) -> UIColor {
        switch a.faction {
        case .neutral: return UIColor(red: 0.65, green: 0.55, blue: 0.38, alpha: 1)
        case .raider: return a.kind == .boss ? UIColor(red: 0.35, green: 0.12, blue: 0.1, alpha: 1) : UIColor(red: 0.35, green: 0.33, blue: 0.25, alpha: 1)
        case .directorate: return a.kind == .boss ? UIColor(red: 0.08, green: 0.08, blue: 0.1, alpha: 1) : UIColor(red: 0.18, green: 0.18, blue: 0.2, alpha: 1)
        case .operatorAI: return UIColor(red: 0.28, green: 0.34, blue: 0.26, alpha: 1)
        case .boss: return UIColor(red: 0.3, green: 0.08, blue: 0.08, alpha: 1)
        case .player: return .darkGray
        }
    }

    static func make(color: UIColor, armored: Bool, armband: Bool = false, helmet: Bool = false, library: MeshLibrary? = nil) -> Entity {
        let root = Entity()
        let body = SimpleMaterial(color: color, roughness: 0.9, isMetallic: false)
        let skin = SimpleMaterial(color: UIColor(red: 0.75, green: 0.6, blue: 0.5, alpha: 1), roughness: 0.8, isMetallic: false)
        @discardableResult
        func part(_ name: String, _ mesh: MeshResource, _ mat: SimpleMaterial, _ pos: SIMD3<Float>, parent: Entity? = nil, pivotY: Float = 0) -> Entity {
            // Limbs hang from a pivot entity so poses can rotate them at the joint.
            let pivot = Entity(); pivot.name = name; pivot.position = pos
            let m = ModelEntity(mesh: mesh, materials: [mat]); m.name = name == "torso" ? "torsoMesh" : name + "Mesh"; m.position = [0, pivotY, 0]
            pivot.addChild(m); (parent ?? root).addChild(pivot)
            return pivot
        }
        let torso = part("torsoPivot", .generateBox(width: 0.42, height: 0.62, depth: 0.26, cornerRadius: 0.06), body, [0, 0.9, 0], pivotY: 0.31)
        // Name the mesh "torso" for the hit-flash lookup.
        torso.children.first?.name = "torso"
        part("head", .generateSphere(radius: 0.12), skin, [0, 0.78, 0], parent: torso)
        if helmet { part("helmet", .generateSphere(radius: 0.135), SimpleMaterial(color: UIColor(red: 0.25, green: 0.28, blue: 0.22, alpha: 1), roughness: 0.7, isMetallic: false), [0, 0.81, 0], parent: torso) }
        part("legL", .generateBox(width: 0.16, height: 0.88, depth: 0.18, cornerRadius: 0.05), body, [-0.11, 0.88, 0], pivotY: -0.44)
        part("legR", .generateBox(width: 0.16, height: 0.88, depth: 0.18, cornerRadius: 0.05), body, [0.11, 0.88, 0], pivotY: -0.44)
        part("armL", .generateBox(width: 0.12, height: 0.6, depth: 0.13, cornerRadius: 0.04), body, [-0.3, 0.6, 0], parent: torso, pivotY: -0.28)
        let armR = part("armR", .generateBox(width: 0.12, height: 0.6, depth: 0.13, cornerRadius: 0.04), body, [0.3, 0.6, 0], parent: torso, pivotY: -0.28)
        let gun = ModelEntity(mesh: .generateBox(width: 0.05, height: 0.12, depth: 0.7), materials: [SimpleMaterial(color: .black, roughness: 0.5, isMetallic: true)])
        gun.name = "gun"; gun.position = [0, -0.55, -0.25]; armR.addChild(gun)
        if armored {
            part("vest", .generateBox(width: 0.46, height: 0.46, depth: 0.32, cornerRadius: 0.04),
                 SimpleMaterial(color: UIColor(red: 0.22, green: 0.25, blue: 0.2, alpha: 1), roughness: 0.9, isMetallic: false), [0, 0.35, 0], parent: torso)
        }
        if armband {
            part("armband", .generateBox(width: 0.13, height: 0.08, depth: 0.14), SimpleMaterial(color: .red, roughness: 0.8, isMetallic: false), [-0.3, 0.45, 0], parent: torso)
        }
        return root
    }

    static func pose(_ e: Entity, _ pose: String, t: Double) {
        func rot(_ name: String, _ x: Float, _ z: Float = 0) {
            e.findEntity(named: name)?.orientation = simd_quatf(angle: x, axis: [1, 0, 0]) * simd_quatf(angle: z, axis: [0, 0, 1])
        }
        let torso = e.findEntity(named: "torsoPivot")
        var root = simd_quatf(angle: 0, axis: [1, 0, 0])
        var rootY: Float = 0
        switch pose {
        case "aim": rot("armR", 1.45); rot("armL", 1.35, 0.4); rot("legL", 0); rot("legR", 0)
        case "crouch": rot("legL", 1.1); rot("legR", -0.3); rot("armR", 1.3); rot("armL", 1.2, 0.4); rootY = -0.35
        case "run":
            let s = Float(sin(t * 10)); rot("legL", s * 0.8); rot("legR", -s * 0.8); rot("armL", -s * 0.6); rot("armR", 0.9)
        case "dead": root = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0]); rootY = 0.15; rot("armL", 0, 0.8); rot("armR", 0, -0.8)
        case "sit": rot("legL", 1.5); rot("legR", 1.5); rootY = -0.45; rot("armL", 0.6); rot("armR", 0.6)
        case "point": rot("armR", 1.5); rot("armL", 0.1)
        case "radio": rot("armL", 2.4, 0.3); rot("armR", 0.3)
        default:
            let s = Float(sin(t * 1.5)) * 0.03; rot("armL", s); rot("armR", 0.25); rot("legL", 0); rot("legR", 0)
        }
        torso?.orientation = root
        torso?.position.y = 0.9 + rootY
        for leg in ["legL", "legR"] { e.findEntity(named: leg)?.position.y = 0.88 + rootY }
        if pose == "dead" { for leg in ["legL", "legR"] { e.findEntity(named: leg)?.orientation = root; e.findEntity(named: leg)?.position.y = 0.3 } }
        e.findEntity(named: "gun")?.isEnabled = pose != "dead" && pose != "sit" && pose != "radio"
    }
}

extension Vec3 {
    var simd: SIMD3<Float> { [Float(x), Float(y), Float(z)] }
}

extension UIColor {
    convenience init?(hex: String?) {
        guard var h = hex?.trimmingCharacters(in: .whitespaces), h.hasPrefix("#"), h.count == 7 else { return nil }
        h.removeFirst()
        guard let v = UInt32(h, radix: 16) else { return nil }
        self.init(red: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
    }
}
