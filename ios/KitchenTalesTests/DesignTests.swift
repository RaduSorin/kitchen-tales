import Testing
import SwiftUI
import UIKit
@testable import KitchenTales

@MainActor
struct DesignTests {
    /// Every bundled font must load by its PostScript name, or titles silently fall back to the
    /// system font.
    @Test(arguments: AppFont.all)
    func fontIsBundled(_ name: String) {
        #expect(UIFont(name: name, size: 17) != nil, "Missing font \(name): check Resources/Fonts and UIAppFonts")
    }

    @Test func fontsCoverRomanianLetters() throws {
        for name in AppFont.all {
            let font = try #require(UIFont(name: name, size: 17))
            let ctFont = font as CTFont
            for scalar in "ăâîșțĂÂÎȘȚ".utf16 {
                var char = scalar
                var glyph: CGGlyph = 0
                #expect(CTFontGetGlyphsForCharacters(ctFont, &char, &glyph, 1), "\(name) has no glyph for U+\(String(scalar, radix: 16))")
            }
        }
    }

    /// Style B: the accent is olive by day (recipes) and gold by night (stories).
    @Test func accentFollowsTheSide() {
        func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> Int {
            let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            ui.getRed(&r, green: &g, blue: &b, alpha: &a)
            return Int((r * 255).rounded()) << 16 | Int((g * 255).rounded()) << 8 | Int((b * 255).rounded())
        }
        #expect(hex(Theme.accent, .light) == 0x4F5B2E)
        #expect(hex(Theme.accent, .dark) == 0xE9C46A)
        #expect(hex(Theme.background, .light) == 0xF3EEE3)
        #expect(hex(Theme.background, .dark) == 0x2A2236)
    }

    @Test func launchTabParsesFromDefaults() {
        UserDefaults.standard.set("profile", forKey: "tab")
        defer { UserDefaults.standard.removeObject(forKey: "tab") }
        #expect(LaunchOptions.tab.flatMap(AppTab.init(rawValue:)) == .profile)
        #expect(LaunchOptions.tab.flatMap(StoryTab.init(rawValue:)) == .profile)
    }

    /// "Pădure de hârtie": the hills sit in the middle band of the screen, far ones higher, and
    /// the trees stand on the ridge they belong to.
    @Test func forestHillsStayInTheirBand() {
        let ridges = ForestPlan.layers.map(\.ridge)
        for ridge in ridges {
            #expect(ridge.allSatisfy { $0 > 0.5 && $0 < 0.75 })
            #expect(abs(ForestPlan.ridgeY(ridge, at: 0) - ridge[0]) < 0.0001)
            #expect(abs(ForestPlan.ridgeY(ridge, at: 1) - ridge[ridge.count - 1]) < 0.0001)
        }
        let average = ridges.map { $0.reduce(0, +) / CGFloat($0.count) }
        #expect(average == average.sorted())
        #expect(ForestPlan.layers.map(\.depth) == ForestPlan.layers.map(\.depth).sorted())
    }
}
