import Foundation
import Testing
import SwiftUI
import UIKit
@testable import KitchenTales

@MainActor
struct DesignTests {
    @Test func aFailedRequestIsNotAnEmptyCollection() {
        let failed = LibraryPhase.failed("offline")
        #expect(LibraryPhase.idle.display(hasContent: false) == .loading)
        #expect(LibraryPhase.loading.display(hasContent: true).canDisplay)
        #expect(LibraryPhase.loaded.display(hasContent: false) == .ready)
        #expect(failed.display(hasContent: true) == .cached)
        #expect(failed.display(hasContent: false) == .unavailable)
        #expect(!failed.display(hasContent: false).canDisplay)
        #expect(LibraryPhase.loaded.display(hasContent: true, incomplete: true) == .cached)
        #expect(LibraryPhase.loaded.display(hasContent: false, incomplete: true) == .unavailable)
        #expect(RecipesHomeView.preview("Nimic de cumpărat", state: .unavailable) != "Nimic de cumpărat")
    }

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

    @Test func c3PaletteFollowsTheSystem() {
        func hex(_ color: Color, _ style: UIUserInterfaceStyle) -> Int {
            let ui = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            ui.getRed(&r, green: &g, blue: &b, alpha: &a)
            return Int((r * 255).rounded()) << 16 | Int((g * 255).rounded()) << 8 | Int((b * 255).rounded())
        }
        #expect(hex(Theme.accent, .light) == 0x984425)
        #expect(hex(Theme.accent, .dark) == 0xFFB08A)
        #expect(hex(Theme.background, .light) == 0xFCF5E9)
        #expect(hex(Theme.background, .dark) == 0x241D1A)
        #expect(hex(FamilyPalette.stories.accent, .light) == 0x215B60)
        #expect(hex(FamilyPalette.stories.paper, .dark) == 0x11262D)
        #expect(hex(FamilyPalette.stories.accent, .dark) == 0xFFDA8B)
    }

    @Test func c3TextContrastInBothAppearances() {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            func luminance(_ color: Color) -> Double {
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                let resolved = UIColor(color).resolvedColor(with: traits)
                let converted = resolved.getRed(&r, green: &g, blue: &b, alpha: &a)
                #expect(converted && a == 1)
                func linear(_ component: CGFloat) -> Double {
                    let value = Double(component)
                    return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
                }
                return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            }
            func check(_ ink: Color, _ background: Color) {
                let a = luminance(ink), b = luminance(background)
                let ratio = (max(a, b) + 0.05) / (min(a, b) + 0.05)
                #expect(ratio >= 4.5, "Contrast \(ratio) for \(ink) on \(background) in \(style)")
            }
            for palette in [FamilyPalette.kitchen, .stories] {
                for background in [palette.paper, palette.surface, palette.secondarySurface] {
                    for ink in [palette.ink, palette.muted, palette.accent] {
                        check(ink, background)
                    }
                }
                check(palette.onAccent, palette.accent)
                check(Theme.danger, palette.paper)
                check(Theme.danger, palette.surface)
            }
            check(Theme.onAccent, Theme.danger)
        }
    }

    @Test func familyNavigationKeepsLegacyLinks() {
        #expect(FamilyTab.allCases == [.home, .recipes, .stories])
        #expect(FamilyTab.initial(area: .recipes, tab: .recipes) == .recipes)
        #expect(FamilyTab.initial(area: .recipes, tab: .week) == .home)
        #expect(FamilyTab.initial(area: .recipes, tab: .list) == .home)
        #expect(FamilyTab.initial(area: .stories, tab: .search) == .stories)
        #expect(RecipeRoute.initialHomePath(.list) == [.list])
        #expect(RecipeRoute.initialHomePath(.week) == [.week])
        #expect(RecipeRoute.initialHomePath(.search) == [.search])
        #expect(RecipeRoute.initialHomePath(.profile).isEmpty)
        let area = AreaModel()
        area.selection = .recipes
        area.current = .recipes
        #expect(area.selection == .recipes)
        area.current = .stories
        #expect(area.selection == .stories)
    }

    @Test func quickFilterRequiresAKnownPositiveTime() {
        #expect(!RecipeListView.isQuick(nil))
        #expect(!RecipeListView.isQuick(0))
        #expect(RecipeListView.isQuick(30))
        #expect(!RecipeListView.isQuick(31))
    }

    @Test func miniPlayerUsesOneHostAcrossTypeChanges() {
        for size in DynamicTypeSize.allCases {
            #expect(MiniPlayerHost.resolve(size: size, supportsAccessory: false) == .inset)
            let modern = MiniPlayerHost.resolve(size: size, supportsAccessory: true)
            #expect(modern == (size.isAccessibilitySize ? .inset : .accessory))
        }
    }

    @Test func miniPlayerMakesRoomForTypingAndRestoresControls() {
        for size in DynamicTypeSize.allCases {
            #expect(MiniPlayerLayout.resolve(size: size, inline: false, typing: true, shortScreen: false) == .compact)
            #expect(MiniPlayerLayout.resolve(size: size, inline: true, typing: false, shortScreen: false) == .compact)
            #expect(MiniPlayerLayout.resolve(size: size, inline: false, typing: false, shortScreen: true) == .compact)
            let restored = MiniPlayerLayout.resolve(size: size, inline: false, typing: false, shortScreen: false)
            if size.isAccessibilitySize {
                #expect(restored == .stacked)
            } else if size >= .xxLarge {
                #expect(restored == .compact)
            } else {
                #expect(restored == .regular)
            }
        }
    }

    @Test func shoppingPreviewCountsMergedRows() {
        let rows = ["Pâine", "2 mere", "Lapte"].map {
            ShoppingRow(key: $0, text: $0, ids: [], sources: [], checked: false)
        }
        #expect(RecipesHomeView.preview([]) == "Nimic de cumpărat")
        #expect(RecipesHomeView.preview(Array(rows.prefix(1))) == "Pâine")
        #expect(RecipesHomeView.preview(rows) == "Pâine, 2 mere și încă 1")
    }

    @Test func recentlyPlayedUsesOnlyAllowedStories() throws {
        let visible = Array(DemoLibrary.stories.prefix(3))
        let first = try #require(visible.first)
        let second = try #require(visible.dropFirst().first)
        let hero = try #require(visible.last)
        let ids = [second.id, first.id, "hidden", second.id, hero.id]
        let recent = StoryHomePlan.recentlyPlayed(visible, played: ids, excluding: [hero.id])
        #expect(recent.map(\.id) == [second.id, first.id])
        #expect(StoryHomePlan.recentlyPlayed([], played: ids, excluding: []).isEmpty)
    }

    @Test func familyArtAndAccessibility() throws {
        let tile = try #require(UIImage(named: "FamilyPatterns")?.cgImage)
        #expect(tile.width.isMultiple(of: 2))
        #expect(FamilyLayout.target >= 44)
        #expect(FamilyLayout.columns(.accessibility5).count == 1)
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
