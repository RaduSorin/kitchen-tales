import Testing
import UIKit
@testable import KitchenTales

/// The words on the redesigned stories screens (design-polish/ios-stories-redesign/).
@MainActor
struct StoryRedesignTests {
    @Test func excerptCutsAtAWord() {
        let text = String(repeating: "lampa fermecată ", count: 30)
        let cut = StoryDetailView.excerpt(text, limit: 40)
        #expect(cut?.hasSuffix("…") == true)
        #expect((cut?.count ?? 0) <= 41)
        #expect(StoryDetailView.excerpt("Scurtă.\nGata.") == "Scurtă. Gata.")
        #expect(StoryDetailView.excerpt("  \n ") == nil)
    }

    @Test func nextLineSaysWhenItStops() {
        let next = Story(id: "n", title: "Regele Leu", emoji: "🦁", durationSec: 540)
        #expect(PlayerNextLine.title(next, left: 2) == "Regele Leu")
        #expect(PlayerNextLine.tail(next, left: 2) == "")
        #expect(PlayerNextLine.tail(next, left: 1) == " · apoi se oprește")
        #expect(PlayerNextLine.title(next, left: 0) == "Se oprește după povestea asta")
        #expect(PlayerNextLine.lead(nil, left: 3) == "")
    }

    @Test func heroIsTheStoryToContinueElseTheStoryOfTheDay() throws {
        let all = ["c", "a", "b"].map { Story(id: $0, title: $0, emoji: "⭐") }
        let paused = try #require(StoryHomePlan.hero(all, continuing: all[0], child: "Matei", day: 0))
        #expect(paused.story.id == "c")
        #expect(paused.kicker == "Continuă")
        let picked = try #require(StoryHomePlan.hero(all, continuing: nil, child: "Matei", day: 4))
        #expect(picked.story.id == "b")
        #expect(picked.kicker == "Povestea zilei pentru Matei")
        #expect(StoryHomePlan.hero(all, continuing: nil, child: "", day: 4)?.kicker == "Povestea zilei")
        #expect(StoryHomePlan.hero([], continuing: nil, child: "", day: 4)?.kicker == nil)
        #expect(StoryHomePlan.today(all, n: 2, day: 5).map(\.id) == ["c", "a"])
        #expect(StoryHomePlan.fresh(all, without: ["a"]).map(\.id) == ["c", "b"])
    }

    /// Whatever the picture, the cream text on the panel under it stays easy to read.
    @Test func heroPanelKeepsTheTextReadable() {
        for color: UInt32 in [0xFFFFFF, 0xF9C48A, 0x7FB5D9, 0xC8324A, 0x1C2E27, 0x000000] {
            #expect(ArtColor.contrast(ArtColor.readable(color), ArtColor.cream) >= ArtColor.wanted)
        }
        #expect(ArtColor.readable(0x1C2E27) == 0x1C2E27)
    }

    @Test func heroPanelTakesTheColourUnderThePicture() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 60, height: 60), format: format).image { context in
            UIColor.yellow.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
            UIColor(hex: 0x203040).setFill()
            context.fill(CGRect(x: 0, y: 40, width: 60, height: 20))
        }
        let color = try #require(ArtColor.bottomAverage(picture))
        let blue = Int(color & 0xFF), red = Int(color >> 16)
        #expect(abs(blue - 0x40) < 12)
        #expect(abs(red - 0x20) < 12)
    }

    @Test func downloadRowSaysWhatATapDoes() {
        #expect(StoryDetailView.downloadTitle(saved: false, busy: false) == "Descarcă")
        #expect(StoryDetailView.downloadTitle(saved: false, busy: true) == "Se descarcă…")
        #expect(StoryDetailView.downloadTitle(saved: true, busy: false) == "Descărcată · șterge de pe telefon")
    }

    @Test func libraryFavoritesFilter() {
        let all = [Story(id: "a", title: "A", emoji: "⭐", favorite: true), Story(id: "b", title: "B", emoji: "⭐")]
        #expect(LibraryView.stories(.favorites, all, saved: []).map(\.id) == ["a"])
    }

    @Test func librarySearchPrompt() {
        #expect(LibraryView.prompt(1) == "Caută într-o poveste")
        #expect(LibraryView.prompt(10) == "Caută în 10 povești")
    }
}
