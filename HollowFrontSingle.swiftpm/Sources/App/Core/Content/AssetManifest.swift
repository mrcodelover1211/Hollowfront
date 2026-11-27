/// Maps game asset ids (e.g. `prop.barrel_rusty`) to bundled files. Code never hard-codes paths.
public struct AssetManifest: Codable, Sendable {
    public struct Entry: Codable, Sendable, Hashable {
        public enum Kind: String, Codable, Sendable { case model, texture, material, sound, hdri, font }
        public var id: String
        public var kind: Kind
        /// Path relative to the bundle's Resources folder, without extension variants.
        public var file: String
        /// Procedural stand-in used when the file is missing (e.g. "box:1x1x1", "cylinder:0.3x0.9").
        public var fallback: String?
        public var source: String?
        public var license: String?
    }
    public var version: Int
    public var entries: [Entry]

    public func entry(_ id: String) -> Entry? { entries.first { $0.id == id } }
}

/// Parsed procedural fallback shape. Never fails: unknown specs become a 1 m box.
public enum ProceduralShape: Equatable, Sendable {
    case box(w: Double, h: Double, d: Double)
    case cylinder(radius: Double, height: Double)
    case sphere(radius: Double)

    public static func parse(_ spec: String?) -> ProceduralShape {
        guard let spec, let colon = spec.firstIndex(of: ":") else { return .box(w: 1, h: 1, d: 1) }
        let kind = spec[..<colon]
        let nums = spec[spec.index(after: colon)...].split(separator: "x").compactMap { Double($0) }.map { max(0.01, $0) }
        switch (kind, nums.count) {
        case ("box", 3): return .box(w: nums[0], h: nums[1], d: nums[2])
        case ("cylinder", 2): return .cylinder(radius: nums[0], height: nums[1])
        case ("sphere", 1): return .sphere(radius: nums[0])
        default: return .box(w: 1, h: 1, d: 1)
        }
    }
}
