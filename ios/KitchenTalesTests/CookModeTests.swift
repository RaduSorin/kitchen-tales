import Testing
@testable import KitchenTales

struct CookModeTests {
    @Test func voiceCommandsInRomanian() {
        #expect(CookCommand.parse("Următorul") == .next)
        #expect(CookCommand.parse("hai mai departe") == .next)
        #expect(CookCommand.parse("nu, înapoi") == .prev)
        #expect(CookCommand.parse("repetă te rog") == .repeatStep)
        #expect(CookCommand.parse("ce ingrediente îmi trebuie") == .ingredients)
        #expect(CookCommand.parse("pornește timerul") == .timer)
        #expect(CookCommand.parse("oprește timerul") == .pause)
        #expect(CookCommand.parse("pasul trei") == .step(3))
        #expect(CookCommand.parse("pasul 5") == .step(5))
        #expect(CookCommand.parse("nu mai asculta") == .stop)
        #expect(CookCommand.parse("ce frumos miroase") == nil)
    }

    @Test func timersSaidAloud() {
        #expect(CookCommand.spokenDuration(600) == "10 minute")
        #expect(CookCommand.spokenDuration(90) == "1 minut și 30 de secunde")
        #expect(CookCommand.spokenDuration(45) == "45 de secunde")
        #expect(CookCommand.spokenDuration(3600) == "1 oră")
    }

    @Test func ingredientsAStepMentions() {
        let ingredients = ["500 g carne tocată", "1 ceapă mare", "1 lingură sare", "Pentru dresat:", "200 ml smântână"]
        #expect(RecipeText.ingredientsForStep("Toacă ceapa și călește 5 minute.", ingredients) == ["1 ceapă mare"])
        #expect(RecipeText.ingredientsForStep("Amestecă carnea cu sare.", ingredients) == ["500 g carne tocată", "1 lingură sare"])
    }

    /// The same cases as test/cooking.test.ts.
    @Test func ingredientsAreNotGuessedFromLookalikeWords() {
        let ingredients: [String] = [
            "10 g praf de copt", "300 g făină", "2 cepe mari", "100 g zahăr", "1 plic zahăr vanilat", "1 ou", "sare și piper",
            "1 legătură mărar", "500 g piept de pui", "100 ml apă", "400 g pește", "2 roșii", "Pentru sos:",
        ]
        let cases: [(String, [String])] = [
            ("Se răstoarnă compoziția într-o tavă în care s-a pus hârtie de copt.", []),
            ("Blatul copt se lasă la răcit. Se coace la cuptor.", []),
            ("Se cerne făina și se amestecă cu praful de copt.", ["10 g praf de copt", "300 g făină"]),
            ("Toacă ceapa și apasă butonul.", ["2 cepe mari"]),
            ("Amestecă zahărul cu oul.", ["100 g zahăr", "1 ou"]),
            ("Adaugă zahărul vanilat și piperul.", ["1 plic zahăr vanilat", "sare și piper"]),
            ("Pui totul peste mărar până nu mai e roșie.", ["1 legătură mărar"]),
            ("Rumenește puiul în puțină apă.", ["500 g piept de pui", "100 ml apă"]),
            ("Adaugă peștele și roșiile.", ["400 g pește", "2 roșii"]),
        ]
        for (step, expected) in cases {
            #expect(RecipeText.ingredientsForStep(step, ingredients) == expected, "\(step)")
        }
    }

    @Test func pickedIngredientsComeInsteadOfFoundOnes() {
        let step = "Amestecă făina cu zahărul."
        let ingredients = ["300 g făină", "100 g zahăr", "1 ou"]
        #expect(RecipeText.stepLines(step, ingredients, picked: nil) == ["300 g făină", "100 g zahăr"])
        #expect(RecipeText.stepLines(step, ingredients, picked: ["1 ou"]) == ["1 ou"])
        #expect(RecipeText.stepLines(step, ingredients, picked: []) == [])
        #expect(RecipeText.stepLines(step, ["350 g făină", "100 g zahăr"], picked: ["300 g făină", "2 roșii"]) == ["350 g făină"])
        #expect(RecipeText.formatPicked(step, ingredients, picked: ["300 g făină", "100 g zahăr"]) == "")
        #expect(RecipeText.parsePicked(RecipeText.formatPicked(step, ingredients, picked: ["1 ou"])) == ["1 ou"])
        #expect(RecipeText.parsePicked(RecipeText.formatPicked(step, ingredients, picked: [])) == [])
        #expect(RecipeText.parsePicked("") == nil)
    }

    @Test func shortNamesOnLabels() {
        let names: [(String, String)] = [
            ("10 g praf de copt", "praf de copt"), ("un praf de sare", "sare"), ("1 plic zahăr vanilat (8 g)", "zahăr vanilat"),
            ("2 cepe mari, tocate", "cepe mari"), ("3 căței de usturoi", "usturoi"), ("sare și piper după gust", "sare și piper"), ("1 ou", "ou"),
        ]
        for (line, name) in names { #expect(RecipeText.shortIngredient(line) == name) }
    }

    /// The labels under a step: take one out, put one back, and leaving asks first.
    @MainActor @Test func draftPicksAStepsIngredients() throws {
        let r = Recipe(id: "a", title: "Chec", category: "", ingredients: ["300 g făină", "1 ou"], steps: ["Cerne făina."])
        let draft = RecipeDraft(recipe: r, server: nil)
        let id = try #require(draft.steps.first?.id)
        draft.toggleIngredient("300 g făină", step: id)
        #expect(draft.ingredientLines(of: draft.steps[0]).isEmpty)
        #expect(draft.dirty)
        draft.toggleIngredient("1 ou", step: id)
        #expect(draft.ingredientLines(of: draft.steps[0]) == ["1 ou"])
    }
}
