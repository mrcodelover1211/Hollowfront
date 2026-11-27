import Foundation
import Observation
import HollowCore

/// Top-level app state: screen routing, profile + save, settings, audio, the live raid, cutscene queue.
@MainActor
@Observable
final class AppModel {
    enum Screen: Equatable {
        case mainMenu, hideout, stash, traders, market, gunsmith, quests, story, stats, settings, preRaid, raid, postRaid, cutscene, hudEditor
    }

    let content: ContentDatabase
    let audio = GameAudio()
    let speech = SpeechVoice()
    var screen: Screen = .mainMenu
    var previousScreen: Screen = .mainMenu
    var raid: RaidController?
    var profile: Profile
    var settings: GameSettings
    var toast: String?
    var cutscene: CutsceneDefinition?
    @ObservationIgnored private var cutsceneQueue: [String] = []
    @ObservationIgnored private var afterCutscene: Screen = .mainMenu
    @ObservationIgnored private let store: SaveStore?
    var lastResult: RaidResult?
    var newAchievements: [String] = []
    var saveError: String?

    var now: Double { Date().timeIntervalSince1970 }

    init() {
        content = ContentDatabase.load { name in
            let base = (name as NSString).deletingPathExtension
            guard let url = Bundle.module.url(forResource: base, withExtension: "json", subdirectory: "Content")
                    ?? Bundle.module.url(forResource: base, withExtension: "json") else { return nil }
            return try? Data(contentsOf: url)
        }
        for issue in content.issues { print("[content] \(issue)") }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        store = docs.map { SaveStore(directory: $0.appendingPathComponent("HollowFront", isDirectory: true)) }
        settings = GameSettings.load()
        var loaded: Profile?
        do { loaded = try store?.load() } catch { saveError = "Save could not be read (\(error)). Starting a new profile; the old file is kept as .bak." }
        profile = loaded ?? Profile.newGame(content: content)
        let report = MetaGame.boot(&profile, content: content, now: now)
        if !report.crafted.isEmpty { toast = "Hideout: \(report.crafted.count) job(s) finished while you were away" }
        if report.fleaSold > 0 { toast = "Flea market: \(report.fleaSold) item(s) sold" }
        if report.insuranceReturned > 0 { toast = "Kreel: \(report.insuranceReturned) insured item(s) returned — check the mailbox" }
        audio.masterVolume = Float(settings.masterVolume)
        if loaded == nil { queueCutscene("intro", then: .mainMenu) }
        save()
    }

    // MARK: persistence
    func save() {
        do { try store?.save(profile, now: now); saveError = nil } catch { saveError = "Save failed: \(error)" }
        settings.save()
    }

    func mutate(_ body: (inout Profile) -> Void) {
        body(&profile)
        save()
    }

    func notify(_ text: String) { toast = text }

    func go(_ s: Screen) {
        previousScreen = screen
        screen = s
        audio.play(.click, at: .zero, volume: 0.4)
    }

    func newGame() {
        profile = Profile.newGame(content: content)
        _ = MetaGame.boot(&profile, content: content, now: now)
        save()
        queueCutscene("intro", then: .mainMenu)
    }

    /// Refresh timers (restock, crafts, flea) — called when opening meta screens.
    func tickMeta() {
        let r = MetaGame.boot(&profile, content: content, now: now)
        if !r.crafted.isEmpty { toast = "Finished: \(r.crafted.compactMap { content.items[$0]?.shortName ?? content.facilities[$0]?.name }.joined(separator: ", "))" }
        save()
    }

    // MARK: raids
    func startRaid(_ config: RaidConfig) {
        let markers = MetaGame.questMarkers(for: config.mapId, profile: profile, content: content)
        let session = RaidSession(content: content, config: config, inventory: profile.loadout, credits: profile.credits,
                                  skills: profile.skills, questMarkers: markers)
        raid = RaidController(session: session, app: self)
        go(.raid)
    }

    func startRange() {
        startRaid(RaidConfig(mapId: RaidSession.rangeMapId, mode: .training, seed: UInt64(now)))
    }

    func finishRaid() {
        guard let raid else { go(.mainMenu); return }
        let (result, kept, lost) = raid.session.finish()
        let firstExtract = result.survived && profile.stats.survived == 0 && result.mode != .training
        newAchievements = MetaGame.applyRaid(result: result, kept: kept, lost: lost, questEvents: raid.session.questEvents,
                                             creditsSpent: raid.session.creditsSpent, skills: raid.session.skills, profile: &profile,
                                             content: content, now: now)
        lastResult = result
        self.raid = nil
        save()
        if firstExtract && !profile.seenCutscenes.contains("first_extract") { queueCutscene("first_extract", then: .postRaid) }
        else { go(.postRaid) }
    }

    // MARK: quests
    func completeQuest(_ q: QuestDefinition, choice: String? = nil) {
        if QuestEngine.complete(q, choice: choice, profile: &profile, content: content, quests: Array(content.quests.values)) {
            notify("Quest complete: \(q.title)")
            newAchievements += Achievements.update(&profile)
            save()
            if let c = q.cutscene { queueCutscene(c, then: screen) }
            if profile.flags.contains("ending_broadcast") && !profile.seenCutscenes.contains("ending_broadcast") { queueCutscene("ending_broadcast", then: .mainMenu) }
            if profile.flags.contains("ending_power") && !profile.seenCutscenes.contains("ending_power") { queueCutscene("ending_power", then: .mainMenu) }
        }
    }

    // MARK: cutscenes
    func queueCutscene(_ id: String, then next: Screen) {
        guard content.cutscenes[id] != nil else { if screen != next { go(next) }; return }
        cutsceneQueue.append(id)
        afterCutscene = next
        if screen != .cutscene { playNextCutscene() }
    }

    func playCutscene(_ id: String) { queueCutscene(id, then: screen == .cutscene ? .story : screen) }

    private func playNextCutscene() {
        guard !cutsceneQueue.isEmpty else { cutscene = nil; go(afterCutscene); return }
        let id = cutsceneQueue.removeFirst()
        cutscene = content.cutscenes[id]
        profile.seenCutscenes.insert(id)
        save()
        screen = .cutscene
    }

    func cutsceneFinished(choice: String? = nil) {
        speech.stop()
        playNextCutscene()
    }
}

struct GameSettings: Codable, Equatable {
    enum Quality: String, Codable, CaseIterable { case low, medium, high }
    var lookSensitivity = 1.0
    var adsSensitivity = 0.55
    var gyroAim = false
    var gyroSensitivity = 1.0
    var invertY = false
    var showFPS = true
    var fpsCap = 60
    var quality: Quality = .medium
    var masterVolume = 1.0
    var subtitles = true
    var voices = true
    var colorblindHitMarkers = false
    var hud = HUDLayout.default
    var drawDistance: Double { switch quality { case .low: 120; case .medium: 180; case .high: 260 } }
    var shadows: Bool { quality != .low }

    static let key = "hollowfront.settings"
    static func load() -> GameSettings {
        guard let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(GameSettings.self, from: d) else { return GameSettings() }
        return s
    }
    func save() { if let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) } }

    init() {}
    // Tolerant decoding so adding settings never resets the user's HUD layout.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GameSettings()
        lookSensitivity = (try? c.decode(Double.self, forKey: .lookSensitivity)) ?? d.lookSensitivity
        adsSensitivity = (try? c.decode(Double.self, forKey: .adsSensitivity)) ?? d.adsSensitivity
        gyroAim = (try? c.decode(Bool.self, forKey: .gyroAim)) ?? d.gyroAim
        gyroSensitivity = (try? c.decode(Double.self, forKey: .gyroSensitivity)) ?? d.gyroSensitivity
        invertY = (try? c.decode(Bool.self, forKey: .invertY)) ?? d.invertY
        showFPS = (try? c.decode(Bool.self, forKey: .showFPS)) ?? d.showFPS
        fpsCap = (try? c.decode(Int.self, forKey: .fpsCap)) ?? d.fpsCap
        quality = (try? c.decode(Quality.self, forKey: .quality)) ?? d.quality
        masterVolume = (try? c.decode(Double.self, forKey: .masterVolume)) ?? d.masterVolume
        subtitles = (try? c.decode(Bool.self, forKey: .subtitles)) ?? d.subtitles
        voices = (try? c.decode(Bool.self, forKey: .voices)) ?? d.voices
        colorblindHitMarkers = (try? c.decode(Bool.self, forKey: .colorblindHitMarkers)) ?? d.colorblindHitMarkers
        hud = (try? c.decode(HUDLayout.self, forKey: .hud)) ?? d.hud
    }
}
