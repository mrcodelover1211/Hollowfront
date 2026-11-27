import SwiftUI
import RealityKit
import HollowCore

/// First-person RealityKit view of the current raid (virtual camera, no AR).
struct GameView: View {
    let raid: RaidController
    @Environment(AppModel.self) private var app
    @State private var updateSubscription: EventSubscription?
    @State private var renderer: WorldRenderer?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            let r = WorldRenderer(manifest: raid.content.assets)
            content.add(r.buildMap(raid.blocks))
            content.add(r.root)
            renderer = r
            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                let dt = event.deltaTime
                MainActor.assumeIsolated {
                    raid.tick(dt: dt)
                    r.update(raid: raid)
                }
            }
        }
        .ignoresSafeArea()
        .onDisappear { updateSubscription?.cancel(); updateSubscription = nil }
    }
}
