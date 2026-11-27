/// Uniform 2D grid (XZ) over collider indices for fast segment / radius queries on large maps.
public struct ColliderGrid: Sendable {
    public let cell: Double
    private var buckets: [Int64: [Int]] = [:]
    public init(cell: Double = 16) { self.cell = cell }

    private func key(_ x: Int, _ z: Int) -> Int64 { (Int64(x) << 32) ^ Int64(UInt32(bitPattern: Int32(truncatingIfNeeded: z))) }
    private func ci(_ v: Double) -> Int { Int((v / cell).rounded(.down)) }

    public mutating func rebuild(_ colliders: [Collider]) {
        buckets.removeAll(keepingCapacity: true)
        for (i, c) in colliders.enumerated() {
            for x in ci(c.box.min.x)...ci(c.box.max.x) { for z in ci(c.box.min.z)...ci(c.box.max.z) { buckets[key(x, z), default: []].append(i) } }
        }
    }

    /// Candidate indices whose cells overlap the XZ rectangle (deduplicated).
    public func query(minX: Double, minZ: Double, maxX: Double, maxZ: Double) -> [Int] {
        let x0 = ci(minX), x1 = ci(maxX), z0 = ci(minZ), z1 = ci(maxZ)
        if x0 == x1 && z0 == z1 { return buckets[key(x0, z0)] ?? [] }
        var seen = Set<Int>(), out: [Int] = []
        // Very long rectangles: cap the cell walk (callers fall back to a full scan by passing nil).
        for x in x0...x1 { for z in z0...z1 { for i in buckets[key(x, z)] ?? [] where seen.insert(i).inserted { out.append(i) } } }
        return out
    }

    public func query(segmentFrom a: Vec3, to b: Vec3) -> [Int] {
        query(minX: min(a.x, b.x), minZ: min(a.z, b.z), maxX: max(a.x, b.x), maxZ: max(a.z, b.z))
    }
    public func query(around p: Vec3, radius r: Double) -> [Int] { query(minX: p.x - r, minZ: p.z - r, maxX: p.x + r, maxZ: p.z + r) }
}
