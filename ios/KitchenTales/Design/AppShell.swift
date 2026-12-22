import SwiftUI

// The app's frame, now the system's own: the iOS tab bar (Liquid Glass on iOS 26, the finger can
// slide along it, it shrinks while you scroll down), the mini player as the tab view's bottom
// accessory like in Music.

extension View {
    /// The tab bar's behaviour, its tint (the side on screen) and the mini player.
    func appShell(tales: Bool) -> some View { modifier(AppShell(tint: SidePalette.of(tales: tales).accent)) }

    /// Hides the tab bar while this page is open (a recipe).
    func hidesAppTabBar() -> some View { toolbar(.hidden, for: .tabBar) }
}

private struct AppShell: ViewModifier {
    let tint: Color
    @Environment(StoryPlayer.self) private var player

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
                .tint(tint)
                .tabBarMinimizeBehavior(.onScrollDown)
                .tabViewBottomAccessory(isEnabled: player.current != nil) { AccessoryMiniPlayer() }
        } else if #available(iOS 26, *) {
            content
                .tint(tint)
                .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            content.tint(tint)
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

