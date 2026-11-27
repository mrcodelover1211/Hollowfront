import SwiftUI
import HollowCore

enum Theme {
    static let bg = Color(red: 0.07, green: 0.075, blue: 0.07)
    static let panel = Color(white: 1, opacity: 0.05)
    static let panelStrong = Color(white: 1, opacity: 0.09)
    static let accent = Color(red: 0.95, green: 0.55, blue: 0.15)
    static let text = Color(white: 0.92)
    static let dim = Color(white: 0.6)
    static let good = Color(red: 0.4, green: 0.8, blue: 0.4)
    static let bad = Color(red: 0.9, green: 0.3, blue: 0.25)
    static func title(_ size: CGFloat = 28) -> Font { .system(size: size, weight: .black, design: .monospaced) }
    static func mono(_ size: CGFloat = 13, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w, design: .monospaced) }

    static func rarity(_ r: Rarity) -> Color {
        switch r {
        case .common: Color(white: 0.55)
        case .uncommon: Color(red: 0.3, green: 0.6, blue: 0.3)
        case .rare: Color(red: 0.25, green: 0.45, blue: 0.8)
        case .epic: Color(red: 0.55, green: 0.3, blue: 0.75)
        case .legendary: Color(red: 0.85, green: 0.65, blue: 0.15)
        case .exotic: Color(red: 0.8, green: 0.2, blue: 0.2)
        }
    }

    static func credits(_ v: Int) -> String {
        let f = NumberFormatter(); f.numberStyle = .decimal; f.groupingSeparator = ","
        return (f.string(from: NSNumber(value: v)) ?? "\(v)") + " VC"
    }
}

struct Panel<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { Text(title.uppercased()).font(Theme.mono(12, .bold)).foregroundStyle(Theme.accent) }
            content
        }
        .padding(12)
        .background(Theme.panel, in: RoundedRectangle(cornerRadius: 6))
    }
}

struct ScreenHeader: View {
    let title: String
    var subtitle: String?
    @Environment(AppModel.self) private var app
    var back: AppModel.Screen = .mainMenu
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Button { app.go(back) } label: { Label("BACK", systemImage: "chevron.left").font(Theme.mono(14, .bold)) }
                .buttonStyle(.plain).foregroundStyle(Theme.accent)
            Text(title.uppercased()).font(Theme.title(26)).foregroundStyle(Theme.text).padding(.leading, 12)
            if let subtitle { Text(subtitle).font(Theme.mono(12)).foregroundStyle(Theme.dim) }
            Spacer()
            Text("LVL \(app.profile.level)").font(Theme.mono(13, .bold)).foregroundStyle(Theme.dim)
            Text(Theme.credits(app.profile.credits)).font(Theme.mono(15, .bold)).foregroundStyle(Theme.accent).padding(.leading, 12)
        }
        .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 8)
    }
}

struct ActionButton: View {
    let title: String
    var icon: String?
    var tint: Color = Theme.accent
    var enabled = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title).font(Theme.mono(13, .bold))
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
            .foregroundStyle(enabled ? Color.black : Theme.dim)
            .background(enabled ? tint : Theme.panelStrong, in: RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain).disabled(!enabled)
    }
}

struct StatBar: View {
    let label: String
    let value: Double
    let max: Double
    var better: Double? = nil   // compare value (gunsmith preview)
    var body: some View {
        HStack {
            Text(label).font(Theme.mono(11)).foregroundStyle(Theme.dim).frame(width: 110, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(Theme.panelStrong)
                    Rectangle().fill(Theme.accent.opacity(0.8)).frame(width: g.size.width * CGFloat(min(1, value / max)))
                }
            }
            .frame(height: 6)
            Text(value >= 100 ? String(format: "%.0f", value) : String(format: "%.1f", value)).font(Theme.mono(11)).foregroundStyle(Theme.text).frame(width: 52, alignment: .trailing)
        }
    }
}

struct Toast: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        if let t = app.toast {
            Text(t).font(Theme.mono(13, .bold)).foregroundStyle(.black).padding(10).background(Theme.accent, in: Capsule())
                .padding(.top, 10)
                .task(id: t) { try? await Task.sleep(nanoseconds: 3_000_000_000); if app.toast == t { app.toast = nil } }
        }
    }
}
