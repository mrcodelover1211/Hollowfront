import RealityKit
import Metal
import Foundation
import UIKit
import HollowCore

/// Loads models/textures by manifest id. Every lookup falls back to procedural geometry — never crashes.
@MainActor
enum AssetLibrary {
    static func model(_ id: String, manifest: AssetManifest, color: UIColor = .gray) -> Entity {
        let entry = manifest.entry(id)
        if let entry, entry.kind == .model,
           let url = Bundle.module.url(forResource: entry.file, withExtension: nil)
                ?? Bundle.module.url(forResource: (entry.file as NSString).lastPathComponent, withExtension: nil),
           let loaded = try? Entity.load(contentsOf: url) {
            return loaded
        }
        return procedural(ProceduralShape.parse(entry?.fallback), material: SimpleMaterial(color: color, roughness: 0.8, isMetallic: false))
    }

    static func hasFile(_ id: String, manifest: AssetManifest) -> Bool {
        guard let e = manifest.entry(id) else { return false }
        return Bundle.module.url(forResource: e.file, withExtension: nil) != nil
            || Bundle.module.url(forResource: (e.file as NSString).lastPathComponent, withExtension: nil) != nil
    }

    static func procedural(_ shape: ProceduralShape, material: any RealityKit.Material) -> ModelEntity {
        let mesh: MeshResource
        var yOffset: Float = 0
        switch shape {
        case let .box(w, h, d):
            mesh = .generateBox(width: Float(w), height: Float(h), depth: Float(d), cornerRadius: 0.01)
            yOffset = Float(h) / 2
        case let .cylinder(r, h):
            mesh = .generateCylinder(height: Float(h), radius: Float(r))
            yOffset = Float(h) / 2
        case let .sphere(r):
            mesh = .generateSphere(radius: Float(r))
            yOffset = Float(r)
        }
        let child = ModelEntity(mesh: mesh, materials: [material])
        // Pivot at the base so props sit on the floor.
        child.position.y = yOffset
        let root = ModelEntity()
        root.addChild(child)
        return root
    }

    /// PBR material from a texture name in the bundle; plain colour if missing.
    static func pbr(texture name: String?, tint: UIColor, scale: Float = 1) -> any RealityKit.Material {
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(tint: tint)
        m.roughness = 0.9
        if let name, let tex = try? TextureResource.load(named: name, in: Bundle.module) {
            let d = MTLSamplerDescriptor()
            d.sAddressMode = .repeat; d.tAddressMode = .repeat
            d.minFilter = .linear; d.magFilter = .linear; d.mipFilter = .linear
            d.maxAnisotropy = 4
            m.baseColor = .init(tint: tint, texture: .init(tex, sampler: .init(d)))
            m.textureCoordinateTransform = .init(scale: SIMD2(repeating: scale))
        }
        return m
    }
}
