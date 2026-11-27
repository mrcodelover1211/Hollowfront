import SwiftUI

@main
struct HollowFrontApp: App {
    @State private var app = AppModel()
    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(app)
                .persistentSystemOverlays(.hidden)
                .statusBarHidden()
                .preferredColorScheme(.dark)
        }
    }
}
