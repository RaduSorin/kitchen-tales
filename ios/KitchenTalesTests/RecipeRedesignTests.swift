import Foundation
import Testing
@testable import KitchenTales

/// The redesigned recipe screens (design-polish/ios-recipes-redesign/, option A "Etichetă").
@MainActor
struct RecipeRedesignTests {
    @Test func labelDrawingFollowsTheCategory() {
        #expect(RecipeLabel.kind("Ciorbe și supe") == .bowl)
        #expect(RecipeLabel.kind("Supe") == .bowl)
        #expect(RecipeLabel.kind("Patiserie") == .bread)
        #expect(RecipeLabel.kind("Deserturi") == .bread)
        #expect(RecipeLabel.kind("Pâine") == .bread)
        #expect(RecipeLabel.kind("Băuturi") == .glass)
        #expect(RecipeLabel.kind("Feluri principale") == .pan)
        #expect(RecipeLabel.kind("") == .pan)
    }

    @Test func photoOnlyWhenThereIsOne() {
        var r = Recipe(id: "a", title: "Plăcinta Anei", category: "Patiserie")
        #expect(!r.hasPhoto)
        r.photoKey = ""
        #expect(!r.hasPhoto)
        r.photoKey = "photos/a.jpg"
        #expect(r.hasPhoto)
        #expect(Recipe(id: "b", title: "x", category: "", demoPhoto: "ciorba").hasPhoto)
    }

    @Test func tileLineUnderThePhoto() {
        #expect(RecipeTile.meta(Recipe(id: "a", title: "x", category: "", servings: 4, minutes: 90)) == "1 h 30 · 4 porții")
        #expect(RecipeTile.meta(Recipe(id: "b", title: "x", category: "", servings: 8, minutes: 45, mine: false, spaceName: "Ana")) == "45 min · de la Ana")
        #expect(RecipeTile.meta(Recipe(id: "c", title: "x", category: "")) == "")
    }

    @Test func longStepsGetSmaller() {
        #expect(CookModeView.stepStyle("Toacă ceapa și morcovul mărunt.") == .largeTitle)
        #expect(CookModeView.stepStyle(String(repeating: "a", count: 400)) == .title3)
        #expect(CookModeView.needs(["2 cepe", "1 morcov"], factor: 1) == "2 cepe, 1 morcov")
    }

    /// "Săptămâna mea" runs from eight weeks back to half a year ahead, with the month on top.
    @Test func theWeekIsAStripOfDays() throws {
        let tuesday = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22)))
        let days = WeekView.strip(from: tuesday)
        #expect(days.count == 238)
        #expect(days.contains(tuesday))
        #expect(days.first.map { RecipeText.dayKey($0) } == "2026-10-27")
        #expect(WeekView.monthTitle(tuesday) == "Decembrie 2026")
        #expect(WeekText.addLabel(tuesday, today: true) == "Adaugă o rețetă azi")
        #expect(WeekText.addLabel(tuesday, today: false) == "Adaugă o rețetă marți")
        #expect(WeekText.cardTitle("Ciorbă", leftovers: true) == "Resturi: Ciorbă")
        #expect(WeekText.cardMeta(minutes: 35, servings: 4) == "35 min · 4 porții")
        #expect(WeekText.cardMeta(minutes: nil, servings: 1) == "1 porție")
        #expect(WeekText.cardMeta(minutes: nil, servings: nil) == "")
        #expect(WeekText.date(tuesday).hasPrefix("22 dec"))
        // The shopping takes the 7 days from the first one on screen, into the next month too.
        #expect(WeekText.span(from: tuesday).hasPrefix("22 dec"))
        #expect(WeekText.span(from: tuesday).contains(" – 28 dec"))
        #expect(WeekText.shopLabel(from: tuesday).hasPrefix("Pune în listă 22 dec"))
        #expect(PlanDays.next(from: tuesday).count == 8)
        #expect(PlanDays.next(from: tuesday).first == tuesday)
    }

    @Test func heroButtonsNameTheRecipe() {
        let soup = Recipe(id: "a", title: "Ciorbă", category: "")
        #expect(RecipesHomeView.spoken("Gătește", soup) == "Gătește: Ciorbă")
        let kitchen = KitchenModel()
        kitchen.plan(soup, servings: 6)
        #expect(kitchen.planning?.recipe.id == "a")
        #expect(kitchen.planning?.servings == 6)
    }
}
