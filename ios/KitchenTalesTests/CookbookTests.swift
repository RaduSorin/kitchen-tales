import Foundation
import PDFKit
import Testing
import UIKit
@testable import KitchenTales

/// The same checks as test/cookbook.test.ts: both apps make the same book.
struct CookbookTests {
    private func entry(_ id: String, _ title: String, _ category: String) -> CookbookEntry {
        CookbookEntry(recipe: Recipe(id: id, title: title, category: category,
                                     ingredients: ["500 g făină", "Pentru glazură:", "zahăr"],
                                     steps: ["Amestecă.", "Coace 30 de minute."]))
    }

    private func photo(_ color: UIColor) throws -> Data {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 700)).image { ctx in
            color.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 900, height: 700))
        }
        let jpeg = try #require(picture.jpegData(compressionQuality: 0.9))
        return try #require(Cookbook.photo(jpeg))
    }

    @Test func ordersCategoriesLikeTheEditor() {
        let groups = Cookbook.groups([entry("1", "B", "Deserturi"), entry("2", "A", ""), entry("3", "Ș", "Aperitive"),
                                      entry("4", "C", "Ciorbe și supe"), entry("5", "A", "Deserturi")])
        #expect(groups.map(\.category) == ["Ciorbe și supe", "Deserturi", "Aperitive", "Altele"])
        #expect(groups[1].entries.map(\.recipe.title) == ["A", "B"])
    }

    @Test func keepsTheEntryDetails() {
        let logs = [RecipeLog(id: "l", recipeId: "1", favorite: true, cooked: ["2026-10-01", "2026-10-12"],
                              notes: [CookNote(day: "2026-10-12", text: "Mai multă dulceață", by: "Loredana")])]
        let request = CookbookRequest(options: .init(), authors: "", recipes: [entry("1", "Clătite", "Deserturi").recipe], logs: logs)
        let made = request.entries(photos: [:])
        #expect(made.count == 1)
        #expect(made[0].favorite && made[0].cooked == 2 && made[0].notes.count == 1)
    }

    @Test(arguments: [(false, false, 4), (true, false, 4), (false, true, 3), (true, true, 3)])
    func makesTheWebsBook(evening: Bool, a4: Bool, longPages: Int) throws {
        var pancakes = entry("2", "Clătite", "Deserturi")
        pancakes.favorite = true
        pancakes.cooked = 4
        pancakes.notes = [CookNote(day: "2026-10-12", text: "Mai multă dulceață", by: "Loredana")]
        pancakes.photo = try photo(.systemOrange)
        var soup = entry("1", "Ciorbă", "Ciorbe și supe")
        soup.photo = try photo(.systemGreen)
        let long = CookbookEntry(recipe: Recipe(
            id: "3", title: "Tocăniță 🍲", category: "Feluri principale",
            ingredients: (1...40).map { "\($0) ingredient de test destul de lung" },
            steps: Array(repeating: "Un pas lung care ocupă mai multe rânduri ca să treacă rețeta pe pagina următoare.", count: 16),
            nutrition: #"{"kcal":320,"protein":20,"carbs":30,"fat":10}"#))
        let book = Cookbook(entries: [soup, pancakes, long], authors: "Sorin și Loredana", evening: evening, a4: a4)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("caiet-\(evening)-\(a4).pdf")
        let pages = try book.write(to: url)
        #expect(pages == 4 + longPages) // cover, contents, two short recipes, then the long one

        let pdf = try #require(PDFDocument(url: url))
        #expect(pdf.pageCount == pages)
        let cover = try #require(pdf.page(at: 0))
        #expect(Int(cover.bounds(for: .mediaBox).width.rounded()) == (a4 ? 595 : 420))
        #expect(cover.string?.contains("noastre") == true)

        let contents = try #require(pdf.page(at: 1))
        #expect(contents.string?.contains("Cuprins") == true)
        let links = contents.annotations.sorted { $0.bounds.midY > $1.bounds.midY }
        #expect(links.count == 3)
        // The first link sits on the first row, in the upper part of the page, and opens page 3.
        let first = try #require(links.first)
        #expect(first.bounds.midY > contents.bounds(for: .mediaBox).height * 0.6)
        let action = first.action as? PDFActionGoTo
        let target = try #require(first.destination?.page ?? action?.destination.page)
        #expect(pdf.index(for: target) == 2)
        #expect(pdf.page(at: 2)?.string?.contains("Ciorbă") == true)
    }
}
