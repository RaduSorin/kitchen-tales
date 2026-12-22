import SwiftUI

// The app's frame, now the system's own: the iOS tab bar (Liquid Glass on iOS 26, the finger can
// slide along it, it shrinks while you scroll down), the mini player as the tab view's bottom
// accessory like in Music, and the two round buttons at the top of Acasă (Profil, Poveste nouă).

extension View {
    /// The tab bar's behaviour and the mini player, on a TabView of either side of the app.
    func appShell() -> some View { modifier(AppShell()) }

    /// Hides the tab bar while this page is open (a recipe).
    func hidesAppTabBar() -> some View { toolbar(.hidden, for: .tabBar) }
}

private struct AppShell: ViewModifier {
    @Environment(StoryPlayer.self) private var player

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
                .tint(Theme.accent)
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory(isEnabled: player.current != nil) { AccessoryMiniPlayer() }
        } else if #available(iOS 26, *) {
            content
                .tint(Theme.accent)
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content.tint(Theme.accent)
        }
    }
}

/// The mini player in the tab view's accessory: full above the tab bar, smaller beside it once the
/// tab bar has shrunk.
@available(iOS 26.1, *)
private struct AccessoryMiniPlayer: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        MiniPlayer(inAccessory: true, compact: placement == .inline)
    }
}

/// Your initial in a round glass button at the top right of Acasă: opens Profil.
struct ProfileButton: View {
    @Environment(AuthModel.self) private var auth
    @Environment(AreaModel.self) private var area
    @Environment(KidMode.self) private var kid

    var body: some View {
        if !kid.active {
            Button { area.profileOpen = true } label: {
                Text(Self.initial(auth.account?.displayName))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(LinearGradient(colors: [Color(hex: 0xE7A26B), Color(hex: 0xC4664A)],
                                                             startPoint: .topLeading, endPoint: .bottomTrailing)))
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.12)))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Profil")
        }
    }

    static func initial(_ name: String?) -> String {
        String((name ?? "").prefix(1)).uppercased()
    }
}

/// "+" at the top of Acasă on the stories side: opens Poveste nouă (not in kid mode).
struct AddStoryButton: View {
    @Environment(AreaModel.self) private var area
    @Environment(KidMode.self) private var kid

    var body: some View {
        if !kid.active {
            RoundPlusButton(label: "Poveste nouă") { area.addingStory = true }
        }
    }
}

/// The round "+" at the top of Acasă: something new on this side, a story or a recipe.
struct RoundPlusButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(width: 40, height: 40)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Theme.ink.opacity(0.12)))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
    }
}
