import Foundation
import Testing
@testable import KitchenTales

/// The recipe screens in the "Revista" style.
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
        #expect(cooking?.cookWord == "Continuă")
        #expect(cooking?.isToday == false)
        let today = RecipeHomePlan.hero(cooking: nil, today: [soup, pie], ideas: [], recipes: [pie])
        #expect(today?.recipe.id == "Ciorbă")
        #expect(today?.kicker == "Azi la masă · 50 min · 6 porții")
        #expect(today?.line == "Mai acră.")
        #expect(today?.needsDay == false)
        let proposed = RecipeHomePlan.hero(cooking: nil, today: [], ideas: [idea], recipes: [soup])
        #expect(proposed?.recipe.id == "Plăcintă")
        #expect(proposed?.line == "Încă negătită")
        #expect(proposed?.needsDay == true)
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
    }

    /// Each weight is its own font file, so the names must match the bundled cuts.
    @Test func textStylesUseTheBundledCuts() {
        #expect(AppFont.bodyName(.regular) == AppFont.body)
        #expect(AppFont.bodyName(.semibold) == AppFont.bodySemibold)
        #expect(AppFont.displayName(.semibold, italic: false) == AppFont.displaySemibold)
        #expect(AppFont.displayName(.regular, italic: true) == AppFont.displayRegularItalic)
    }
}
