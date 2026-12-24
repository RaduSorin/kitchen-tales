import Testing
import UIKit
@testable import KitchenTales

/// C3 library, playback and bedtime.
@MainActor
struct StoryRedesignTests {
    @Test func composerSuggestsEditableTitles() {
        var brief = StoryCreator.Brief()
        #expect(CreateStoryFlow.suggestedTitle(for: brief) == "O poveste nouă")
        brief.prompt = "  Prietenii din parc  "
        #expect(CreateStoryFlow.suggestedTitle(for: brief) == "Prietenii din parc")
        brief.prompt = String(repeating: "a", count: 100)
        #expect(CreateStoryFlow.suggestedTitle(for: brief).count == 56)
        brief.topics = ["curaj"]
        #expect(CreateStoryFlow.suggestedTitle(for: brief) == "O poveste despre curaj")
        brief.prompt = CreateStoryFlow.ideas[0].0
        #expect(CreateStoryFlow.suggestedTitle(for: brief) == "Vulpița și licuriciul")
    }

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
        #expect(PlayerNextLine.title(next, left: nil) == "Regele Leu")
        #expect(PlayerNextLine.title(nil, left: nil) == "Nimic după povestea asta")
        #expect(PlayerView.stopNote(.never) == " ")
        #expect(PlayerView.stopNote(.minutes(30)) == "se oprește singură după 30 de minute")
    }

    @Test func librarySearchPrompt() {
        #expect(LibraryView.prompt(1) == "Caută într-o poveste")
        #expect(LibraryView.prompt(10) == "Caută în 10 povești")
    }

    @Test func librarySortKeepsTheFilterAndUnknownDurationsLast() {
        let short = Story(id: "a", title: "Capitolul 2", emoji: "", durationSec: 240)
        let long = Story(id: "b", title: "Capitolul 10", emoji: "", durationSec: 480)
        let unknown = Story(id: "c", title: "Zbor", emoji: "")
        let other = Story(id: "d", title: "Ploaia", emoji: "", durationSec: 60)
        let items = [unknown, long, other, short]
        let saved = LibraryView.stories(.offline, items, saved: ["a", "b", "c"])
        #expect(LibraryView.sorted(saved, by: .library) == [unknown, long, short])
        #expect(LibraryView.sorted(saved, by: .shortest) == [short, long, unknown])
        #expect(LibraryView.sorted(saved, by: .title) == [short, long, unknown])
        #expect(LibraryView.stories(.offline, items, saved: []).isEmpty)
    }

    @Test func coverGivesSpaceToPlaybackControls() {
        #expect(PlayerView.coverSide(width: 390, height: 800, largeText: false) == 320)
        #expect(PlayerView.coverSide(width: 390, height: 800, largeText: true) == 150)
        #expect(PlayerView.coverSide(width: 320, height: 550, largeText: false) == 96)
        #expect(PlayerView.coverSide(width: 244, height: 1024, largeText: false) == 180)
    }

    @Test func playerGlowStaysDarkEnoughForWhiteText() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        func cover(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).image {
                color.setFill()
                $0.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
            }
        }
        let bright = try #require(CoverLight.blurred(cover(.white)))
        let dark = try #require(CoverLight.blurred(cover(.black)))
        #expect(abs(bright.shade - 0.6) < 0.02)
        #expect(dark.shade == 0.15)
        #expect(CoverLight.shade(brightest: 0.8) == 0.5)
    }

    @Test func playerSubtitleLeavesTheFolderToTheHeader() {
        let upload = Story(id: "a", title: "Aladdin", emoji: "", durationSec: 610, collection: "Povești Disney")
        #expect(PlayerView.subtitle(upload)?.hasPrefix("10 min") == true)
        #expect(PlayerView.subtitle(upload)?.contains("Disney") == false)
    }

    @Test func bedtimeShowsOnlyPlayableChoicesInOrder() {
        let first = Story(id: "a", title: "Prima", emoji: "", collection: "Seara")
        let second = Story(id: "b", title: "A doua", emoji: "", collection: "Seara")
        let queued = Story(id: "c", title: "A treia", emoji: "", collection: "Seara")
        let hidden = Story(id: "d", title: "Alta", emoji: "", collection: "Altele")
        let all = [first, second, hidden, queued]
        #expect(StoryLibrary.permitted(all, folders: []) == all)
        let visible = StoryLibrary.permitted(all, folders: ["Seara"])
        #expect(visible == [first, second, queued])
        let ids = ["d", "missing", "a", "c"]
        #expect(Bedtime.playbackOrder([first, second], queuedIDs: ids, available: visible) == [first, queued])
        #expect(Bedtime.playbackOrder(visible, queuedIDs: ids, available: visible) == [first, queued, second])
        #expect(Bedtime.playbackOrder([], queuedIDs: ids, available: visible).isEmpty)
    }

    @Test func folderCardShowsPicturesFirst() {
        let plain = Story(id: "plain", title: "Luna", emoji: "🌙")
        var painted: [Story] = []
        for id in ["a", "b", "c", "d"] {
            var story = Story(id: id, title: id, emoji: "🌙")
            story.coverKey = "covers/" + id
            painted.append(story)
        }
        #expect(LibraryView.cardCovers([plain] + painted).map(\.id) == ["a", "b", "c", "d"])
        #expect(LibraryView.cardCovers([plain, painted[0]]).map(\.id) == ["a", "plain"])
        #expect(LibraryView.cardCovers([]).isEmpty)
    }
}
