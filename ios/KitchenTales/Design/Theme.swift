import SwiftUI
import UIKit

/// Design tokens for the "Revista" style: a magazine page (linen, ink, paprika) on both
/// sides of the app. Every color also has a night value (plum, cream, gold) for the bedtime
/// screen, kid mode and the player's sheets, which stay dark, so one token serves both.
enum Theme {
    static let background = Color(light: 0xF5EFE3, dark: 0x2A2236)
    static let surface = Color(light: 0xFFFFFF, dark: 0x352C44)
    static let surface2 = Color(light: 0xE9E0CF, dark: 0x403552)
    static let text = Color(light: 0x1A1814, dark: 0xF1E9DA)
    static let muted = Color(light: 0x6E655B, dark: 0xB9AEC6)
    static let border = Color(light: 0xD9CFBE, dark: 0x463B57)
    static let accent = Color(light: 0xB8462E, dark: 0xE9C46A)
    static let accentHi = Color(light: 0xC95A3F, dark: 0xF5D98C)
    static let accentSoft = Color(light: 0xB8462E, dark: 0xE9C46A).opacity(0.14)
    /// The main button: ink on the page, gold at night.
    static let action = Color(light: 0x1A1814, dark: 0xE9C46A)
    static let onAccent = Color(light: 0xFFFFFF, dark: 0x2A2236)
    static let danger = Color(light: 0xA3122A, dark: 0xFF8FA3)
    /// The yellow sticky note for family notes.
    static let sticky = Color(hex: 0xFFF3BF)
    static let stickyInk = Color(hex: 0x4A3F1E)
    /// Ink for thin fills and strokes that must show on paper and on plum alike
    /// (use with a low opacity, like `.white.opacity(0.07)` was used on the dark theme).
    static let ink = Color(light: 0x1A1814, dark: 0xFFFFFF)

    /// The cook mode screen keeps the plain page and greys it was designed with.
    enum Cook {
        static let page = Color(light: 0xFBF9F5, dark: 0x2A2236)
        static let surface2 = Color(light: 0xF2EDE4, dark: 0x403552)
        static let border = Color(light: 0xE4DDD1, dark: 0x463B57)
    }

    /// Text and accents over a story's picture and the panel in its colour, on both sides of the day.
    enum Art {
        static let text = Color(hex: 0xFFF6E6)
        static let accent = Color(hex: 0xF9C48A)
        static let ink = Color(hex: 0x1A1814)
    }

    /// Stories side. By day these are the magazine's colours, at night (player, bedtime, kid mode)
    /// the plum with gold accents. `top` and `bottom` are always the night sky.
    enum Night {
        static let top = Color(hex: 0x2A2236)
        static let bottom = Color(hex: 0x231C2E)
        static let surface = Color(light: 0xFFFFFF, dark: 0x352C44)
        static let surface2 = Color(light: 0xE9E0CF, dark: 0x403552)
        static let muted = Color(light: 0x6E655B, dark: 0xB9AEC6)
        static let gold = Color(light: 0xB8462E, dark: 0xE9C46A)
        static let danger = Color(light: 0xA3122A, dark: 0xFF8FA3)
        static let moon = Color(light: 0xB8462E, dark: 0xE9C46A)
        /// Text on a `moon` fill.
        static let ink = Color(light: 0xFFFFFF, dark: 0x2A2236)
        static var gradient: LinearGradient {
            LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
        }
    }

    /// Corner radii, matching the web cards and buttons.
    enum Radius {
        static let small: CGFloat = 10
        static let card: CGFloat = 16
        static let sheet: CGFloat = 24
    }

    /// UIKit appearance for the parts SwiftUI does not style directly: serif navigation titles.
    /// Segmented controls stay the system's.
    @MainActor static func applyAppearance() {
        let nav = UINavigationBarAppearance()
        if #available(iOS 26, *) {
            // Keep the system's Liquid Glass bar; only the fonts change.
            nav.configureWithDefaultBackground()
        } else {
            nav.configureWithTransparentBackground()
            nav.backgroundColor = UIColor(Theme.background).withAlphaComponent(0.6)
            nav.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterial)
        }
        nav.largeTitleTextAttributes = [
            .font: AppFont.uiSerif(size: 34, textStyle: .largeTitle),
            .foregroundColor: UIColor(Theme.text),
        ]
        nav.titleTextAttributes = [
            .font: AppFont.uiSerif(size: 17, textStyle: .headline),
            .foregroundColor: UIColor(Theme.text),
        ]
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
