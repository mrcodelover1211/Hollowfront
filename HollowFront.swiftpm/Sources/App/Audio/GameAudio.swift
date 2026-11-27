import AVFoundation
import HollowCore

/// 3D positional audio on AVAudioEngine. Sounds are synthesized at launch so the game works with no audio
/// files. Bundled .m4a/.caf files with the same id (e.g. "sfx.rifle.m4a") replace the synthesized version.
@MainActor
final class GameAudio {
    enum Sound: String, CaseIterable { case rifle, pistol, impact, hitmarker, footstep, reload, empty, click, door, extract }

    private let engine = AVAudioEngine()
    private let environment = AVAudioEnvironmentNode()
    private var buffers: [Sound: AVAudioPCMBuffer] = [:]
    private var pool: [AVAudioPlayerNode] = []
    private var cursor = 0
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private(set) var running = false
    var masterVolume: Float = 1 { didSet { environment.outputVolume = masterVolume } }

    init() {
        guard let format else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
        } catch { print("[audio] session: \(error)") }
        engine.attach(environment)
        engine.connect(environment, to: engine.mainMixerNode, format: nil)
        environment.distanceAttenuationParameters.distanceAttenuationModel = .inverse
        environment.distanceAttenuationParameters.referenceDistance = 2
        environment.distanceAttenuationParameters.maximumDistance = 400
        environment.reverbParameters.enable = true
        environment.reverbParameters.loadFactoryReverbPreset(.mediumHall)
        environment.reverbParameters.level = -18
        for _ in 0..<24 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: environment, format: format)
            node.renderingAlgorithm = .HRTFHQ
            node.reverbBlend = 0.15
            pool.append(node)
        }
        for s in Sound.allCases { buffers[s] = loadFile(s) ?? synthesize(s, format: format) }
        start()
    }

    func start() {
        guard !running else { return }
        do { try engine.start(); running = true } catch { print("[audio] engine start failed: \(error)") }
    }

    /// Update the listener from the camera.
    func setListener(position p: Vec3, yaw: Double, pitch: Double) {
        environment.listenerPosition = AVAudio3DPoint(x: Float(p.x), y: Float(p.y), z: Float(p.z))
        let deg = Float(-yaw * 180 / .pi)
        environment.listenerAngularOrientation = AVAudio3DAngularOrientation(yaw: deg, pitch: Float(pitch * 180 / .pi), roll: 0)
    }

    /// Play a one-shot at a world position. `occluded` muffles it (sound through walls).
    func play(_ s: Sound, at p: Vec3, volume: Float = 1, occluded: Bool = false, pitchVariance: Float = 0.06) {
        guard running, let buf = buffers[s], !pool.isEmpty else { return }
        let node = pool[cursor]; cursor = (cursor + 1) % pool.count
        node.stop()
        node.position = AVAudio3DPoint(x: Float(p.x), y: Float(p.y), z: Float(p.z))
        node.occlusion = occluded ? -24 : 0
        node.volume = volume * Float.random(in: (1 - pitchVariance)...(1 + pitchVariance))
        node.rate = Float.random(in: (1 - pitchVariance)...(1 + pitchVariance))
        node.scheduleBuffer(buf, at: nil, options: [.interrupts])
        node.play()
    }

    private func loadFile(_ s: Sound) -> AVAudioPCMBuffer? {
        for ext in ["m4a", "caf", "wav"] {
            guard let url = Bundle.module.url(forResource: "sfx.\(s.rawValue)", withExtension: ext),
                  let file = try? AVAudioFile(forReading: url),
                  let fmt = format,
                  let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(file.length)) else { continue }
            // Only accept mono 44.1k files (that's what the pipeline produces); otherwise synthesize.
            guard file.processingFormat.channelCount == 1, file.processingFormat.sampleRate == 44_100 else { continue }
            do { try file.read(into: buf); return buf } catch { continue }
        }
        return nil
    }

    /// Procedural sound design: filtered noise bursts with envelopes.
    private func synthesize(_ s: Sound, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let sr = 44_100.0
        let dur = Self.duration(s)
        let frames = AVAudioFrameCount(dur * sr)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let ch = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = frames
        var r: UInt64 = 0x1234_5678 &+ UInt64(Sound.allCases.firstIndex(of: s) ?? 0) &* 7919
        var lp = 0.0
        for i in 0..<Int(frames) {
            let v = Self.sample(s, t: Double(i) / sr, r: &r, lp: &lp)
            ch[i] = Float(max(-1, min(1, v)))
        }
        return buf
    }

    private static func duration(_ s: Sound) -> Double {
        switch s {
        case .rifle: 0.9; case .pistol: 0.5; case .impact: 0.12; case .hitmarker: 0.06; case .footstep: 0.14
        case .reload: 0.35; case .empty: 0.05; case .click: 0.03; case .door: 0.6; case .extract: 1.2
        }
    }

    private static func sample(_ s: Sound, t: Double, r: inout UInt64, lp: inout Double) -> Double {
        switch s {
        case .rifle:
            let n = noise(&r); lp += (n - lp) * (t < 0.01 ? 0.9 : 0.18)
            return (lp * exp(-t * 9) + sin(t * 2 * .pi * 58) * exp(-t * 25) * 0.8) * 0.95
        case .pistol:
            let n = noise(&r); lp += (n - lp) * 0.3
            return (lp * exp(-t * 16) + sin(t * 2 * .pi * 90) * exp(-t * 35) * 0.5) * 0.85
        case .impact:
            let n = noise(&r); lp += (n - lp) * 0.5; return lp * exp(-t * 45) * 0.7
        case .hitmarker: return sin(t * 2 * .pi * 2400) * exp(-t * 70) * 0.4
        case .footstep:
            let n = noise(&r); lp += (n - lp) * 0.08; return lp * exp(-t * 35) * 1.4
        case .reload: return (t < 0.02 || (t > 0.22 && t < 0.24)) ? noise(&r) * 0.7 : 0
        case .empty: return noise(&r) * exp(-t * 120) * 0.5
        case .click: return sin(t * 2 * .pi * 1500) * exp(-t * 150) * 0.3
        case .door:
            let n = noise(&r); lp += (n - lp) * 0.05; return (lp * 2 + sin(t * 2 * .pi * 120) * 0.2) * exp(-t * 5)
        case .extract: return sin(t * 2 * .pi * (440 + 220 * floor(t * 4))) * 0.25 * exp(-t * 1.5)
        }
    }
}

private func noise(_ r: inout UInt64) -> Double {
    r ^= r << 13; r ^= r >> 7; r ^= r << 17
    return Double(r % 20_000) / 10_000 - 1
}
