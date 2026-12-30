import Foundation
import Testing
@testable import KitchenTales

/// The recipe text helpers must give the same answers as the web app (src/lib/scale.ts,
/// cooking.ts, format.ts), so a recipe reads the same in both apps.
@MainActor
struct RecipeTests {
    @Test(arguments: [
        ("500 g carne tocată", 1.5, "750 g carne tocată"),
        ("2 cepe", 0.5, "1 ceapă"),
        ("1 ou", 2.0, "2 ouă"),
        ("1 lingură zahăr", 3.0, "3 linguri zahăr"),
        ("600 g făină", 2.0, "1,2 kg făină"),
        ("2-3 căței usturoi", 2.0, "4-6 căței usturoi"),
        ("½ ceapă mare", 3.0, "1 ½ cepe mari"),
        ("Sare și piper", 2.0, "Sare și piper"),
        ("1 1/2 cană lapte", 2.0, "3 căni lapte"),
        // Analysis of 10 Nov (web PR #135): amounts in words, the plural above 1, whole pieces in ranges.
        ("o lingură zahăr", 2.0, "2 linguri zahăr"),
        ("O ceapă mare", 2.0, "2 cepe mari"),
        ("un ou", 3.0, "3 ouă"),
        ("două linguri ulei", 0.5, "1 lingură ulei"),
        ("3 linguri ulei", 0.5, "1 ½ linguri ulei"),
        ("1 cană orez", 1.5, "1 ½ căni orez"),
        ("1 lingură miere", 0.5, "½ lingură miere"),
        ("2-3 căței de usturoi", 0.5, "1-2 căței de usturoi"),
        ("2-3 ouă", 0.5, "1-2 ouă"),
        ("1-2 căței usturoi", 0.5, "1 cățel usturoi"),
        ("2-3 linguri ulei", 0.5, "1-1 ½ linguri ulei"),
        ("un pic de sare", 2.0, "un pic de sare"),
        ("o jumătate de ceapă", 2.0, "o jumătate de ceapă"),
        ("oregano", 2.0, "oregano"),
    ])
    func scalesLikeTheWeb(_ line: String, _ factor: Double, _ expected: String) {
        #expect(RecipeText.scaleIngredient(line, factor: factor) == expected)
    }

    @Test(arguments: [
        ("500 g carne tocată", "carne tocată", "500 g"),
        ("500g făină", "făină", "500 g"),
        ("1,5 l apă", "apă", "1,5 l"),
        ("2-3 căței de usturoi", "usturoi", "2-3 căței"),
        ("3 linguri orez", "orez", "3 linguri"),
        ("1 ½ linguri de ulei", "ulei", "1 ½ linguri"),
        ("½ ceapă mare", "ceapă mare", "½"),
        ("două ouă", "ouă", "două"),
        ("Sare după gust", "Sare", "după gust")
    ])
    func ingredientColumnsPreserveAmounts(_ line: String, _ name: String, _ amount: String) {
        let parts = RecipeText.ingredientColumns(line)
        #expect(parts.name == name)
        #expect(parts.amount == amount)
    }

    @Test(arguments: ["Sare și piper", "un pic de sare", "500 g", "2x400g roșii", "3-2", "Pentru sos:"])
    func incompleteOrUnknownQuantitiesStayIntact(_ line: String) {
        let parts = RecipeText.ingredientColumns(line)
        #expect(parts.amount == nil)
        #expect(parts.name == line)
    }

    @Test func shoppingUsesTheSelectedRowsAndIgnoresHeadings() {
        let lines = ["Pentru sos:", "1 ou", "", " 2 cepe ", "Pentru aluat:", "1 ou", " "]
        #expect(RecipeText.shoppingIngredients(lines, excluding: [1]) == ["2 cepe", "1 ou"])
        #expect(RecipeText.shoppingIngredients(lines, excluding: [1, 3, 5]).isEmpty)
        #expect(RecipeDetailView.listLabel(left: 0) == "Ai toate ingredientele")
        #expect(RecipeDetailView.listLabel(left: 3) == "Pune în listă (3)")
    }

    @Test func servingSelectionAndNutritionFallbacks() {
        #expect(RecipeText.servingFactor(base: 4, selected: 6) == 1.5)
        #expect(RecipeText.servingFactor(base: 0, selected: 6) == 1)
        #expect(RecipeText.servingFactor(base: nil, selected: nil) == 1)
        #expect(RecipeFactsText.allergenSummary(nil).contains("nu sunt disponibile"))
        #expect(RecipeFactsText.allergenSummary([]).contains("nu a identificat"))
        #expect(RecipeFactsText.allergenSummary([AllergenHit(key: "oua", from: ["ou"])]).contains("ouă"))
    }

    @Test func formatsQuantitiesInKitchenFractions() {
        #expect(RecipeText.formatQuantity(0.5) == "½")
        #expect(RecipeText.formatQuantity(2.0 / 3 * 4) == "2 ⅔")
        #expect(RecipeText.formatQuantity(1.1) == "1")
        #expect(RecipeText.formatQuantity(12.4) == "12")
    }

    @Test(arguments: [
        ("Lasă-le 15 minute la foc mic.", 900),
        ("Fierbe 5-7 min.", 420),
        ("Coace o oră și 30 de minute.", 5400),
        ("Lasă la dospit jumătate de oră.", 1800),
        ("Amestecă bine.", 0),
    ])
    func findsTheTimerInAStep(_ step: String, _ seconds: Int) {
        #expect(RecipeText.detectDuration(step) == seconds)
    }

    @Test func searchFindsOtherFormsOfAWord() {
        #expect(RecipeText.matches("2 cepe, 1 morcov", query: "ceapa"))
        #expect(RecipeText.matches("Ciorbă de perișoare", query: "ciorba"))
        #expect(!RecipeText.matches("Suc de portocale", query: "carne"))
        #expect(!RecipeText.matches("Dragonul care strănuta", query: "cartofi"))
        #expect(RecipeText.matches("Cartofi țărănești", query: "cart"))
        #expect(RecipeText.matches("orice", query: "  "))
    }

    @Test func formatsMinutesAndClock() {
        #expect(RecipeText.formatMinutes(45) == "45 min")
        #expect(RecipeText.formatMinutes(90) == "1 h 30")
        #expect(RecipeText.formatMinutes(120) == "2 h")
        #expect(RecipeText.clock(702) == "11:42")
        #expect(RecipeText.clock(3725) == "1:02:05")
    }

    @Test func weekStartsOnMonday() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        let wednesday = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 15)))
        let days = RecipeText.weekDays(of: wednesday, calendar: calendar)
        #expect(days.count == 7)
        #expect(RecipeText.dayKey(days[0], calendar: calendar) == "2026-11-09")
        #expect(RecipeText.dayKey(days[6], calendar: calendar) == "2026-11-15")
    }

    @Test func shoppingTreatsOtherAmountsAsTheSameLine() {
        #expect(RecipeStore.withoutAmount("500 g carne") == RecipeStore.withoutAmount("750 g carne"))
        #expect(RecipeStore.withoutAmount("2 cepe") != RecipeStore.withoutAmount("2 morcovi"))
    }

    @Test func readsARecipeRow() throws {
        let row: [String: Any] = ["id": "r", "title": "Supă", "category": NSNull(), "servings": 4, "ingredients": ["1 ceapă", "", NSNull()],
                                  "steps": ["Fierbe 10 minute."], "spaceGroups": ["space-a"], "readerGroups": ["everyone"]]
        let r = try #require(Recipe(row: row, mySpace: "space-a"))
        #expect(r.ingredients == ["1 ceapă"])
        #expect(r.category == "")
        #expect(r.mine && r.shared)
        #expect(r.detailLine == "")
    }

    /// The answer to a create or update hides `spaceGroups`; without `justSaved` a recipe just
    /// added looked like another space's, with no "Editează rețeta" until the next launch.
    @Test func aRecipeJustSavedIsOurs() throws {
        let row: [String: Any] = ["id": "r", "title": "Supă", "spaceGroups": NSNull(), "readerGroups": [String]()]
        #expect(try #require(Recipe(row: row, mySpace: "space-a", justSaved: true)).mine)
        #expect(try #require(Recipe(row: row, mySpace: "space-a")).mine == false)
    }

    @Test(arguments: [true, false]) @MainActor func savingKeepsTheRecipeOurs(isNew: Bool) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SavedRecipeStub.self]
        let config = BackendConfig(graphqlURL: try #require(URL(string: "https://kitchen.test/graphql")))
        let client = GraphQLClient(config: config, token: { @Sendable in "token" }, session: URLSession(configuration: configuration))
        let recipe = Recipe(id: "r", title: "Supă", category: "")
        let saved = try await RecipeServer(client: client, space: "space-a").save(recipe, isNew: isNew, facts: nil, spaceName: nil)
        #expect(saved.mine)
    }

    @Test func readsANoteFromItsJSON() throws {
        let log = try #require(RecipeLog(row: ["id": "l", "recipeId": "r", "notes": [#"{"day":"2026-11-11","text":"Bună","by":"Lori"}"#]]))
        #expect(log.notes.first?.text == "Bună")
        #expect(log.noteStrings.count == 1)
    }

    @Test func sortsShoppingLinesByAisle() {
        let expected = ["2 piepți de pui": "meat", "500 g carne tocată": "meat", "busuioc proaspăt": "produce",
                        "2 l lapte": "dairy", "lapte de cocos": "pantry", "8 roșii": "produce",
                        "hârtie de copt": "home", "ceva ciudat": "other"]
        for (text, aisle) in expected { #expect(ShoppingAisles.aisleOf(text) == aisle, "\(text)") }
    }

    @Test func saysHowLongAgo() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Bucharest")!
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 11, day: 11, hour: 15)))
        #expect(RecipeText.since("2026-11-11", now: now, calendar: calendar) == "azi")
        #expect(RecipeText.since("2026-11-10", now: now, calendar: calendar) == "ieri")
        #expect(RecipeText.since("2026-11-06", now: now, calendar: calendar) == "acum 5 zile")
        #expect(RecipeText.since("2026-11-04", now: now, calendar: calendar) == "acum o săptămână")
    }
}

/// Answers a recipe create or update like the server: without the row's space.
private final class SavedRecipeStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let row = #"{"id":"r","title":"Supă","spaceGroups":null,"readerGroups":[]}"#
        let body = Data(#"{"data":{"createRecipe":\#(row),"updateRecipe":\#(row)}}"#.utf8)
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
}
