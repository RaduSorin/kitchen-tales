import SwiftUI
import UIKit

// Shared building blocks. Screens use these instead of styling controls one by one,
// so the look stays the same across the app.

/// The shape every large button shares: radius 16, at least 52 pt tall for the main action and
/// 48 pt for the others. The named styles below only choose the colors.
struct ActionButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    var primary = true
    var fullWidth = true
    var palette: FamilyPalette = .kitchen
    @Environment(\.isEnabled) private var enabled

    private var ink: Color {
        if primary { return enabled ? palette.onAccent : palette.muted }
        return configuration.role == .destructive ? Theme.danger : palette.accent
    }

    private var fill: Color { primary && enabled ? palette.accent : palette.secondarySurface }

    var body: some View {
        configuration.label
            .font(.ktButton)
            .multilineTextAlignment(.center)
            .foregroundStyle(ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: primary ? 52 : 48)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.8 : (primary || enabled ? 1 : 0.5))
    }
}

/// The main action on a screen ("Salvează", "Gătește").
struct PrimaryButtonStyle: ButtonStyle {
    var fullWidth = false
    var palette: FamilyPalette = .kitchen
    func makeBody(configuration: Configuration) -> some View {
        ActionButtonLabel(configuration: configuration, fullWidth: fullWidth, palette: palette)
    }
}

/// The second action beside it ("Citește rețeta", "Pune în listă").
struct SecondaryButtonStyle: ButtonStyle {
    var fullWidth = false
    var palette: FamilyPalette = .kitchen
    func makeBody(configuration: Configuration) -> some View {
        ActionButtonLabel(configuration: configuration, primary: false, fullWidth: fullWidth, palette: palette)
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

    /// The page background, behind lists and scroll views: the notebook paper.
    func ktBackground() -> some View {
        paperBackground()
    }

    /// The stories-side background: the paper forest at night (plum, with the same grain).
    func ktNightBackground() -> some View {
        background { NightBackdrop() }
            .scrollContentBackground(.hidden)
    }
}

/// The stories background, "Pădure de hârtie": a night sky over cut-paper hills with fir trees
/// (see PaperForest). Screens that scroll can make the hills move at different speeds by putting a
/// `NightParallax` in the environment.
struct NightBackdrop: View {
    var body: some View {
        PaperForest()
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// An empty or "not here yet" state: a symbol, a title and one line of text.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var palette: FamilyPalette = .kitchen
    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).font(.ktTitle2).foregroundStyle(palette.ink)
            } icon: {
                Image(systemName: symbol).foregroundStyle(palette.accent)
            }
        } description: {
            Text(message).font(.ktCallout).foregroundStyle(palette.muted)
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
