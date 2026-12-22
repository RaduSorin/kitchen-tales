import SwiftUI

// The two pages of the app: the gingham tablecloth behind the recipes and the paper hills behind
// the stories. Both have a day and an evening version, drawn in code.

extension EnvironmentValues {
    /// True on the stories side, so the shared pieces (section links, chips, buttons, the page)
    /// take its colours.
    @Entry var tales = false
}

/// The shared pieces' colours on each side of the app.
struct SidePalette {
    let background: Color
    let surface: Color
    let border: Color
    let accent: Color
    let accentSoft: Color
    let action: Color
    let onAccent: Color

    static let recipes = SidePalette(background: Theme.background, surface: Theme.surface, border: Theme.border,
                                     accent: Theme.accent, accentSoft: Theme.accentSoft, action: Theme.action, onAccent: Theme.onAccent)
    static let tales = SidePalette(background: Theme.Tale.background, surface: Theme.Tale.surface, border: Theme.Tale.border,
                                   accent: Theme.Tale.accent, accentSoft: Theme.Tale.accentSoft, action: Theme.Tale.action,
                                   onAccent: Theme.Tale.onAccent)

    static func of(tales: Bool) -> SidePalette { tales ? .tales : .recipes }
}

/// The page behind a screen: the tablecloth, or the paper hills on the stories side.
struct PaperBackground: View {
    @Environment(\.tales) private var tales

    var body: some View {
        Group {
            if tales { PaperHills() } else { Gingham() }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The checked tablecloth: two sets of translucent stripes, a little turned, strongest at the top
/// right and fading where the text is.
struct Gingham: View {
    @Environment(\.colorScheme) private var scheme

    /// The width of one stripe; the gap after it is as wide.
    static let stripe: CGFloat = 26

    var body: some View {
        let dark = scheme == .dark
        let color = dark ? Color(hex: 0x8FD6B0, opacity: 0.055) : Color(hex: 0xC8463A, opacity: 0.085)
        Theme.background.overlay {
            Canvas { context, size in
                context.rotate(by: .degrees(-7))
                let reach = Self.reach(size)
                for start in Self.starts(reach) {
                    context.fill(Path(CGRect(x: start, y: -reach, width: Self.stripe, height: reach * 2)), with: .color(color))
                    context.fill(Path(CGRect(x: -reach, y: start, width: reach * 2, height: Self.stripe)), with: .color(color))
                }
            }
            .mask {
                LinearGradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black.opacity(0.55), location: 0.3),
                    .init(color: .black.opacity(0.2), location: 0.6),
                    .init(color: .black.opacity(0.75), location: 1),
                ], startPoint: .topTrailing, endPoint: .bottomLeading)
            }
        }
    }

    /// Far enough to cover the turned page's corners.
    static func reach(_ size: CGSize) -> CGFloat { size.width + size.height }

    /// Where the stripes begin, on both sides of the corner the cloth turns around.
    static func starts(_ reach: CGFloat) -> [CGFloat] {
        Array(stride(from: -(reach / (stripe * 2)).rounded(.up) * stripe * 2, to: reach, by: stripe * 2))
    }
}

extension View {
    /// The page behind a screen, with list backgrounds cleared so it shows through.
    func paperBackground() -> some View {
        background { PaperBackground() }
            .scrollContentBackground(.hidden)
    }
}
