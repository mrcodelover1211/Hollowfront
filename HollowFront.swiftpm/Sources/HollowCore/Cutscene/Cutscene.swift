import Foundation

public enum Ease: String, Codable, Sendable {
    case linear, inQuad, outQuad, inOutQuad, inOutCubic, outBack, hold
    public func apply(_ t: Double) -> Double {
        let t = clamp(t, 0, 1)
        switch self {
        case .linear: return t
        case .inQuad: return t * t
        case .outQuad: return 1 - (1 - t) * (1 - t)
        case .inOutQuad: return t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
        case .inOutCubic: return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
        case .outBack: let c1 = 1.70158, c3 = c1 + 1; return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
        case .hold: return 0
        }
    }
}

public struct CameraKey: Codable, Sendable, Equatable {
    public var t: Double
    public var pos: Vec3
    public var lookAt: Vec3
    public var fov: Double?
    public var ease: Ease?
    public var shake: Double?
}

public struct ActorKey: Codable, Sendable, Equatable {
    public var t: Double
    public var pos: Vec3
    public var yaw: Double?
    public var pose: String?          // "stand","crouch","aim","run","dead","sit","point","radio"
    public var ease: Ease?
}

public struct CutsceneActor: Codable, Sendable, Equatable {
    public var id: String
    public var kind: String            // human, helicopter, truck, car, boat, fire, flare, tower, building, box, light, smoke
    public var color: String?
    public var size: Vec3?
    public var armband: Bool?
    public var keys: [ActorKey]
}

public struct CutsceneEvent: Codable, Sendable, Equatable {
    public var t: Double
    public var type: String            // subtitle, fade, flash, explosion, muzzle, slowmo, title, sound, static, choice, radio, shake, mapZoom
    public var duration: Double?
    public var speaker: String?
    public var text: String?
    public var value: Double?          // fade target alpha, slowmo scale, shake strength
    public var pos: Vec3?
    public var target: String?         // actor id
    public var voice: Double?          // TTS pitch
    public var options: [QuestChoice]?
}

public struct CutsceneDefinition: Codable, Sendable, Identifiable, Equatable {
    public static let allIds = ["intro", "first_extract", "beacon", "convoy", "betrayal", "breach", "ending_broadcast", "ending_power"]
    public var id: String
    public var title: String
    public var duration: Double
    public var letterbox: Bool?
    public var environment: String     // "night_sea", "farm_dusk", "hideout", "radio_room", "mountain_road", "halden", "city_dawn", "ferry_night"
    public var camera: [CameraKey]
    public var actors: [CutsceneActor]?
    public var events: [CutsceneEvent]
    public var music: String?
}

public struct CameraPose: Sendable, Equatable { public var pos: Vec3; public var lookAt: Vec3; public var fov: Double; public var shake: Double }

/// Pure timeline evaluation. The renderer samples it every frame.
public struct CutsceneEvaluator: Sendable {
    public let def: CutsceneDefinition
    public init(_ def: CutsceneDefinition) {
        var d = def
        d.camera.sort { $0.t < $1.t }
        d.events.sort { $0.t < $1.t }
        self.def = d
    }

    static func lerp(_ a: Vec3, _ b: Vec3, _ t: Double) -> Vec3 { a + (b - a) * t }

    /// Keys are interpolated with the *destination* key's easing.
    public func camera(at t: Double) -> CameraPose {
        let keys = def.camera
        guard let first = keys.first else { return CameraPose(pos: Vec3(0, 2, 5), lookAt: .zero, fov: 60, shake: 0) }
        if t <= first.t { return CameraPose(pos: first.pos, lookAt: first.lookAt, fov: first.fov ?? 60, shake: first.shake ?? 0) }
        for i in 1..<max(1, keys.count) where t < keys[i].t {
            let a = keys[i - 1], b = keys[i]
            let e = (b.ease ?? .inOutQuad).apply((t - a.t) / max(0.0001, b.t - a.t))
            return CameraPose(pos: Self.lerp(a.pos, b.pos, e), lookAt: Self.lerp(a.lookAt, b.lookAt, e),
                              fov: (a.fov ?? 60) + ((b.fov ?? 60) - (a.fov ?? 60)) * e,
                              shake: (a.shake ?? 0) + ((b.shake ?? 0) - (a.shake ?? 0)) * e)
        }
        let l = keys[keys.count - 1]
        return CameraPose(pos: l.pos, lookAt: l.lookAt, fov: l.fov ?? 60, shake: l.shake ?? 0)
    }

    public func actor(_ a: CutsceneActor, at t: Double) -> (pos: Vec3, yaw: Double, pose: String) {
        let keys = a.keys.sorted { $0.t < $1.t }
        guard let first = keys.first else { return (.zero, 0, "stand") }
        if t <= first.t || keys.count == 1 { return (first.pos, first.yaw ?? 0, first.pose ?? "stand") }
        for i in 1..<keys.count where t < keys[i].t {
            let k0 = keys[i - 1], k1 = keys[i]
            let e = (k1.ease ?? .linear).apply((t - k0.t) / max(0.0001, k1.t - k0.t))
            let y0 = k0.yaw ?? 0, y1 = k1.yaw ?? y0
            return (Self.lerp(k0.pos, k1.pos, e), y0 + angleDiff(y1, y0) * e, k0.pose ?? "stand")
        }
        let l = keys[keys.count - 1]
        return (l.pos, l.yaw ?? 0, l.pose ?? "stand")
    }

    public func subtitle(at t: Double) -> CutsceneEvent? {
        def.events.last { ($0.type == "subtitle" || $0.type == "radio") && t >= $0.t && t < $0.t + ($0.duration ?? 3) }
    }

    public func title(at t: Double) -> CutsceneEvent? {
        def.events.last { $0.type == "title" && t >= $0.t && t < $0.t + ($0.duration ?? 4) }
    }

    /// Black overlay alpha. "fade" events ramp from the previous value to `value` over `duration`.
    public func fade(at t: Double) -> Double {
        var alpha = 0.0
        for e in def.events where e.type == "fade" && t >= e.t {
            let d = max(0.001, e.duration ?? 1)
            let target = e.value ?? 1
            alpha = t >= e.t + d ? target : alpha + (target - alpha) * ((t - e.t) / d)
        }
        if t < 0.5 { alpha = max(alpha, 1 - t / 0.5) }     // always fade in from black
        return clamp(alpha, 0, 1)
    }

    public func flash(at t: Double) -> Double {
        def.events.filter { ($0.type == "flash" || $0.type == "explosion") && t >= $0.t && t < $0.t + ($0.duration ?? 0.4) }
            .map { 1 - (t - $0.t) / ($0.duration ?? 0.4) }.max() ?? 0
    }

    public func timeScale(at t: Double) -> Double {
        def.events.last { $0.type == "slowmo" && t >= $0.t && t < $0.t + ($0.duration ?? 2) }?.value ?? 1
    }

    public func staticNoise(at t: Double) -> Double {
        def.events.last { $0.type == "static" && t >= $0.t && t < $0.t + ($0.duration ?? 2) }?.value ?? 0
    }

    /// One-shot events whose time falls in (from, to].
    public func events(from: Double, to: Double) -> [CutsceneEvent] {
        def.events.filter { $0.t > from && $0.t <= to }
    }

    public func choice(at t: Double) -> CutsceneEvent? { def.events.first { $0.type == "choice" && t >= $0.t } }
}
