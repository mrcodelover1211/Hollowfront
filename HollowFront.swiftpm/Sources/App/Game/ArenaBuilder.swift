import RealityKit
import UIKit
import HollowCore

/// Milestone 1 test arena: 80 m concrete floor, perimeter walls, crates, barrels and a ramp.
@MainActor
enum ArenaBuilder {
    static func build(manifest: AssetManifest) -> Entity {
        let root = Entity()
        root.name = "arena"

        let floorMat = AssetLibrary.pbr(texture: "concrete_floor_diff_1k", tint: UIColor(white: 0.55, alpha: 1), scale: 40)
        let floor = ModelEntity(mesh: .generatePlane(width: 80, depth: 80), materials: [floorMat])
        root.addChild(floor)

        let wallMat = SimpleMaterial(color: UIColor(red: 0.35, green: 0.36, blue: 0.33, alpha: 1), roughness: 0.9, isMetallic: false)
        for (x, z, w, d) in [(0.0, -40.0, 80.0, 0.5), (0, 40, 80, 0.5), (-40, 0, 0.5, 80), (40, 0, 0.5, 80)] {
            let wall = AssetLibrary.procedural(.box(w: w, h: 4, d: d), material: wallMat)
            wall.position = [Float(x), 0, Float(z)]
            root.addChild(wall)
        }

        // Deterministic prop layout so the arena looks the same each launch.
        var rng = SplitMix(seed: 42)
        for i in 0..<40 {
            let isBarrel = i % 3 == 0
            let prop = AssetLibrary.model(isBarrel ? "prop.barrel_rusty" : "prop.crate", manifest: manifest,
                                          color: isBarrel ? UIColor(red: 0.45, green: 0.2, blue: 0.1, alpha: 1)
                                                          : UIColor(red: 0.42, green: 0.33, blue: 0.2, alpha: 1))
            prop.position = [Float(rng.next(in: -34...34)), 0, Float(rng.next(in: -34...34))]
            prop.orientation = simd_quatf(angle: Float(rng.next(in: 0...6.28)), axis: [0, 1, 0])
            root.addChild(prop)
        }

        // Lighting: one sun + soft fill. (HDRI image-based lighting arrives with the map milestone.)
        let sun = DirectionalLight()
        sun.light.intensity = 3000
        sun.shadow = DirectionalLightComponent.Shadow(maximumDistance: 40, depthBias: 2)
        sun.look(at: .zero, from: [20, 30, 10], relativeTo: nil)
        root.addChild(sun)
        let fill = PointLight()
        fill.light.intensity = 40000
        fill.light.attenuationRadius = 120
        fill.position = [0, 20, 0]
        root.addChild(fill)
        return root
    }
}

/// Small deterministic RNG (Core will get its own seeded RNG for loot tables).
struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func nextUInt() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func next(in r: ClosedRange<Double>) -> Double {
        r.lowerBound + Double(nextUInt() >> 11) / Double(1 << 53) * (r.upperBound - r.lowerBound)
    }
}
