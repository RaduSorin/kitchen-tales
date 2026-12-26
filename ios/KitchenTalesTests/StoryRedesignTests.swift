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

    @Test func ownPictureComesFirstAmongTheCovers() {
        #expect(StoryCoverChoice.places(hasPicture: false, scenes: 3) == [0, 1, 2])
        #expect(StoryCoverChoice.places(hasPicture: true, scenes: 2) == [StoryCoverChoice.picture, 0, 1])
        #expect(StoryCoverChoice.name(0) == "Copertă desenată 1")
    }

    @Test func workshopPictureAlwaysCoversItsFrame() {
        let sizes = [CGSize(width: 393, height: 276), CGSize(width: 393, height: 698), CGSize(width: 1024, height: 276)]
        for size in sizes {
            let frame = WorkshopFrame(width: size.width, height: size.height)
            let right = frame.shift + frame.wide + 0.01
            #expect(frame.tall >= size.height)
            #expect(frame.shift <= 0)
            #expect(right >= size.width)
        }
    }

    @Test func waitingSaysForWhom() {
        #expect(StoryWritingView.heading(child: "Ana", reading: false) == "Scriem povestea pentru Ana")
        #expect(StoryWritingView.heading(child: "", reading: false) == "Scriem povestea")
        #expect(StoryWritingView.heading(child: "Ana", reading: true) == "Pregătim lectura")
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
        let upload = Story(id: "a", title: "Aladdin", emoji: "", collection: "Povești Disney", durationSec: 610)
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

    @Test func nightOrderKeepsNewStoriesLast() {
        let plan: [Story] = ["a", "b", "c"].map { Story(id: $0, title: $0, emoji: "") }
        #expect(Bedtime.arranged(plan, order: []).map(\.id) == ["a", "b", "c"])
        #expect(Bedtime.arranged(plan, order: ["c", "gone", "a"]).map(\.id) == ["c", "a", "b"])
    }

    @Test func draggedRowLandsPastTheMiddleOfItsNeighbour() {
        let heights: [CGFloat] = [60, 60, 100]
        #expect(DragSlots.target(from: 0, heights: heights, drag: 50) == 0)
        #expect(DragSlots.target(from: 0, heights: heights, drag: 70) == 1)
        #expect(DragSlots.target(from: 2, heights: heights, drag: -400) == 0)
        #expect(DragSlots.offset(of: 1, from: 0, to: 1, height: 60) == -60)
        #expect(DragSlots.offset(of: 2, from: 0, to: 1, height: 60) == 0)
        #expect(DragSlots.offset(of: 0, from: 2, to: 0, height: 100) == 100)
    }

    @Test @MainActor func detailsBreakBetweenTheirParts() {
        #expect(DetailLine.breaks("o parte").isEmpty)
        #expect(DetailLine.breaks("a · b · c") == ["a · b\nc", "a\nb · c"])
    }

    @Test @MainActor func kidRingEmptiesWithTheTime() {
        #expect(KidTimeRing.fill(left: 15, total: 30) == 0.5)
        #expect(KidTimeRing.fill(left: 40, total: 30) == 1)
        #expect(KidTimeRing.fill(left: 5, total: 0) == 0)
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

    @Test func coverSwipeGoesWhereTheFingerSendsIt() {
        let step = CoverSwipe.step(side: 326, width: 390)
        #expect(step == 366)
        func target(_ move: CGFloat, _ predicted: CGFloat, next: Bool = true, back: Bool = true) -> Int {
            CoverSwipe.target(move, predicted: predicted, step: step, hasNext: next, hasBack: back)
        }
        // A short flick goes on, a slow short drag falls back, and so does one that turned round.
        #expect(target(-60, -300) == 1)
        #expect(target(-60, -80) == 0)
        #expect(target(-220, 40) == 0)
        #expect(target(200, 260) == -1)
        #expect(target(-300, -400, next: false) == 0)
        #expect(target(300, 400, back: false) == 0)
        // Free on both sides, soft where there is no story.
        #expect(CoverSwipe.shift(-100, step: step, hasNext: true, hasBack: false) == -100)
        let soft = CoverSwipe.shift(100, step: step, hasNext: true, hasBack: false)
        #expect(soft > 0 && soft < 60)
    }

    @Test func coversAroundTheStoryAreThereOnce() {
        let a = Story(id: "a", title: "A", emoji: ""), b = Story(id: "b", title: "B", emoji: "")
        let c = Story(id: "c", title: "C", emoji: "")
        #expect(CoverPlace.around(b, before: a, after: c).map(\.place) == [0, 1, -1])
        #expect(CoverPlace.around(a, before: b, after: b).map(\.id) == ["a", "b"])
        #expect(CoverPlace.around(a, before: nil, after: nil).map(\.id) == ["a"])
    }

    @Test func glowFollowsTheCover() {
        #expect(GlowLayer.strength(place: 0, shift: -100, step: 200) == 1)
        #expect(GlowLayer.strength(place: 1, shift: -100, step: 200) == 0.5)
        #expect(GlowLayer.strength(place: -1, shift: -100, step: 200) == 0)
        #expect(GlowLayer.strength(place: -1, shift: 200, step: 200) == 1)
    }

    @Test func queuePanelAndTimelineFollowTheFinger() {
        #expect(PlayerQueue.opens(drop: 100, height: 600))
        #expect(!PlayerQueue.opens(drop: 400, height: 600))
        #expect(SeekMath.x(from: 50, total: 100, width: 300, move: 30) == 180)
        #expect(SeekMath.over(-20, width: 300) == -20)
        #expect(SeekMath.over(320, width: 300) == 20)
        #expect(SeekMath.over(150, width: 300) == 0)
    }
}
