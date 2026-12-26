import Foundation
import SwiftUI
import Testing
import UIKit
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

    @Test func drawingOnlyWithoutAPhoto() {
        #expect(RecipePhoto.waits(key: "photos/a.jpg", demo: nil, failed: false))
        #expect(RecipePhoto.waits(key: nil, demo: "ciorba", failed: false))
        #expect(!RecipePhoto.waits(key: "photos/a.jpg", demo: nil, failed: true))
        #expect(!RecipePhoto.waits(key: nil, demo: nil, failed: false))
        #expect(!RecipePhoto.waits(key: "", demo: nil, failed: false))
    }

    @Test func photosStayOnThePhone() async throws {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { $0.fill(CGRect(x: 0, y: 0, width: 4, height: 4)) }
        let data = try #require(picture.pngData())
        let key = "photos/test-\(UUID().uuidString).png"
        CoverImages.shared.keep(picture, key, data: data)
        var saved: UIImage?
        for _ in 0..<50 where saved == nil {
            saved = await CoverImages.shared.saved(key)
            if saved == nil { try await Task.sleep(for: .milliseconds(20)) }
        }
        #expect(saved != nil)
    }

    @Test func tileLineUnderThePhoto() {
        #expect(RecipeTile.time(Recipe(id: "a", title: "x", category: "", servings: 4, minutes: 90)) == "1 h 30")
        #expect(RecipeTile.time(Recipe(id: "b", title: "x", category: "", servings: 8, minutes: 45, mine: false, spaceName: "Ana")) == "45 min")
        #expect(RecipeTile.time(Recipe(id: "c", title: "x", category: "", servings: 4)) == nil)
    }

    @Test func firstIdeaWithAPhotoLeads() {
        func idea(_ id: String, photo: String? = nil) -> TodayIdea {
            TodayIdea(recipe: Recipe(id: id, title: id, category: "", demoPhoto: photo), kind: .noua, why: "", meta: "")
        }
        #expect(TodayIdeas.photoFirst([idea("a"), idea("b", photo: "ciorba"), idea("c")]).map(\.id) == ["b", "a", "c"])
        #expect(TodayIdeas.photoFirst([idea("a"), idea("b")]).map(\.id) == ["a", "b"])
        #expect(TodayIdeas.photoFirst([]).isEmpty)
    }

    @Test func cookedLineAndAllergenNames() throws {
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 12)))
        #expect(RecipeDetailView.cookedLine([], now: now) == nil)
        #expect(RecipeDetailView.cookedLine(["2026-12-23"], now: now) == "Gătită o dată · ieri")
        #expect(RecipeDetailView.cookedLine(["2026-12-24", "2026-11-01", "2026-12-01"], now: now) == "Gătită de 3 ori · azi")
        let hits = [AllergenHit(key: "gluten", from: ["făină"]), AllergenHit(key: "carne", from: ["pui"]), AllergenHit(key: "oua", from: ["ou"])]
        #expect(RecipeFactsText.allergenNames(hits) == ["gluten", "ouă"])
        #expect(RecipeFactsText.allergenNames(nil).isEmpty)
    }

    @Test func longStepsGetSmaller() {
        #expect(CookModeView.stepStyle("Toacă ceapa și morcovul mărunt.") == .largeTitle)
        #expect(CookModeView.stepStyle(String(repeating: "a", count: 400)) == .title3)
        #expect(CookModeView.needs(["2 cepe", "1 morcov"], factor: 1) == "2 cepe, 1 morcov")
    }

    @Test func calendarAndShoppingUseDifferentWeeks() throws {
        let tuesday = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 18)))
        let calendar = RecipeText.weekDays(of: tuesday)
        let shopping = RecipeText.shoppingDays(from: tuesday)
        #expect(calendar.count == 7)
        #expect(shopping.count == 7)
        #expect(WeekText.range(calendar, relativeTo: tuesday) == "15–21 iunie")
        #expect(WeekText.range(shopping, relativeTo: tuesday) == "16–22 iunie")
        #expect(shopping.first == calendar[1])
        #expect(shopping.last.map { RecipeText.dayKey($0) } == "2026-06-22")
    }

    @Test func shoppingUsesPortionsAndIgnoresLeftoversAndOtherDates() throws {
        let start = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 16)))
        let soup = try #require(DemoKitchen.recipes.first { $0.id == "r1" })
        #expect(soup.servings == 4)
        var leftover = PlanEntry(id: "l", day: "2026-06-17", recipeId: soup.id)
        leftover.leftovers = true
        let plan = [
            PlanEntry(id: "before", day: "2026-06-15", recipeId: soup.id),
            PlanEntry(id: "today", day: "2026-06-16", recipeId: soup.id, servings: 2),
            leftover,
            PlanEntry(id: "end", day: "2026-06-22", recipeId: soup.id, servings: 8),
            PlanEntry(id: "later", day: "2026-06-23", recipeId: soup.id)
        ]
        let totals = RecipeStore.shoppingFactors(plan, from: start) { $0 == soup.id ? soup : nil }
        #expect(totals == [soup.id: 2.5])
    }

    @Test func shoppingCrossesNewYearAndClockChanges() throws {
        let december = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 29)))
        let title = WeekText.range(RecipeText.shoppingDays(from: december), relativeTo: december)
        #expect(title.contains("2026") && title.contains("2027"))
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = try #require(TimeZone(identifier: "Europe/Bucharest"))
        let march = try #require(cal.date(from: DateComponents(year: 2026, month: 3, day: 27)))
        let days = RecipeText.shoppingDays(from: march, calendar: cal)
        #expect(days.map { cal.component(.day, from: $0) } == [27, 28, 29, 30, 31, 1, 2])
        #expect(days.allSatisfy { cal.component(.hour, from: $0) == 0 })
    }

    @Test func weekNavigationAndLabels() throws {
        let tuesday = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 22)))
        let bounds = WeekView.bounds(from: tuesday)
        #expect(RecipeText.dayKey(bounds.lowerBound) == "2026-10-27")
        #expect(RecipeText.dayKey(bounds.upperBound) == "2027-06-21")
        let strip = WeekView.strip(from: tuesday)
        #expect(strip.first == bounds.lowerBound && strip.last == bounds.upperBound)
        #expect(strip.count == 238)
        #expect(WeekView.perScreen(.large) == 3)
        #expect(WeekView.perScreen(.xLarge) == 2)
        #expect(WeekView.perScreen(.accessibility1) == 1)
        #expect(WeekText.month(tuesday) == "Decembrie 2026")
        #expect(WeekText.addLabel(tuesday, today: true) == "Adaugă o rețetă azi")
        #expect(WeekText.addLabel(tuesday, today: false) == "Adaugă o rețetă marți")
        #expect(WeekText.cardTitle("Ciorbă", leftovers: true) == "Resturi: Ciorbă")
        #expect(WeekText.cardMeta(minutes: 35, servings: 4) == "35 min · 4 porții")
        #expect(WeekText.cardMeta(minutes: nil, servings: 1) == "1 porție")
        #expect(WeekText.cardMeta(minutes: nil, servings: nil) == "")
        #expect(WeekText.date(tuesday).hasPrefix("22 dec"))
    }

    @Test func dishDeckLeavesTheNextDishInSight() {
        #expect(DishDeck<HeroSlide, EmptyView>.cardWidth(page: 390, count: 3) == 334)
        #expect(DishDeck<HeroSlide, EmptyView>.cardWidth(page: 390, count: 1) == 358)
        #expect(DishDeck<HeroSlide, EmptyView>.cardWidth(page: 1000, count: 2) == 460)
        #expect(DishDeck<HeroSlide, EmptyView>.cardWidth(page: 0, count: 2) == 0)
        #expect(DishCard<EmptyView>.height(360) == 400)
    }

    @Test func theBarTurnsToPaperEarlierWhenThePictureFades() {
        #expect(LeadBarLimit.offset(height: 560, melted: false) == 430)
        #expect(LeadBarLimit.offset(height: 560, melted: true) == 285)
        #expect(LeadBarLimit.offset(height: 0, melted: true) == 50)
    }

    @Test func caloriesStandOnOneRow() {
        let n = Nutrition(kcal: 289.6, protein: 18, carbs: 24, fat: 13)
        #expect(RecipeFactsView.calories(n) == "290 kcal pe porție")
    }

    @Test func aCarriedDishLandsOnTheColumnUnderTheFinger() {
        #expect(WeekView.column(at: 10, page: 390, count: 3) == 0)
        #expect(WeekView.column(at: 200, page: 390, count: 3) == 1)
        #expect(WeekView.column(at: 389, page: 390, count: 3) == 2)
        #expect(WeekView.column(at: 500, page: 390, count: 3) == 2)
        #expect(WeekView.column(at: -5, page: 390, count: 3) == 0)
        #expect(WeekView.column(at: 50, page: 0, count: 3) == 0)
        // Held at an edge, the days turn.
        #expect(WeekView.edgeSide(10, page: 390) == -1)
        #expect(WeekView.edgeSide(200, page: 390) == 0)
        #expect(WeekView.edgeSide(380, page: 390) == 1)
    }

    @Test func undoRunsOnceAndClearsTheMessage() {
        let kitchen = KitchenModel()
        var undone = 0
        kitchen.say("Am șters 2 cepe") { undone += 1 }
        #expect(kitchen.toast == "Am șters 2 cepe")
        kitchen.undoToast()
        kitchen.undoToast()
        #expect(undone == 1)
        #expect(kitchen.toast == nil)
        // A later message has no way back of its own.
        kitchen.say("Am golit coșul")
        #expect(kitchen.toastUndo == nil)
    }
}
