import Combine
import SwiftUI
import UIKit

/// The web app's phone tab bar (src/components/TabBar.tsx and the "Seară de lux" CSS): a dark
/// floating capsule, muted outline icons, and a gold bubble that slides to the open tab, where the
/// icon turns solid and dark. The Listă tab carries a red count. The system tab bar is hidden;
/// pages that take the whole screen (a recipe, the editor) hide this one too.
struct KTTabItem<Value: Hashable>: Identifiable {
    let value: Value
    let label: String
    let glyph: TabGlyph
    var badge = 0
    var id: Value { value }
}

struct KTTabBar<Value: Hashable>: View {
    let items: [KTTabItem<Value>]
    @Binding var selection: Value
    var night = false
    @Namespace private var bubble
    /// Where the finger is while it slides along the bar (in the row of tabs), or nil.
    @State private var dragX: CGFloat?
    @State private var rowWidth: CGFloat = 0

    private static var spacing: CGFloat { 2 }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(items) { item in
                tab(item)
            }
        }
        .background(alignment: .leading) { lens }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
        // Hold and slide along the bar: the bubble follows the finger, each tab it passes ticks,
        // and the tab under the finger opens when it lifts (like the iOS tab bar).
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .local)
                .onChanged { v in
                    let before = dragX.map(index(at:))
                    dragX = v.location.x
                    if let before, before != index(at: v.location.x) { Haptics.select() }
                }
                .onEnded { v in
                    let i = index(at: v.location.x)
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.8)) {
                        dragX = nil
                        if items.indices.contains(i), items[i].value != selection { selection = items[i].value }
                    }
                }
        )
        .padding(7)
        .background { barBackground }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
        .environment(\.colorScheme, .dark)
        // The bar has a fixed height (KTTabBarMetrics) and five labels side by side: like the
        // system tab bar it keeps its size with big text, and a long press shows the label large.
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    // MARK: Sliding along the bar

    private var tabWidth: CGFloat {
        let n = CGFloat(max(items.count, 1))
        return max(0, (rowWidth - Self.spacing * (n - 1)) / n)
    }

    private func index(at x: CGFloat) -> Int {
        guard rowWidth > 0, !items.isEmpty else { return 0 }
        return min(items.count - 1, max(0, Int(x / (rowWidth / CGFloat(items.count)))))
    }

    /// The tab that shows as open: the one under the finger while sliding, else the selected one.
    private var shownIndex: Int? {
        if let dragX { return index(at: dragX) }
        return items.firstIndex { $0.value == selection }
    }

    /// While the finger slides, the bubble is lifted off the bar and follows it exactly: a drop of
    /// Liquid Glass on iOS 26, the gold capsule before.
    @ViewBuilder private var lens: some View {
        if let dragX, tabWidth > 0 {
            let x = min(max(dragX - tabWidth / 2, -4), rowWidth - tabWidth + 4)
            Group {
                if #available(iOS 26, *) {
                    Capsule(style: .continuous)
                        .fill(Theme.accent.opacity(0.35))
                        .glassEffect(.regular.tint(Theme.accent.opacity(0.45)).interactive(), in: Capsule(style: .continuous))
                } else {
                    Capsule(style: .continuous)
                        .fill(Theme.accent.opacity(0.9))
                        .shadow(color: Theme.accent.opacity(0.35), radius: 10, y: 4)
                }
            }
            .frame(width: tabWidth, height: 50)
            .scaleEffect(1.12)
            .offset(x: x)
            .allowsHitTesting(false)
            .transition(.opacity.combined(with: .scale(scale: 0.9)))
        }
    }

    @ViewBuilder private var barBackground: some View {
        let tint = night ? Color(red: 26 / 255, green: 24 / 255, blue: 30 / 255) : Color(red: 30 / 255, green: 26 / 255, blue: 23 / 255)
        if #available(iOS 26, *) {
            // Liquid Glass, tinted dark enough that the labels stay readable over photos.
            Capsule(style: .continuous)
                .fill(tint.opacity(0.55))
                .glassEffect(.regular.tint(tint.opacity(0.5)), in: Capsule(style: .continuous))
                .shadow(color: .black.opacity(0.45), radius: 17, y: 12)
        } else {
            Capsule(style: .continuous)
                .fill(tint.opacity(0.94))
                .background(.ultraThinMaterial, in: Capsule(style: .continuous))
                .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.06)))
                .shadow(color: .black.opacity(0.55), radius: 17, y: 12)
        }
    }

    private func tab(_ item: KTTabItem<Value>) -> some View {
        let on = items.firstIndex { $0.value == item.value } == shownIndex
        let bubbleShown = on && dragX == nil
        return Button {
            guard item.value != selection else { return }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { selection = item.value }
        } label: {
            VStack(spacing: 1) {
                TabIcon(glyph: item.glyph, solid: on)
                    .frame(width: 32, height: 28)
                    .overlay(alignment: .topTrailing) {
                        if item.badge > 0 {
                            Text(item.badge > 99 ? "99+" : "\(item.badge)")
                                .font(.custom(AppFont.bodyBold, size: 11, relativeTo: .caption2))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Capsule().fill(night ? Theme.Night.danger : Theme.danger))
                                .offset(x: 8, y: -4)
                        }
                    }
                Text(item.label)
                    .font(.custom(on ? AppFont.bodyBold : AppFont.bodySemibold, size: 11.2, relativeTo: .caption2))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Theme.onAccent : (night ? Theme.Night.muted : Theme.muted))
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background {
                if bubbleShown {
                    Capsule(style: .continuous)
                        .fill(Theme.accent)
                        .shadow(color: Theme.accent.opacity(0.3), radius: 8, y: 4)
                        .matchedGeometryEffect(id: "bubble", in: bubble)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(TabPressStyle())
        .accessibilityLabel(item.badge > 0 ? "\(item.label), \(item.badge) de luat" : item.label)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            TabIcon(glyph: item.glyph, solid: on)
            Text(item.label)
        }
    }
}

/// The web's `.tab:active { transform: scale(.94) }`.
private struct TabPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

/// Pages that take the whole screen ask for the tab bar to go away while they are open.
@MainActor @Observable
final class TabBarModel {
    private(set) var hiders = 0
    /// The on-screen keyboard is up: the bar steps aside instead of riding on top of it (it took
    /// most of the screen above the keyboard and covered the buttons under a text field).
    var keyboardUp = false
    var hidden: Bool { hiders > 0 || keyboardUp }
    func hide() { hiders += 1 }
    func show() { hiders = max(0, hiders - 1) }
}

extension View {
    /// Hides the app's tab bar while this view is on screen (a recipe, the editor), like the web.
    func hidesAppTabBar() -> some View { modifier(HidesTabBar()) }

    /// The app's own tab bar under `content`, with the system bar hidden.
    func appTabBar<Value: Hashable>(_ items: [KTTabItem<Value>], selection: Binding<Value>, night: Bool = false) -> some View {
        modifier(AppTabBarHost(items: items, selection: selection, night: night))
    }
}

private struct HidesTabBar: ViewModifier {
    @Environment(TabBarModel.self) private var bar: TabBarModel?

    func body(content: Content) -> some View {
        content
            .onAppear { bar?.hide() }
            .onDisappear { bar?.show() }
    }
}

private struct AppTabBarHost<Value: Hashable>: ViewModifier {
    let items: [KTTabItem<Value>]
    @Binding var selection: Value
    let night: Bool
    @State private var bar = TabBarModel()

    func body(content: Content) -> some View {
        content
            .environment(bar)
            .overlay(alignment: .bottom) {
                if !bar.hidden {
                    KTTabBar(items: items, selection: $selection, night: night)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: bar.hidden)
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                bar.keyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                bar.keyboardUp = false
            }
    }
}

extension View {
    /// Room for the app's tab bar under a tab's content, so the end of a list and the mini player
    /// stay above it (a TabView does not pass a safe-area inset on to its tabs).
    func tabBarRoom() -> some View { modifier(TabBarRoom()) }
}

private struct TabBarRoom: ViewModifier {
    @Environment(TabBarModel.self) private var bar: TabBarModel?

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: bar.map { $0.hidden ? 0 : KTTabBarMetrics.height } ?? 0)
        }
    }
}

enum KTTabBarMetrics {
    /// The bar's height over the bottom safe area: 50 tab + 2 × 7 padding + 4 below.
    static let height: CGFloat = 68
}
