import Testing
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
        #expect(PlayerNextLine.title(next, left: nil) == "Regele Leu")
        #expect(PlayerNextLine.title(nil, left: nil) == "Nimic după povestea asta")
        #expect(PlayerView.stopNote(.never) == " ")
        #expect(PlayerView.stopNote(.minutes(30)) == "se oprește singură după 30 de minute")
    }

    @Test func librarySearchPrompt() {
        #expect(LibraryView.prompt(1) == "Caută într-o poveste")
        #expect(LibraryView.prompt(10) == "Caută în 10 povești")
    }

    @Test func searchFindsFoldersByName() {
        let story = Story(id: "n", title: "Regele Leu", emoji: "🦁", durationSec: 540)
        let all = [StoryFolder(name: "Povești Disney", items: [story], icon: nil, builtin: false, mine: true),
                   StoryFolder(name: "Pădure", items: [story], icon: nil, builtin: false, mine: true),
                   StoryFolder(name: "Gol", items: [], icon: nil, builtin: false, mine: true)]
        #expect(StorySearchView.folders(all, words: "").map(\.name) == ["Povești Disney", "Pădure"])
        #expect(StorySearchView.folders(all, words: "padure").map(\.name) == ["Pădure"])
        #expect(StorySearchView.folders(all, words: "gol").isEmpty)
    }

    @Test func playButtonsNameTheStory() {
        let story = Story(id: "never-played", title: "Regele Leu", emoji: "🦁", durationSec: 540)
        #expect(StoryPlayWord.label(StoryPlayWord.word(story, playing: true), story) == "Pauză „Regele Leu”")
        #expect(StoryPlayWord.label(StoryPlayWord.word(story, playing: false), story) == "Ascultă „Regele Leu”")
    }

    /// The word changed, the value the phone remembers did not.
    @Test func rowsKeepTheSavedChoice() {
        #expect(FolderView.Look.list.rawValue == "Listă")
        #expect(FolderView.Look.list.label == "Rânduri")
    }
}
