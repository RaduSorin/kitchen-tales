import Testing
import CoreGraphics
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
        // No timer in stories: it just goes on.
        #expect(PlayerNextLine.spoken(next, left: nil) == "Urmează: Regele Leu")
        #expect(PlayerNextLine.spoken(nil, left: nil) == "Nimic după povestea asta")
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

    @Test func downloadRowSaysWhatATapDoes() {
        #expect(StoryDetailView.downloadTitle(saved: false, busy: false) == "Descarcă")
        #expect(StoryDetailView.downloadTitle(saved: false, busy: true) == "Se descarcă…")
        #expect(StoryDetailView.downloadTitle(saved: true, busy: false) == "Descărcată · șterge de pe telefon")
    }

    @Test func libraryFavoritesFilter() {
        let all = [Story(id: "a", title: "A", emoji: "⭐", favorite: true), Story(id: "b", title: "B", emoji: "⭐")]
        #expect(LibraryView.stories(.favorites, all, saved: []).map(\.id) == ["a"])
    }

    @Test func playerPictureLeavesRoomForTheControls() {
        #expect(PlayerView.artHeight(CGSize(width: 390, height: 760), controls: 480) == 280)
        #expect(PlayerView.artHeight(CGSize(width: 320, height: 500), controls: 480) == 150)
        #expect(PlayerView.artHeight(CGSize(width: 430, height: 1000), controls: 480) == 374)
    }

    @Test func playerSaysWhereTheStoryIsFrom() {
        let ours = Story(id: "a", title: "A", emoji: "⭐", collection: "Basme", source: .recording)
        #expect(PlayerView.kicker(ours) == "Din Basme · vocea noastră")
        #expect(PlayerView.rateLabel(1) == "1×")
        #expect(PlayerView.rateLabel(1.25) == "1,25×")
    }
}
