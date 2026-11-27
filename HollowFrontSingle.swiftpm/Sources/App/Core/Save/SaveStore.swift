import Foundation

/// Versioned save envelope. Bump `currentVersion` and add a migration step when Profile changes incompatibly.
public struct SaveEnvelope: Codable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var savedAt: Double
    public var profile: Profile
}

public enum SaveError: Error, Equatable { case corrupt, tooNew(Int), io(String) }

/// Corruption-safe JSON save: write `<name>.tmp`, fsync via atomic replace, keep `<name>.bak` of the previous good save.
public struct SaveStore: Sendable {
    public let directory: URL
    public let name: String
    public init(directory: URL, name: String = "profile") { self.directory = directory; self.name = name }

    var mainURL: URL { directory.appendingPathComponent("\(name).json") }
    var backupURL: URL { directory.appendingPathComponent("\(name).bak.json") }
    var tempURL: URL { directory.appendingPathComponent("\(name).tmp.json") }

    public func save(_ profile: Profile, now: Double = Date().timeIntervalSince1970) throws {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        let data = try enc.encode(SaveEnvelope(version: SaveEnvelope.currentVersion, savedAt: now, profile: profile))
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: tempURL, options: .atomic)
            // Verify the temp file decodes before swapping it in.
            _ = try Self.decode(Data(contentsOf: tempURL))
            if fm.fileExists(atPath: mainURL.path) {
                try? fm.removeItem(at: backupURL)
                try fm.copyItem(at: mainURL, to: backupURL)
                _ = try fm.replaceItemAt(mainURL, withItemAt: tempURL)
            } else {
                try fm.moveItem(at: tempURL, to: mainURL)
            }
        } catch let e as SaveError { throw e } catch { throw SaveError.io("\(error)") }
    }

    /// Load the main save; fall back to the backup if the main file is corrupt. nil = no save yet.
    public func load() throws -> Profile? {
        let fm = FileManager.default
        if let d = try? Data(contentsOf: mainURL) {
            if let p = try? Self.decode(d) { return p }
            if let b = try? Data(contentsOf: backupURL), let p = try? Self.decode(b) { return p }
            throw SaveError.corrupt
        }
        if fm.fileExists(atPath: backupURL.path), let b = try? Data(contentsOf: backupURL) { return try Self.decode(b) }
        return nil
    }

    public static func decode(_ data: Data) throws -> Profile {
        guard var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw SaveError.corrupt }
        let v = obj["version"] as? Int ?? 0
        if v > SaveEnvelope.currentVersion { throw SaveError.tooNew(v) }
        obj = migrate(obj, from: v)
        guard let migrated = try? JSONSerialization.data(withJSONObject: obj),
              let env = try? JSONDecoder().decode(SaveEnvelope.self, from: migrated) else { throw SaveError.corrupt }
        return env.profile
    }

    /// Step-wise migrations on raw JSON. v0 (pre-release) saves stored the profile at the top level.
    static func migrate(_ o: [String: Any], from v: Int) -> [String: Any] {
        var o = o
        if v < 1 {
            if o["profile"] == nil { o = ["version": 1, "savedAt": 0, "profile": o] }
            o["version"] = 1
        }
        return o
    }
}
