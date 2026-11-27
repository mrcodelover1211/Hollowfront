import SwiftUI
import RealityKit
import HollowCore

/// First-person RealityKit view. Uses a virtual (non-AR) camera driven by `PlayerMovement`.
struct GameView: View {
    @Environment(GameSession.self) private var session
    @State private var updateSubscription: EventSubscription?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            let world = ArenaBuilder.build(manifest: session.content.assets)
            content.add(world)

            let camera = PerspectiveCamera()
            camera.name = "fpCamera"
            camera.camera.fieldOfViewInDegrees = 70
            camera.camera.near = 0.05
            camera.camera.far = 500
            content.add(camera)

            updateSubscription = content.subscribe(to: SceneEvents.Update.self) { event in
                let dt = event.deltaTime
                MainActor.assumeIsolated {
                    session.tick(dt: dt)
                    let p = session.player
                    camera.position = [Float(p.position.x), Float(p.position.y + p.eyeHeight), Float(p.position.z)]
                    camera.orientation = simd_quatf(angle: Float(p.yaw), axis: [0, 1, 0])
                        * simd_quatf(angle: Float(p.pitch), axis: [1, 0, 0])
                }
            }
        }
        .ignoresSafeArea()
    }
}
