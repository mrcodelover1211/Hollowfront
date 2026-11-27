import SwiftUI
import RealityKit
import HollowCore

/// Animated 3D main-menu background: the camera drifts slowly over Kessel Farmlands at dusk.
struct MenuBackgroundView: View {
    @Environment(AppModel.self) private var app
    @State private var sub: EventSubscription?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            let session = RaidSession(content: app.content, config: RaidConfig(mapId: "map.kessel", mode: .training, timeOfDay: .dusk, seed: 1),
                                      inventory: PlayerInventory())
            let r = WorldRenderer(manifest: app.content.assets, drawDistance: 160, shadows: false)
            content.add(r.buildMap(session))
            content.add(r.root)
            var t: Double = 0
            sub = content.subscribe(to: SceneEvents.Update.self) { e in
                let dt = e.deltaTime
                MainActor.assumeIsolated {
                    t += dt
                    let a = Float(t * 0.03)
                    r.camera.position = [cos(a) * 120, 34 + sin(a * 2) * 6, sin(a) * 120]
                    r.camera.look(at: [-30, 6, -20], from: r.camera.position, relativeTo: nil)
                }
            }
        }
        .onDisappear { sub?.cancel(); sub = nil }
        .allowsHitTesting(false)
    }
}
