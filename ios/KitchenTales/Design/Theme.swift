import SwiftUI
import UIKit

/// C3 system colors. Night remains available for immersive audio screens.
enum Theme {
    static let background = Color(light: 0xFCF5E9, dark: 0x241D1A)
    static let surface = Color(light: 0xFFFCF6, dark: 0x332925)
    static let surface2 = Color(light: 0xF3E9DC, dark: 0x493A34)
    static let text = Color(light: 0x2B211D, dark: 0xFFF6E9)
    static let muted = Color(light: 0x705747, dark: 0xD2BEB0)
    static let border = Color(light: 0xDED1BF, dark: 0x564840)
    static let accent = Color(light: 0x984425, dark: 0xFFB08A)
    static let accentHi = Color(light: 0x81351D, dark: 0xFFD1BD)
    static let accentSoft = Color(light: 0x984425, dark: 0xFFB08A).opacity(0.14)
    static let onAccent = Color(light: 0xFFFCF6, dark: 0x241D1A)
    static let danger = Color(light: 0xB3412E, dark: 0xFF8FA3)
    /// The yellow sticky note for family notes.
    static let sticky = Color(hex: 0xFFF3BF)
    static let stickyInk = Color(hex: 0x4A3F1E)
    /// Ink for thin fills and strokes that must show on paper and on plum alike
    /// (use with a low opacity, like `.white.opacity(0.07)` was used on the dark theme).
    static let ink = Color(light: 0x2B211D, dark: 0xFFFFFF)

    /// Stories side: the night plum of the family notebook, with gold accents.
    enum Night {
        static let top = Color(hex: 0x2A2236)
        static let bottom = Color(hex: 0x231C2E)
        static let surface = Color(hex: 0x352C44)
        static let surface2 = Color(hex: 0x403552)
        static let muted = Color(hex: 0xB9AEC6)
        static let gold = Color(hex: 0xE9C46A)
        static let danger = Color(hex: 0xFF8FA3)
        static let moon = Color(hex: 0xE9C46A)
        static let ink = Color(hex: 0x2A2236)
        static var gradient: LinearGradient {
            LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
        }
    }

    /// The only corner radii: photos in rows and fields inside a card, cards and buttons, large panels.
    /// A shape inside another one gets the outer radius minus the padding between them.
    enum Radius {
        static let small: CGFloat = 12
        static let card: CGFloat = 16
        static let sheet: CGFloat = 24
    }

    /// UIKit appearance for the parts SwiftUI does not style directly: navigation titles.
    /// Segmented controls stay the system's.
    @MainActor static func applyAppearance() {
        let nav = UINavigationBarAppearance()
        if #available(iOS 26, *) {
            // Keep the system's Liquid Glass bar; use its default fonts.
            nav.configureWithDefaultBackground()
        } else {
            nav.configureWithTransparentBackground()
            nav.backgroundColor = UIColor(Theme.background).withAlphaComponent(0.6)
            nav.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterial)
        }
        let scrollEdge = UINavigationBarAppearance()
        scrollEdge.configureWithTransparentBackground()
        scrollEdge.largeTitleTextAttributes = nav.largeTitleTextAttributes
        scrollEdge.titleTextAttributes = nav.titleTextAttributes
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = scrollEdge
        UINavigationBar.appearance().tintColor = UIColor(Theme.accent)

        UITableView.appearance().backgroundColor = .clear
    }
}

extension View {
    /// The one shadow of the app, wide and faint. Books, badges and sticky notes keep their own,
    /// because they imitate real objects.
    func softShadow(_ shown: Bool = true) -> some View {
        shadow(color: .black.opacity(shown ? 0.1 : 0), radius: 16, y: 6)
    }
}

extension Color {
    /// A color with a light-mode and a dark-mode value.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    /// A color from a 0xRRGGBB literal, like the hex values in src/index.css.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: 1)
    }
}
