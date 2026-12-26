import Foundation
import Testing
@testable import KitchenTales

struct CookModeTests {
    private func lines(_ step: String, _ ingredients: [String]) -> [String] {
        RecipeText.markedLines(RecipeText.recipeMarks([step], ingredients)[0], ingredients)
    }

    /// Each mark of one step as "text → lines".
    private func marked(_ step: String, _ ingredients: [String], _ links: [StepLink] = []) -> [[String]] {
        RecipeText.recipeMarks([step], ingredients, links: [links])[0].map { mark in
            [(step as NSString).substring(with: mark.range)] + mark.lines
        }
    }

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

    @Test func stepSwipeLeavesVerticalScrollingAlone() {
        #expect(CookSwipe.isSideways(CGSize(width: -91, height: 20)))
        #expect(!CookSwipe.isSideways(CGSize(width: 72, height: 98)))
        #expect(CookSwipe.target(-120, predicted: -300, width: 390, step: 0) == 1)
        #expect(CookSwipe.target(120, predicted: 300, width: 390, step: 2) == -1)
        #expect(CookSwipe.target(120, predicted: 300, width: 390, step: 0) == 0)
        #expect(CookSwipe.target(-50, predicted: -60, width: 390, step: 1) == 0)
    }

    @Test func stepBarsFillUnderTheFinger() {
        #expect(CookSwipe.fill(0, step: 1, shift: 0, width: 400) == 1)
        #expect(CookSwipe.fill(2, step: 1, shift: 0, width: 400) == 0)
        #expect(CookSwipe.fill(2, step: 1, shift: -100, width: 400) == 0.25)
        #expect(CookSwipe.fill(1, step: 1, shift: 100, width: 400) == 0.75)
        #expect(CookSwipe.fill(1, step: 1, shift: 0, width: 0) == 1)
    }

    @Test func timerBarFollowsTheTimer() {
        #expect(TimerBox.progress(left: 1200, total: 1200) == 0)
        #expect(TimerBox.progress(left: 300, total: 1200) == 0.75)
        #expect(TimerBox.progress(left: 0, total: 1200) == 1)
        #expect(TimerBox.progress(left: 60, total: 0) == 0)
    }

    @Test func timersSaidAloud() {
        #expect(CookCommand.spokenDuration(600) == "10 minute")
        #expect(CookCommand.spokenDuration(90) == "1 minut și 30 de secunde")
        #expect(CookCommand.spokenDuration(45) == "45 de secunde")
        #expect(CookCommand.spokenDuration(3600) == "1 oră")
    }

    @Test func ingredientsAStepMentions() {
        let ingredients = ["500 g carne tocată", "1 ceapă mare", "1 lingură sare", "Pentru dresat:", "200 ml smântână"]
        #expect(lines("Toacă ceapa și călește 5 minute.", ingredients) == ["1 ceapă mare"])
        #expect(lines("Amestecă carnea cu sare.", ingredients) == ["500 g carne tocată", "1 lingură sare"])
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
            #expect(lines(step, ingredients) == expected, "\(step)")
        }
    }

    @Test func marksCoverTheWholeName() {
        #expect(marked("Pune zahărul și coaja de lămâie în bol.", ["100 g zahăr", "coaja unei lămâi"])
            == [["zahărul", "100 g zahăr"], ["coaja de lămâie", "coaja unei lămâi"]])
        let sweet = ["10 g praf de copt", "gem de prune", "100 g zahăr", "1 plic zahăr vanilat"]
        #expect(marked("Adaugă Praful de copt, gem de prune și zahăr vanilat.", sweet)
            == [["Praful de copt", "10 g praf de copt"], ["gem de prune", "gem de prune"], ["zahăr vanilat", "1 plic zahăr vanilat"]])
        #expect(marked("Unge pes\u{327}tele 🐟 cu ulei.", ["400 g pește", "ulei"]).map(\.last) == ["400 g pește", "ulei"])
    }

    @Test func allTheOtherIngredients() {
        let ingredients = ["100 g zahăr", "500 g făină", "1 ou", "Pentru umplutură:", "gem de prune"]
        let steps = ["Pune zahărul în bol.", "Adaugă toate celelalte ingrediente.", "Umple cu gem."]
        let found = RecipeText.recipeMarks(steps, ingredients).map { RecipeText.markedLines($0, ingredients) }
        #expect(found == [["100 g zahăr"], ["500 g făină", "1 ou"], ["gem de prune"]])
        let all = RecipeText.recipeMarks(["Amestecă toate ingredientele.", "Umple cu gem."], ingredients)[0]
        #expect(RecipeText.markedLines(all, ingredients) == ["100 g zahăr", "500 g făină", "1 ou"])
        #expect(marked("Amestecă toate ingredientele uscate.", ingredients).isEmpty)
    }

    @Test func appliancesAStepNeeds() {
        let cases: [(String, [String])] = [
            ("Selectează funcția Aluat, 5 minute 30 secunde.", ["Thermomix"]),
            ("Mărunțește 10 secunde / viteză 10.", ["Thermomix"]),
            ("Selectam Aluat /3 min.", ["Thermomix"]),
            ("Pune aluatul în bolul Thermomix, apoi coace-l la cuptor.", ["cuptor", "Thermomix"]),
            ("Întinde aluatul pe hârtie de copt.", []),
            ("Bate albușurile cu mixerul, viteza 2.", []),
            ("Scoate tava din cuptor și lasă la răcit.", []),
            ("Încălzește la cuptorul cu microunde.", []),
        ]
        for (step, tools) in cases {
            #expect(RecipeText.markedTools(RecipeText.recipeMarks([step], [])[0]) == tools, "\(step)")
        }
        #expect(marked("Coace la cuptor.", [], [StepLink(word: "cuptor", lines: [])]).isEmpty)
    }

    @Test func wordsLinkedByHandWin() {
        let step = "Amestecă făina cu zahărul, apoi întinde aluatul."
        let ingredients = ["300 g făină", "100 g zahăr", "1 ou"]
        #expect(marked(step, ingredients, [StepLink(word: "zahărul", lines: ["1 ou"])]) == [["făina", "300 g făină"], ["zahărul", "1 ou"]])
        #expect(marked(step, ingredients, [StepLink(word: "zahărul", lines: [])]) == [["făina", "300 g făină"]])
        #expect(marked(step, ["350 g făină"], [StepLink(word: "aluatul", lines: ["300 g făină"])]).last == ["aluatul", "350 g făină"])
        // The linked ingredient is gone: the text decides again.
        #expect(marked(step, ["100 g zahăr"], [StepLink(word: "zahărul", lines: ["2 roșii"])]) == [["zahărul", "100 g zahăr"]])
        let links = RecipeText.withLink([StepLink(word: "aluatul", lines: ["1 ou"])], "Aluatul", [])
        #expect(links == [StepLink(word: "Aluatul", lines: [])])
        #expect(RecipeText.parseLinks(RecipeText.formatLinks(step, links)) == links)
        #expect(RecipeText.formatLinks("Coace 10 minute.", links) == "")
        #expect(RecipeText.parseLinks("[\"1 ou\"]").isEmpty)
    }

    @Test func selectionGrowsToWholeWords() {
        #expect(RecipeText.words(in: "Pune aluatul la rece", NSRange(location: 7, length: 3)) == NSRange(location: 5, length: 7))
        #expect(RecipeText.words(in: "Pune aluatul la rece", NSRange(location: 4, length: 1)) == nil)
        #expect(RecipeText.words(in: "unu\ndoi", NSRange(location: 0, length: 7)) == nil)
    }

    /// In the editor: a word gets another ingredient, and leaving asks first.
    @MainActor @Test func draftLinksAWord() throws {
        let r = Recipe(id: "a", title: "Chec", category: "", ingredients: ["300 g făină", "1 ou"], steps: ["Cerne făina."])
        let draft = RecipeDraft(recipe: r, server: nil)
        let id = try #require(draft.steps.first?.id)
        let word = StepWord(range: NSRange(location: 6, length: 5), word: "făina", rect: .zero)
        #expect(draft.linkedLines(word, step: id) == ["300 g făină"])
        #expect(!draft.dirty)
        draft.link(word, to: ["1 ou"], step: id)
        #expect(draft.linkedLines(word, step: id) == ["1 ou"])
        #expect(draft.dirty)
    }
}
