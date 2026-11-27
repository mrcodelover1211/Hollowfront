import Foundation
import Observation
import HollowCore

/// Top-level app state: which screen is showing, loaded content, settings, audio, the live raid.
@MainActor
@Observable
final class AppModel {
    enum Screen: Equatable { case mainMenu, raid, postRaid }

    let content: ContentDatabase
    let audio = GameAudio()
    var screen: Screen = .mainMenu
    var raid: RaidController?
    var settings = Settings()

    init() {
        content = ContentDatabase.load { name in
            let base = (name as NSString).deletingPathExtension
            guard let url = Bundle.module.url(forResource: base, withExtension: "json", subdirectory: "Content")
                    ?? Bundle.module.url(forResource: base, withExtension: "json") else { return nil }
            return try? Data(contentsOf: url)
        }
        for issue in content.issues { print("[content] \(issue)") }
    }

    func startTraining() {
        raid = RaidController(content: content, audio: audio, settings: settings)
        screen = .raid
    }

    func leaveRaid() {
        raid = nil
        screen = .mainMenu
    }
}

struct Settings: Codable, Equatable {
    var lookSensitivity = 1.0
    var adsSensitivity = 0.55
    var showFPS = true
    var masterVolume = 1.0
    var colorblindHitMarkers = false
}
