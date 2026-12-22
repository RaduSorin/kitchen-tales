import Testing
@testable import KitchenTales

struct ShoppingMergeTests {
    private func line(_ id: String, _ text: String, _ recipe: String? = nil) -> ShoppingLine {
        ShoppingLine(id: id, text: text, recipeId: recipe.map { "r-\($0)" }, recipeTitle: recipe)
    }

    @MainActor @Test func rollbackOnlyTouchesTheFailedMergedProduct() throws {
        var lines = [line("1", "300 ml lapte", "Chifle"), line("2", "1 l lapte"), line("3", "Ulei")]
        let milk = try #require(ShoppingMerge.rows(lines).first)
        #expect(milk.ids == ["1", "2"])
        #expect(milk.sources == ["Chifle"])
        let columns = RecipeText.ingredientColumns(milk.text)
        #expect(columns.name == "lapte")
        #expect(columns.amount == "1,3 l")
        let ids = Set(milk.ids)
        RecipeStore.applyChecked(true, ids: ids, to: &lines)
        #expect(lines.map(\.checked) == [true, true, false])
        RecipeStore.applyChecked(true, ids: ["3"], to: &lines)
        lines.append(line("4", "mere"))
        RecipeStore.applyChecked(false, ids: ids, to: &lines)
        #expect(lines.map(\.checked) == [false, false, true, false])
        #expect(ShoppingMerge.rows(lines.filter { !$0.checked }).count == 2)
    }

    @Test func sameIngredientFromTwoRecipesIsOneLine() {
        let rows = ShoppingMerge.rows([line("1", "2 cepe mari", "Ciorbă"), line("2", "1 ceapă", "Tocăniță"), line("3", "pâine")])
        #expect(rows.count == 2)
        #expect(rows[0].text == "3 cepe mari")
        #expect(rows[0].ids == ["1", "2"])
        #expect(rows[0].sources == ["Ciorbă", "Tocăniță"])
        #expect(rows[1].text == "pâine")
    }

    @Test func gramsAndKilosAddUp() {
        let rows = ShoppingMerge.rows([line("1", "500 g cartofi", "A"), line("2", "1 kg cartofi", "B")])
        #expect(rows.count == 1)
        #expect(rows[0].text == "1 ½ kg cartofi")
    }

    @Test func metricSumsKeepTheirAmount() {
        let milk = ShoppingMerge.rows([line("1", "300 ml lapte", "A"), line("2", "1 l lapte", "B")])
        #expect(milk.count == 1)
        #expect(milk[0].text == "1,3 l lapte")
        let flour = ShoppingMerge.rows([line("1", "250 g făină", "A"), line("2", "1 kg făină", "B")])
        #expect(flour[0].text == "1 ¼ kg făină")
    }

    @Test func toTasteIsTheSameThing() {
        #expect(ShoppingMerge.rows([line("1", "sare", "A"), line("2", "sare după gust", "B")]).count == 1)
    }

    @Test func amountsInWordsAddUp() {
        let rows = ShoppingMerge.rows([line("1", "o ceapă", "A"), line("2", "2 cepe", "B")])
        #expect(rows.count == 1)
        #expect(rows[0].text == "3 cepe")
    }

    @Test func rangesStayOnTheirOwn() {
        let rows = ShoppingMerge.rows([line("1", "2-3 căței usturoi", "A"), line("2", "2 căței usturoi", "B")])
        #expect(rows.count == 2)
    }
}

struct PlanWeekTests {
    @Test func whatIsAtHomeIsLeftOffTheList() {
        let home = PlanPrefs.atHome("2 dovlecei, piept de pui, smântână")
        #expect(home("1 dovlecel mare"))
        #expect(home("500 g piept de pui"))
        #expect(home("200 ml smântână"))
        #expect(!home("1 kg cartofi"))
    }
}
