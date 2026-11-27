import RealityKit
import UIKit
import HollowCore

/// Mirrors the Core simulation into RealityKit entities each frame. Owns pools for tracers and impacts.
@MainActor
final class WorldRenderer {
    let root = Entity()
    let camera = PerspectiveCamera()
    private let viewmodelAnchor = Entity()
    private var viewmodels: [String: Entity] = [:]
    private let muzzleLight = PointLight()
    private let muzzleFlash: ModelEntity
    private var actorEntities: [Int: Entity] = [:]
    private var tracers: [ModelEntity] = []
    private var impacts: [(entity: ModelEntity, born: Double)] = []
    private var impactCursor = 0
    private let manifest: AssetManifest
    private var materialCache: [String: any RealityKit.Material] = [:]

    init(manifest: AssetManifest) {
        self.manifest = manifest
        muzzleFlash = ModelEntity(mesh: .generateSphere(radius: 0.05), materials: [UnlitMaterial(color: UIColor(red: 1, green: 0.8, blue: 0.4, alpha: 1))])
        camera.camera.fieldOfViewInDegrees = 70
        camera.camera.near = 0.03
        camera.camera.far = 900
        root.addChild(camera)
        camera.addChild(viewmodelAnchor)
        muzzleLight.light.color = UIColor(red: 1, green: 0.75, blue: 0.4, alpha: 1)
        muzzleLight.light.intensity = 0
        muzzleLight.light.attenuationRadius = 8
        viewmodelAnchor.addChild(muzzleLight)
        viewmodelAnchor.addChild(muzzleFlash)
        muzzleFlash.isEnabled = false

        let tracerMat = UnlitMaterial(color: UIColor(red: 1, green: 0.85, blue: 0.5, alpha: 1))
        let tracerMesh = MeshResource.generateBox(width: 0.012, height: 0.012, depth: 1.6)
        for _ in 0..<48 {
            let t = ModelEntity(mesh: tracerMesh, materials: [tracerMat]); t.isEnabled = false
            root.addChild(t); tracers.append(t)
        }
        let puffMat = SimpleMaterial(color: UIColor(white: 0.75, alpha: 1), roughness: 1, isMetallic: false)
        let puffMesh = MeshResource.generateSphere(radius: 0.07)
        for _ in 0..<24 {
            let p = ModelEntity(mesh: puffMesh, materials: [puffMat]); p.isEnabled = false
            root.addChild(p); impacts.append((p, -10))
        }
    }

    // MARK: static map
    func buildMap(_ blocks: [MapBlock]) -> Entity {
        let map = Entity(); map.name = "map"
        let floorMat = AssetLibrary.pbr(texture: "concrete_floor_diff_1k", tint: UIColor(white: 0.6, alpha: 1), scale: 60)
        map.addChild(ModelEntity(mesh: .generatePlane(width: 1200, depth: 1200), materials: [floorMat]))
        for b in blocks { map.addChild(entity(for: b)) }

        let sun = DirectionalLight()
        sun.light.intensity = 2800
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 45, depthBias: 2)
        sun.look(at: .zero, from: [25, 40, 15], relativeTo: nil)
        map.addChild(sun)
        let sky = DirectionalLight()   // cheap bounce/fill from the opposite side
        sky.light.intensity = 700
        sky.look(at: .zero, from: [-20, 25, -30], relativeTo: nil)
        map.addChild(sky)
        return map
    }

    func entity(for b: MapBlock) -> Entity {
        if let model = b.model, manifest.entry(model) != nil, AssetLibrary.hasFile(model, manifest: manifest) {
            let e = AssetLibrary.model(model, manifest: manifest)
            e.position = b.pos.simd
            e.orientation = simd_quatf(angle: Float((b.rotY ?? 0) * .pi / 180), axis: [0, 1, 0])
            return e
        }
        let s = b.effectiveSize
        let key = "\(b.texture ?? "-")|\(b.color ?? "-")"
        let mat = materialCache[key] ?? {
            let m = AssetLibrary.pbr(texture: b.texture, tint: UIColor(hex: b.color) ?? .gray, scale: Float(max(1, max(s.x, s.z) / 2)))
            materialCache[key] = m; return m
        }()
        let shape: ProceduralShape = b.kind == "barrel" ? .cylinder(radius: s.x / 2, height: s.y)
            : b.kind == "tree" ? .cylinder(radius: s.x / 2, height: s.y) : .box(w: s.x, h: s.y, d: s.z)
        let e = AssetLibrary.procedural(shape, material: mat)
        e.position = b.pos.simd
        if b.kind == "tree" {   // canopy
            let canopy = ModelEntity(mesh: .generateSphere(radius: Float(s.y) * 0.3),
                                     materials: [SimpleMaterial(color: UIColor(red: 0.18, green: 0.28, blue: 0.14, alpha: 1), roughness: 1, isMetallic: false)])
            canopy.position.y = Float(s.y)
            e.addChild(canopy)
        }
        return e
    }

    // MARK: per-frame
    func update(raid: RaidController) {
        let p = raid.player
        let kick = Float(raid.viewKick) * 0.012
        let recoil = raid.weapon?.recoil ?? .zero
        camera.position = [Float(p.position.x), Float(p.position.y + p.eyeHeight), Float(p.position.z)]
        camera.orientation = simd_quatf(angle: Float(p.yaw - recoil.x * 0.5), axis: [0, 1, 0])
            * simd_quatf(angle: Float(p.pitch + recoil.y * 0.5) + kick, axis: [1, 0, 0])
        let ads = Float(raid.adsAmount)
        camera.camera.fieldOfViewInDegrees = 70 - 20 * ads

        updateViewmodel(raid: raid, ads: ads)
        updateActors(raid: raid)
        updateTracers(raid: raid)
        updateImpacts(raid: raid)
    }

    private func updateViewmodel(raid: RaidController, ads: Float) {
        guard let w = raid.weapon else { return }
        let id = w.def.id
        if viewmodels[id] == nil {
            let item = raid.content.items[w.def.itemId]
            let model = AssetLibrary.model(item?.modelId ?? "", manifest: manifest, color: UIColor(white: 0.12, alpha: 1))
            // Procedural fallback lies along Y (box w×h×d with d = length); rotate so length points forward.
            viewmodels[id] = model
            viewmodelAnchor.addChild(model)
        }
        for (k, e) in viewmodels { e.isEnabled = k == id }
        let t = Float(raid.time)
        let moving = Float(min(1, raid.player.velocity.horizontalLength / 3))
        let bob = SIMD3<Float>(sin(t * 7) * 0.008, abs(cos(t * 7)) * 0.01, 0) * moving * (1 - ads * 0.8)
        let hip = SIMD3<Float>(0.16, -0.17, -0.38), aim = SIMD3<Float>(0, -0.105, -0.3)
        let reloadDip: Float = w.isReloading ? -0.12 : 0
        let kickBack = Float(raid.viewKick) * 0.05
        viewmodelAnchor.position = hip + (aim - hip) * ads + bob + [0, reloadDip, kickBack]
        viewmodelAnchor.orientation = simd_quatf(angle: w.isReloading ? 0.6 : 0, axis: [0, 0, 1])
        let flashOn = raid.time - raid.muzzleFlashTime < 0.04
        muzzleFlash.isEnabled = flashOn
        muzzleFlash.position = [0, 0.03, -0.5]
        muzzleFlash.scale = .one * Float.random(in: 0.7...1.4)
        muzzleLight.position = [0, 0.03, -0.55]
        muzzleLight.light.intensity = flashOn ? 60_000 : 0
    }

    private func updateActors(raid: RaidController) {
        let actors = raid.world.actors
        for (id, e) in actorEntities where actors[id] == nil { e.removeFromParent(); actorEntities[id] = nil }
        for (id, a) in actors where a.kind != .player {
            let e = actorEntities[id] ?? {
                let fig = HumanFigure.make(color: HumanFigure.color(for: a), armored: a.armor != nil)
                root.addChild(fig); actorEntities[id] = fig; return fig
            }()
            e.position = a.position.simd
            if a.alive {
                e.orientation = simd_quatf(angle: Float(a.yaw), axis: [0, 1, 0])
                e.scale = [1, a.crouched ? 0.68 : 1, 1]
            } else {
                e.orientation = simd_quatf(angle: Float(a.yaw), axis: [0, 1, 0]) * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
                e.position.y += 0.15
            }
            // Flash red briefly when hit.
            setHurt(id, e, a.sinceDamaged < 0.12)
        }
    }

    private var hurtOriginals: [Int: [any RealityKit.Material]] = [:]
    private let hurtMaterial = SimpleMaterial(color: .red, roughness: 1, isMetallic: false)

    private func setHurt(_ id: Int, _ e: Entity, _ hurt: Bool) {
        guard let torso = e.findEntity(named: "torso") as? ModelEntity else { return }
        if hurt, hurtOriginals[id] == nil {
            hurtOriginals[id] = torso.model?.materials ?? []
            torso.model?.materials = [hurtMaterial]
        } else if !hurt, let orig = hurtOriginals.removeValue(forKey: id) {
            torso.model?.materials = orig
        }
    }

    private func updateTracers(raid: RaidController) {
        let list = raid.world.projectiles
        for (i, t) in tracers.enumerated() {
            guard i < list.count else { t.isEnabled = false; continue }
            let pr = list[i].p
            // Hide the first few metres so it doesn't block the view.
            guard pr.traveled > 4 else { t.isEnabled = false; continue }
            t.isEnabled = true
            t.position = pr.position.simd
            t.look(at: (pr.position + pr.velocity.normalized).simd, from: t.position, relativeTo: nil)
        }
    }

    private func updateImpacts(raid: RaidController) {
        for at in raid.pendingImpacts {
            let slot = impacts[impactCursor]; impactCursor = (impactCursor + 1) % impacts.count
            slot.entity.position = at.simd; slot.entity.isEnabled = true
            impacts[(impactCursor + impacts.count - 1) % impacts.count].born = raid.time
        }
        raid.pendingImpacts.removeAll()
        for i in impacts.indices {
            let age = Float(raid.time - impacts[i].born)
            if age > 0.6 { impacts[i].entity.isEnabled = false; continue }
            impacts[i].entity.scale = .one * (0.5 + age * 4)
            impacts[i].entity.position.y += 0.004
        }
    }
}

/// Procedural "capsule-and-limb" human used for dummies, AI and cutscene actors.
@MainActor
enum HumanFigure {
    static func color(for a: Actor) -> UIColor {
        switch a.faction {
        case .neutral: return UIColor(red: 0.65, green: 0.55, blue: 0.38, alpha: 1)
        case .raider: return UIColor(red: 0.35, green: 0.33, blue: 0.25, alpha: 1)
        case .directorate: return UIColor(red: 0.16, green: 0.16, blue: 0.18, alpha: 1)
        case .operatorAI: return UIColor(red: 0.28, green: 0.34, blue: 0.26, alpha: 1)
        case .boss: return UIColor(red: 0.3, green: 0.08, blue: 0.08, alpha: 1)
        case .player: return .darkGray
        }
    }

    static func make(color: UIColor, armored: Bool, armband: Bool = false) -> Entity {
        let root = Entity()
        let body = SimpleMaterial(color: color, roughness: 0.9, isMetallic: false)
        let skin = SimpleMaterial(color: UIColor(red: 0.75, green: 0.6, blue: 0.5, alpha: 1), roughness: 0.8, isMetallic: false)
        func part(_ name: String, _ mesh: MeshResource, _ mat: SimpleMaterial, _ pos: SIMD3<Float>) {
            let m = ModelEntity(mesh: mesh, materials: [mat]); m.name = name; m.position = pos; root.addChild(m)
        }
        part("torso", .generateBox(width: 0.42, height: 0.62, depth: 0.26, cornerRadius: 0.06), body, [0, 1.2, 0])
        part("head", .generateSphere(radius: 0.12), skin, [0, 1.68, 0])
        part("legL", .generateBox(width: 0.16, height: 0.88, depth: 0.18, cornerRadius: 0.05), body, [-0.11, 0.44, 0])
        part("legR", .generateBox(width: 0.16, height: 0.88, depth: 0.18, cornerRadius: 0.05), body, [0.11, 0.44, 0])
        part("armL", .generateBox(width: 0.12, height: 0.6, depth: 0.13, cornerRadius: 0.04), body, [-0.3, 1.2, 0])
        part("armR", .generateBox(width: 0.12, height: 0.6, depth: 0.13, cornerRadius: 0.04), body, [0.3, 1.2, 0])
        if armored {
            part("vest", .generateBox(width: 0.46, height: 0.46, depth: 0.32, cornerRadius: 0.04),
                 SimpleMaterial(color: UIColor(red: 0.22, green: 0.25, blue: 0.2, alpha: 1), roughness: 0.9, isMetallic: false), [0, 1.25, 0])
        }
        if armband {
            part("armband", .generateBox(width: 0.13, height: 0.08, depth: 0.14), SimpleMaterial(color: .red, roughness: 0.8, isMetallic: false), [-0.3, 1.35, 0])
        }
        return root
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
