import SwiftUI
import UIKit

// Shared building blocks for style A. Screens use these instead of styling controls one by one,
// so the look stays the same across the app.

/// Gold capsule button: the main action on a screen ("Salvează", "Gătește").
struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ktButton)
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Capsule().fill(configuration.isPressed ? Theme.accentHi : Theme.accent))
            .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5).blendMode(.overlay))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

/// Dark capsule button for secondary actions.
struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ktButton)
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(Capsule().fill(configuration.isPressed ? Theme.surface2 : Theme.surface))
            .overlay(Capsule().strokeBorder(Theme.border))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var ktPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static var ktPrimaryWide: PrimaryButtonStyle { PrimaryButtonStyle(fullWidth: true) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var ktSecondary: SecondaryButtonStyle { SecondaryButtonStyle() }
    static var ktSecondaryWide: SecondaryButtonStyle { SecondaryButtonStyle(fullWidth: true) }
}

/// Uppercase tracked label above a group ("DE GĂTIT", "SĂPTĂMÂNA TA").
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased(with: Locale(identifier: "ro")))
            .font(.ktLabel)
            .tracking(1.2)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The rounded dark card used for groups of content.
struct CardModifier: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.border))
    }
}

extension View {
    func ktCard(padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }

    /// The recipes-side page background, behind lists and scroll views.
    func ktBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
            .scrollContentBackground(.hidden)
    }

    /// The stories-side night-sky background.
    func ktNightBackground() -> some View {
        background { NightBackdrop() }
            .scrollContentBackground(.hidden)
    }
}

/// The stories background from the web: near-black with a violet light at the top left and a
/// warm one at the top right (`.cover-glow::before` in src/stories-a.css).
struct NightBackdrop: View {
    var body: some View {
        GeometryReader { geo in
            let w = max(geo.size.width, 1)
            ZStack {
                Theme.Night.top
                RadialGradient(colors: [Color(hex: 0x744296).opacity(0.5), .clear],
                               center: UnitPoint(x: 0.12, y: 0), startRadius: 0, endRadius: w * 1.0)
                RadialGradient(colors: [Color(hex: 0xBE7A3E).opacity(0.3), .clear],
                               center: UnitPoint(x: 0.95, y: 0.1), startRadius: 0, endRadius: w * 0.85)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// An empty or "not here yet" state: a symbol, a title and one line of text.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).font(.ktTitle2).foregroundStyle(Theme.text)
            } icon: {
                Image(systemName: symbol).foregroundStyle(Theme.accent)
            }
        } description: {
            Text(message).font(.ktCallout).foregroundStyle(Theme.muted)
        }
    }
}

/// Haptic feedback in one place, so every tap feels the same.
@MainActor enum Haptics {
    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func select() { UISelectionFeedbackGenerator().selectionChanged() }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// The web's back button (`.back-btn` on a sub-page): a plain gold chevron, no circle, like the
/// other glyphs at the top of a page.
struct KTBackButton: View {
    /// What going back does, when the page itself knows better than this button's surroundings
    /// (inside a List row, `dismiss` read here may not reach the navigation stack).
    var action: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { if let action { action() } else { dismiss() } } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Înapoi")
    }
}

/// The top of a sub-page on the web: the back button, then the big serif title on the left.
struct KTPageHeader: View {
    let title: String
    var subtitle: String?
    var back: (() -> Void)? = nil
    /// False at the root of a tab (Caută), where there is nothing to go back to.
    var showsBack = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsBack { KTBackButton(action: back) }
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.custom(AppFont.displaySemibold, size: 32, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(.ktCallout).foregroundStyle(Theme.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 2)
    }
}

/// Swipe from the left edge to go back on every pushed page. The app hides the navigation bar
/// everywhere (each page draws its own round back button), and a hidden bar also turns off
/// UIKit's back swipe; this keeps the swipe working whenever there is a page to go back to.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer === interactivePopGestureRecognizer ? viewControllers.count > 1 : true
    }
}
