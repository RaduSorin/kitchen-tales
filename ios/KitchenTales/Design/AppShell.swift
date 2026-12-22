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
    @Environment(\.dynamicTypeSize) private var size
    @Environment(StoryPlayer.self) private var player
    @Environment(AreaModel.self) private var area

    private var accent: Color { area.current == .stories ? FamilyPalette.stories.accent : Theme.accent }

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
                .tint(accent)
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory(isEnabled: !size.isAccessibilitySize && player.current != nil) { AccessoryMiniPlayer() }
        } else if #available(iOS 26, *) {
            content
                .tint(accent)
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content.tint(accent)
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
                let initial = Self.initial(auth.account?.displayName)
                Group {
                    if initial.isEmpty { Image(systemName: "person") } else { Text(initial) }
                }.familyCircle()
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
            Button { area.addingStory = true } label: {
                Image(systemName: "plus").familyCircle(.stories)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Poveste nouă")
        }
    }
}
