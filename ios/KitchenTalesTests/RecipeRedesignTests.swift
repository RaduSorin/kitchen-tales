import Foundation
import Testing
@testable import KitchenTales

/// The words and the choices on the recipe screens.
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

    private func dish(_ id: String, minutes: Int? = nil, servings: Int? = nil, notes: String? = nil) -> Recipe {
        Recipe(id: id, title: id, category: "", servings: servings, minutes: minutes, notes: notes)
    }

    private func day(_ text: String) throws -> Date {
        try #require(DateFormatter.dayKey.date(from: text))
    }

    @Test func firstPageShowsWhatIsBeingCookedThenTodayThenAnIdea() {
        let soup = dish("Ciorbă", minutes: 50, servings: 6, notes: "Mai acră."), pie = dish("Plăcintă")
        let idea = TodayIdea(recipe: pie, kind: .noua, why: "Încă negătită", meta: "")
        let cooking = RecipeHomePlan.hero(cooking: (pie, 2), today: [soup], ideas: [], recipes: [soup, pie])
        #expect(cooking?.kicker == "Continuă · pasul 3")
        #expect(cooking?.isCooking == true)
        #expect(cooking?.isToday == false)
        let today = RecipeHomePlan.hero(cooking: nil, today: [soup, pie], ideas: [], recipes: [pie])
        #expect(today?.recipe.id == "Ciorbă")
        #expect(today?.kicker == "Azi la masă · 50 min · 6 porții")
        #expect(today?.line == "Mai acră.")
        #expect(today?.reason == "Azi la masă")
        #expect(today?.isIdea == false)
        let proposed = RecipeHomePlan.hero(cooking: nil, today: [], ideas: [idea], recipes: [soup])
        #expect(proposed?.recipe.id == "Plăcintă")
        #expect(proposed?.line == "Încă negătită")
        #expect(proposed?.isIdea == true)
        #expect(RecipeHomePlan.hero(cooking: nil, today: [], ideas: [], recipes: [soup])?.kind == .newest)
        #expect(RecipeHomePlan.hero(cooking: nil, today: [], ideas: [], recipes: []) == nil)
        #expect(RecipeHomePlan.recent([soup, pie], without: ["Ciorbă"]).map(\.id) == ["Plăcintă"])
    }

    @Test func theLineUnderARecipesTitle() {
        let today = RecipeText.dayKey(Date())
        #expect(RecipeDetailView.about(dish("a"), cooked: []) == nil)
        let ours = RecipeDetailView.about(dish("a"), cooked: [today, "2020-01-01"]) ?? ""
        #expect(ours.hasPrefix("gătită de 2 ori, ultima dată "))
        let shared = Recipe(id: "b", title: "b", category: "", mine: false, spaceName: "Ana")
        #expect(RecipeDetailView.about(shared, cooked: []) == "de la Ana")
        #expect(RecipeDetailView.listLabel(left: 3, ticked: true) == "Pune 3 în listă")
        #expect(RecipeText.portions(1) == "1 porție")
        #expect(RecipeText.portions(6) == "6 porții")
        #expect(KitchenModel.addedToList(1) == "Am pus un ingredient în listă")
    }

    /// "Săptămâna mea" runs from eight weeks back to half a year ahead, with the month on top.
    @Test func theWeekIsAStripOfDays() throws {
        let tuesday = try day("2026-12-22")
        let days = WeekView.strip(from: tuesday)
        #expect(days.count == 238)
        #expect(days.contains(tuesday))
        #expect(days.first.map { RecipeText.dayKey($0) } == "2026-10-27")
        #expect(WeekView.monthTitle(tuesday) == "Decembrie 2026")
        #expect(WeekText.addLabel(tuesday, today: true) == "Adaugă o rețetă azi")
        #expect(WeekText.addLabel(tuesday, today: false) == "Adaugă o rețetă marți")
        #expect(WeekText.cardTitle("Ciorbă", leftovers: true) == "Resturi: Ciorbă")
        #expect(WeekText.cardMeta(minutes: 35, servings: 4) == "35 min · 4 porții")
        #expect(WeekText.cardMeta(minutes: nil, servings: nil) == "")
        #expect(WeekText.date(tuesday).hasPrefix("22 dec"))
        #expect(RecipeHomePlan.count(24) == "24 de rețete")
    }

    /// The name at the left, the amount at the right; what is not clearly an amount stays whole.
    @Test(arguments: [
        ("300 g făină", "făină", "300 g"), ("2 ouă", "ouă", "2"), ("3 căței de usturoi", "usturoi", "3 căței"),
        ("o lingură de ulei", "ulei", "o lingură"), ("2-3 linguri oțet", "oțet", "2-3 linguri"),
        ("1 ½ cană lapte", "lapte", "1 ½ cană"), ("500g cartofi", "cartofi", "500g"),
        ("sare și piper după gust", "sare și piper", "după gust"), ("ulei, pentru prăjit", "ulei", "pentru prăjit"),
    ])
    func ingredientSplitsIntoNameAndAmount(_ line: String, _ name: String, _ amount: String) {
        let parts = RecipeText.splitQuantity(line)
        #expect(parts.name == name)
        #expect(parts.amount == amount)
    }

    @Test(arguments: ["sare", "o ceapă", "1 lingură cu vârf de zahăr", "1 kg (cca 5) cartofi", "2 linguri", "pătrunjel"])
    func ingredientWithoutAClearAmountStaysWhole(_ line: String) {
        let parts = RecipeText.splitQuantity(line)
        #expect(parts.name == line)
        #expect(parts.amount == nil)
    }

    @Test func videoPhotosAreKnownByTheirSource() {
        #expect(Recipe.isVideo("https://www.instagram.com/reel/abc/"))
        #expect(Recipe.isVideo("https://vm.tiktok.com/xyz"))
        #expect(Recipe.isVideo("https://youtu.be/xyz"))
        #expect(!Recipe.isVideo("https://www.jamilacuisine.ro/ciorba"))
        #expect(!Recipe.isVideo("https://notinstagram.com/x"))
        #expect(!Recipe.isVideo(nil))
    }

    /// The part of a video's frame without words is kept, when enough of it is left.
    @Test func wordsAreCutFromAVideoPhoto() {
        #expect(VideoPhoto.band(words: []) == nil)
        #expect(VideoPhoto.band(words: [0.05...0.2]) == 0.2...1)
        #expect(VideoPhoto.band(words: [0.8...0.9, 0.0...0.1]) == 0.1...0.8)
        #expect(VideoPhoto.band(words: [0.3...0.35, 0.65...0.7]) == nil)
    }

    /// Each weight is its own font file, so the names must match the bundled cuts.
    @Test func textStylesUseTheBundledCuts() {
        #expect(AppFont.bodyName(.regular) == AppFont.body)
        #expect(AppFont.bodyName(.semibold) == AppFont.bodySemibold)
        #expect(AppFont.displayName(.semibold, italic: false) == AppFont.displaySemibold)
        #expect(AppFont.displayName(.regular, italic: true) == AppFont.displayRegularItalic)
    }
}
