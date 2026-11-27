import AVFoundation

/// Text-to-speech for cutscenes and dialogue: per-character pitch so it works without voice actors.
@MainActor
final class SpeechVoice {
    private let synth = AVSpeechSynthesizer()
    var enabled = true

    func say(_ text: String, pitch: Double, rate: Float = 0.5, radio: Bool = false) {
        guard enabled, !text.isEmpty else { return }
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.pitchMultiplier = Float(min(2, max(0.5, pitch)))
        u.rate = rate
        u.volume = radio ? 0.75 : 0.95
        u.voice = AVSpeechSynthesisVoice(language: "en-GB") ?? AVSpeechSynthesisVoice(language: "en-US")
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}
