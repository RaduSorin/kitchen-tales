import SwiftUI
import UIKit

/// Design tokens. By day the app is "Caietul de familie" (cream paper, brick red on the recipes side,
/// lake green on the stories side), in the evening "Licurici" (dark green with lime for recipes,
/// night blue with amber for stories). Every color carries both, so the phone's light or dark
/// setting picks. `Theme.x` is the recipes side, `Theme.Tale.x` the stories side.
enum Theme {
    static let background = Color(light: 0xFCF7EC, dark: 0x0C1915)
    static let surface = Color(light: 0xFFFBF3, dark: 0x142822)
    static let surface2 = Color(light: 0xF6E4D3, dark: 0x1F3B32)
    static let text = Color(light: 0x292D22, dark: 0xF6F7EE)
    static let muted = Color(light: 0x66665A, dark: 0xA9B8AE)
    static let border = Color(light: 0xD9CBB4, dark: 0x2C463C)
    static let accent = Color(light: 0xA93522, dark: 0xD3F487)
    static let accentHi = Color(light: 0xB33D23, dark: 0xE3FAAF)
    static let accentSoft = Color(light: 0xF6DBC6, dark: 0x1F3B32)
    /// The main button.
    static let action = Color(light: 0xA93522, dark: 0xD3F487)
    static let onAccent = Color(light: 0xFFF8EC, dark: 0x10201A)
    static let danger = Color(light: 0xA3122A, dark: 0xFF8FA3)
    /// The yellow sticky note for family notes.
    static let sticky = Color(hex: 0xFFF3BF)
    static let stickyInk = Color(hex: 0x4A3F1E)
    /// Ink for thin fills and strokes that must show on light and dark alike (use with a low opacity).
    static let ink = Color(light: 0x292D22, dark: 0xFFFFFF)

    /// The stories side.
    enum Tale {
        static let background = Color(light: 0xF3F7EE, dark: 0x111827)
        static let surface = Color(light: 0xFAFCF6, dark: 0x1B2740)
        static let surface2 = Color(light: 0xDCEAE1, dark: 0x243352)
        static let text = Color(light: 0x292D22, dark: 0xF6F7EE)
        static let muted = Color(light: 0x5B6459, dark: 0xAAB4CB)
        static let border = Color(light: 0xC5D5C9, dark: 0x30405F)
        static let accent = Color(light: 0x195956, dark: 0xFFCB72)
        static let accentSoft = Color(light: 0xCFE3DA, dark: 0x243352)
        static let action = Color(light: 0x195956, dark: 0xFFCB72)
        static let onAccent = Color(light: 0xFAFCF6, dark: 0x1B1A22)
    }

    /// The cook mode screen keeps the page, the inks and the paprika it was designed with.
    enum Cook {
        static let page = Color(light: 0xFBF9F5, dark: 0x2A2236)
        static let surface = Color(light: 0xFFFFFF, dark: 0x352C44)
        static let surface2 = Color(light: 0xF2EDE4, dark: 0x403552)
        static let border = Color(light: 0xE4DDD1, dark: 0x463B57)
        static let text = Color(light: 0x1A1814, dark: 0xF1E9DA)
        static let muted = Color(light: 0x6E655B, dark: 0xB9AEC6)
        static let accent = Color(light: 0xB8462E, dark: 0xE9C46A)
        static let action = Color(light: 0x1A1814, dark: 0xE9C46A)
        static let onAccent = Color(light: 0xFFFFFF, dark: 0x2A2236)
        static let ink = Color(light: 0x1A1814, dark: 0xFFFFFF)
    }

    /// Text and accents over a picture, on both sides of the day.
    enum Art {
        static let text = Color(hex: 0xFFF6E6)
        static let accent = Color(hex: 0xFFCB72)
        static let ink = Color(hex: 0x1A1814)
    }

    /// The stories side's older names. `top` and `bottom` are always the night sky.
    enum Night {
        static let top = Color(hex: 0x111827)
        static let bottom = Color(hex: 0x0D1424)
        static let surface = Tale.surface
        static let surface2 = Tale.surface2
        static let muted = Tale.muted
        static let gold = Tale.accent
        static let danger = Color(light: 0xA3122A, dark: 0xFF8FA3)
        static let moon = Tale.accent
        /// Text on a `moon` fill.
        static let ink = Tale.onAccent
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
