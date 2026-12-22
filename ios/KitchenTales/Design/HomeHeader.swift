import SwiftUI

// The top of the two first pages (Rețete and Povești): the logo with the app's name, round icon
// buttons, the day's question, and the round button beside the big picture.

extension View {
    /// The stories side: its colours in the shared pieces, its page and its tint.
    func talesSide() -> some View {
        environment(\.tales, true).tint(Theme.Tale.accent)
    }
}

/// The logo: an open book with a heart over it.
struct LogoMark: Shape {
    func path(in rect: CGRect) -> Path {
        let u = min(rect.width / 28, rect.height / 26)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * u, y: rect.minY + y * u) }
        var path = Path()
        path.move(to: p(14, 9.5))
        path.addCurve(to: p(9, 3.2), control1: p(10, 6.8), control2: p(9, 5))
        path.addCurve(to: p(14, 2.4), control1: p(9, 0.2), control2: p(12.8, -0.2))
        path.addCurve(to: p(19, 3.2), control1: p(15.2, -0.2), control2: p(19, 0.2))
        path.addCurve(to: p(14, 9.5), control1: p(19, 5), control2: p(18, 6.8))
        path.closeSubpath()
        page(&path, spine: 13.3, edge: 0, p)
        page(&path, spine: 14.7, edge: 28, p)
        return path
    }

    private func page(_ path: inout Path, spine: CGFloat, edge: CGFloat, _ p: (CGFloat, CGFloat) -> CGPoint) {
        let near = edge + (spine - edge) * 0.376
        let far = edge + (spine - edge) * 0.752
        path.move(to: p(edge, 10.5))
        path.addCurve(to: p(spine, 14), control1: p(near, 10), control2: p(far, 11))
        path.addLine(to: p(spine, 25))
        path.addCurve(to: p(edge, 22), control1: p(far, 22.2), control2: p(near, 21.4))
        path.closeSubpath()
    }
}

/// The logo and the app's name at the left, the page's buttons at the right. `onArt`: over a
/// picture, so the words are cream.
struct HomeHeader<Buttons: View>: View {
    var onArt = false
    /// Kid mode keeps the left corner free for the lock.
    var showsName = true
    @ViewBuilder let buttons: () -> Buttons
    @Environment(\.tales) private var tales

    var body: some View {
        HStack(spacing: 4) {
            if showsName {
                HStack(spacing: 9) {
                    LogoMark()
                        .fill(SidePalette.of(tales: tales).accent)
                        .frame(width: 28, height: 26)
                    Text("Kitchen Tales")
                        .font(.ktSerif(.title3, .semibold, italic: true))
                        .foregroundStyle(onArt ? Theme.Art.text : Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .accessibilityElement(children: .combine)
            }
            Spacer(minLength: 0)
            buttons()
        }
        // The row has a fixed height: bigger text would push the buttons off.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .padding(.leading, 20)
        .padding(.trailing, 14)
        .frame(height: 48)
    }
}

/// A 44 pt icon in the header: plain, or on a soft circle for the page's main action.
struct HeaderIcon: View {
    let symbol: String
    var filled = false
    var onArt = false
    @Environment(\.tales) private var tales

    var body: some View {
        let palette = SidePalette.of(tales: tales)
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(filled ? palette.accent : onArt ? Theme.Art.text : Theme.text)
            .frame(width: 40, height: 40)
            .background(Circle().fill(filled ? palette.accentSoft : Color.clear))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }
}

/// "Ce gătim *azi?*": the day's question, its last word in the accent's italic.
struct HomeQuestion: View {
    let start: String
    let end: String
    @Environment(\.tales) private var tales

    var body: some View {
        let last = Text(end).font(.ktSerif(.largeTitle, italic: true)).foregroundStyle(SidePalette.of(tales: tales).accent)
        let first = Text(start + " ").font(.ktLargeTitle).foregroundStyle(Theme.text)
        (first + last)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The big round button beside the title of the first page's picture.
struct RoundActionIcon: View {
    let symbol: String
    @Environment(\.tales) private var tales

    var body: some View {
        let palette = SidePalette.of(tales: tales)
        Image(systemName: symbol)
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(palette.onAccent)
            .frame(width: 58, height: 58)
            .background(Circle().fill(palette.action))
            .contentShape(Circle())
    }
}

/// A small icon with its words: "35 min", "4 porții".
struct MetaItem: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(.footnote)).accessibilityHidden(true)
            Text(text).font(.kt(.subheadline))
        }
        .foregroundStyle(Theme.muted)
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// How far the status bar and the notch reach, for a picture drawn under them.
    func readsTopInset(_ inset: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { proxy in proxy.safeAreaInsets.top } action: { value in inset.wrappedValue = value }
    }

    /// On a page without a navigation bar: once it scrolls, the status bar gets the page's colour
    /// behind it, so the clock does not sit on the words passing under it.
    func statusBarVeil() -> some View { modifier(StatusBarVeil()) }
}

private struct StatusBarVeil: ViewModifier {
    @State private var scrolled = false
    @Environment(\.tales) private var tales

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 24 } action: { _, now in
                withAnimation(.easeOut(duration: 0.2)) { scrolled = now }
            }
            .overlay(alignment: .top) {
                Color.clear.frame(height: 0)
                    .background { SidePalette.of(tales: tales).background.opacity(0.95).ignoresSafeArea(edges: .top) }
                    .opacity(scrolled ? 1 : 0)
                    .allowsHitTesting(false)
            }
    }
}
