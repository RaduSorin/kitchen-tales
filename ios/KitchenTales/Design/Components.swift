import SwiftUI
import UIKit

// Shared building blocks of the "Revista" style. Screens use these instead of styling controls one by one,
// so the look stays the same across the app.

extension EnvironmentValues {
    /// Buttons in the system font, for the cook mode screen.
    @Entry var systemType = false
}

/// The main action on a screen ("Salvează", "Gătește"): the system prominent capsule button,
/// ink by day and gold by night (with dark ink on gold).
struct PrimaryButtonStyle: PrimitiveButtonStyle {
    var fullWidth = false
    @Environment(\.systemType) private var systemType
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .font(systemType ? .body.weight(.semibold) : .ktButton)
                .foregroundStyle(Theme.onAccent)
                .frame(maxWidth: fullWidth ? .infinity : nil)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(Theme.action)
    }
}

/// The second action beside it ("Citește rețeta", "Pune în listă"): the system tinted capsule.
struct SecondaryButtonStyle: PrimitiveButtonStyle {
    var fullWidth = false
    @Environment(\.systemType) private var systemType
    func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .font(systemType ? .body.weight(.semibold) : .ktButton)
                .frame(maxWidth: fullWidth ? .infinity : nil)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .tint(Theme.action)
    }
}

extension PrimitiveButtonStyle where Self == PrimaryButtonStyle {
    static var ktPrimary: PrimaryButtonStyle { PrimaryButtonStyle() }
    static var ktPrimaryWide: PrimaryButtonStyle { PrimaryButtonStyle(fullWidth: true) }
}

extension PrimitiveButtonStyle where Self == SecondaryButtonStyle {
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

    /// The stories-side background: the magazine page by day, the paper forest at night.
    func ktNightBackground() -> some View {
        background { NightBackdrop() }
            .scrollContentBackground(.hidden)
    }
}

/// The stories background. By day the linen page; at night "Pădure de hârtie": a night sky over cut-paper hills with fir trees
/// (see PaperForest).
struct NightBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if scheme == .dark { PaperForest() } else { PaperBackground() }
        }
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

