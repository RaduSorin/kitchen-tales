import SwiftUI

extension View {
    /// The tab bar's behaviour and the mini player, on a TabView of either side of the app.
    func appShell() -> some View { modifier(AppShell()) }

    /// Hides the tab bar while this page is open (a recipe), in a stack with `tabBarForPages`.
    func hidesAppTabBar() -> some View { modifier(HidesTabBar()) }

    /// Around a tab's NavigationStack: the tab bar is hidden while a page in it asks for that.
    func tabBarForPages() -> some View { modifier(TabBarForPages()) }
}

/// The pages of one stack that want the tab bar out of the way.
@MainActor @Observable
final class TabBarPages {
    var hiding: Set<UUID> = []
}

extension EnvironmentValues {
    @Entry var tabBarPages: TabBarPages?
}

private struct HidesTabBar: ViewModifier {
    @Environment(\.tabBarPages) private var pages
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { pages?.hiding.insert(id) }
            .onDisappear { pages?.hiding.remove(id) }
    }
}

/// The stack decides, not the page: with the zoom transition iOS can keep a closed page's
/// `.hidden`, and the tab bar did not come back.
private struct TabBarForPages: ViewModifier {
    @State private var pages = TabBarPages()

    func body(content: Content) -> some View {
        content
            .environment(\.tabBarPages, pages)
            .toolbar(pages.hiding.isEmpty ? .visible : .hidden, for: .tabBar)
    }
}

private struct AppShell: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(StoryPlayer.self) private var player
    @Environment(AreaModel.self) private var area
    @State private var typing = false

    private var accent: Color { area.current == .stories ? FamilyPalette.stories.accent : Theme.accent }

    func body(content: Content) -> some View {
        tabs(content)
            .environment(\.familyKeyboardVisible, typing)
            .trackKeyboard($typing)
    }

    /// The tab bar keeps its size. Shrinking on scroll left one small button, also after coming back
    /// from a recipe, and the way to the other tabs seemed gone.
    @ViewBuilder private func tabs(_ content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
                .tint(accent)
                .tabBarMinimizeBehavior(.never)
                .tabViewBottomAccessory(isEnabled: MiniPlayerHost.current(size: size) == .accessory && player.current != nil) {
                    AccessoryMiniPlayer()
                }
        } else if #available(iOS 26, *) {
            content
                .tint(accent)
                .tabBarMinimizeBehavior(.never)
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
        MiniPlayer(inAccessory: true, inline: placement == .inline)
    }
}

/// Your initial in the navigation bar of Azi: opens Profil.
struct ProfileBarButton: View {
    var ink: Color?
    @Environment(AuthModel.self) private var auth
    @Environment(AreaModel.self) private var area

    var body: some View {
        let initial = ProfileButton.initial(auth.account?.displayName)
        Button { area.profileOpen = true } label: {
            Group {
                if initial.isEmpty {
                    Image(systemName: "person")
                } else {
                    Text(initial).font(.headline).frame(minWidth: 24)
                }
            }
            .leadBarInk(ink)
        }
        .accessibilityLabel("Profil")
    }
}

/// Your initial in a round button at the top right of Povești: opens Profil.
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

/// "+" in the bar of Povești: opens Poveste nouă (not in kid mode).
struct AddStoryBarButton: View {
    var ink: Color?
    @Environment(AreaModel.self) private var area

    var body: some View {
        Button { area.addingStory = true } label: { Image(systemName: "plus").leadBarInk(ink) }
            .accessibilityLabel("Poveste nouă")
    }
}
