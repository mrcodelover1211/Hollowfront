import SwiftUI

@main
struct HollowFrontApp: App {
    @State private var session = GameSession()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .persistentSystemOverlays(.hidden)
                .statusBarHidden()
        }
    }
}
