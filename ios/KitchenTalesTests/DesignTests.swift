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

    /// Brick by day and lime in the evening for recipes; lake green and amber for stories. Cook mode
    /// keeps the paprika it was designed with.
    @Test func accentFollowsTheSideAndTheTimeOfDay() {
        func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> Int {
            let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            ui.getRed(&r, green: &g, blue: &b, alpha: &a)
            return Int((r * 255).rounded()) << 16 | Int((g * 255).rounded()) << 8 | Int((b * 255).rounded())
        }
        #expect(hex(Theme.accent, .light) == 0xA93522)
        #expect(hex(Theme.accent, .dark) == 0xD3F487)
        #expect(hex(Theme.Tale.accent, .light) == 0x195956)
        #expect(hex(Theme.Tale.accent, .dark) == 0xFFCB72)
        #expect(hex(SidePalette.of(tales: true).background, .dark) == 0x111827)
        #expect(hex(Theme.Cook.accent, .light) == 0xB8462E)
        #expect(hex(Theme.Cook.page, .light) == 0xFBF9F5)
    }

    @Test func launchTabParsesFromDefaults() {
        UserDefaults.standard.set("profile", forKey: "tab")
        defer { UserDefaults.standard.removeObject(forKey: "tab") }
        #expect(LaunchOptions.tab.flatMap(AppTab.init(rawValue:)) == .profile)
    }

    /// One tab bar: whatever a screen, Siri or a widget asks for lands on one of the five tabs.
    @Test func everyPlaceHasItsTab() {
        #expect(MainTab.of(.recipes, .home) == .recipes)
        #expect(MainTab.of(.recipes, .search) == .recipes)
        #expect(MainTab.of(.recipes, .week) == .plan)
        #expect(MainTab.of(.recipes, .list) == .list)
        #expect(MainTab.of(.recipes, .profile) == .profile)
        #expect(MainTab.of(.stories, .week) == .stories)
        for tab in [MainTab.recipes, .plan, .list, .profile] {
            #expect(tab.place.map { MainTab.of(.recipes, $0) } == tab)
        }
        #expect(MainTab.stories.place == nil)
    }

    @Test func appearanceFollowsThePhoneUnlessChosen() {
        #expect(AppAppearance.phone.scheme == nil)
        #expect(AppAppearance.day.scheme == .light)
        #expect(AppAppearance.evening.scheme == .dark)
    }

    /// The tablecloth's stripes start left of the page and reach past its right edge.
    @Test func tableclothCoversThePage() {
        let reach = Gingham.reach(CGSize(width: 390, height: 844))
        let starts = Gingham.starts(reach)
        #expect((starts.first ?? 0) <= -reach)
        #expect((starts.last ?? 0) + Gingham.stripe * 2 >= reach)
    }

    /// "Dealuri de hârtie": the hills sit low on the screen, far ones higher, and the trees stand on
    /// the ridge they belong to.
    @Test func hillsStayLowOnTheScreen() {
        let ridges = HillPlan.layers.map(\.ridge)
        for ridge in ridges {
            #expect(ridge.allSatisfy { $0 > 0.7 && $0 < 1 })
            #expect(abs(HillPlan.ridgeY(ridge, at: 0) - ridge[0]) < 0.0001)
            #expect(abs(HillPlan.ridgeY(ridge, at: 1) - ridge[ridge.count - 1]) < 0.0001)
        }
        let average = ridges.map { $0.reduce(0, +) / CGFloat($0.count) }
        #expect(average == average.sorted())
    }
}
