import SwiftUI

/// Positions/sizes of every touch button, as fractions of the screen. Editable in the HUD editor, saved in settings.
struct HUDLayout: Codable, Equatable {
    struct Placement: Codable, Equatable { var x: Double; var y: Double; var scale: Double = 1 }
    var buttons: [String: Placement]

    static let `default` = HUDLayout(buttons: [
        "fire": .init(x: 0.86, y: 0.62, scale: 1.25),
        "fireLeft": .init(x: 0.08, y: 0.42, scale: 0.85),
        "ads": .init(x: 0.94, y: 0.45),
        "reload": .init(x: 0.76, y: 0.82),
        "jump": .init(x: 0.94, y: 0.82),
        "crouch": .init(x: 0.86, y: 0.92, scale: 0.85),
        "swap": .init(x: 0.76, y: 0.12, scale: 0.85),
        "mode": .init(x: 0.66, y: 0.12, scale: 0.75),
        "interact": .init(x: 0.62, y: 0.55),
        "meds": .init(x: 0.66, y: 0.88, scale: 0.85),
        "inventory": .init(x: 0.94, y: 0.12, scale: 0.85),
        "grenade": .init(x: 0.56, y: 0.88, scale: 0.8),
        "leanL": .init(x: 0.70, y: 0.30, scale: 0.7),
        "leanR": .init(x: 0.78, y: 0.30, scale: 0.7),
        "light": .init(x: 0.56, y: 0.12, scale: 0.7),
    ])

    func placement(_ id: String) -> Placement { buttons[id] ?? Self.default.buttons[id] ?? .init(x: 0.5, y: 0.5) }
}
