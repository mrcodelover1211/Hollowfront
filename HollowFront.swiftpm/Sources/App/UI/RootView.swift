import SwiftUI
import HollowCore

struct RootView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch app.screen {
            case .mainMenu: MainMenuView()
            case .raid:
                if let raid = app.raid { RaidScreen(raid: raid) } else { MainMenuView() }
            case .postRaid: MainMenuView()
            }
        }
    }
}

struct RaidScreen: View {
    let raid: RaidController
    @Environment(AppModel.self) private var app
    var body: some View {
        ZStack {
            GameView(raid: raid)
            TouchControls(raid: raid)
            HUDOverlay(raid: raid)
            VStack {
                HStack {
                    Spacer()
                    Button("LEAVE") { app.leaveRaid() }
                        .font(.caption.bold()).padding(8).background(.black.opacity(0.5), in: Capsule())
                        .padding(.top, 14).padding(.trailing, 280)
                }
                Spacer()
            }
        }
    }
}

struct MainMenuView: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(white: 0.08), Color(red: 0.12, green: 0.1, blue: 0.08)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(alignment: .leading, spacing: 18) {
                Text("HOLLOW FRONT").font(.system(size: 64, weight: .black, design: .monospaced)).foregroundStyle(.white)
                Text("VARASK PENINSULA · EXCLUSION ZONE").font(.headline.monospaced()).foregroundStyle(.orange)
                Spacer().frame(height: 30)
                MenuButton(title: "SHOOTING RANGE") { app.startTraining() }
            }
            .padding(60)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct MenuButton: View {
    let title: String
    var subtitle: String? = nil
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.weight(.heavy).monospaced())
                if let subtitle { Text(subtitle).font(.caption.monospaced()).opacity(0.7) }
            }
            .foregroundStyle(enabled ? .white : .gray)
            .padding(.vertical, 10).padding(.horizontal, 18)
            .frame(minWidth: 320, alignment: .leading)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
            .overlay(Rectangle().fill(Color.orange).frame(width: 3), alignment: .leading)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
