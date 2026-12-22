import SwiftUI

// In kid mode a tap still plays straight away.

/// A story to push onto a NavigationStack.
struct StoryRoute: Hashable {
    let id: String
}

extension View {
    /// Lets a NavigationStack open a story's page (`NavigationLink(value: StoryRoute(...))`).
    func storyDetailDestination() -> some View {
        navigationDestination(for: StoryRoute.self) { StoryDetailView(storyId: $0.id) }
    }
}

/// A cover or row that opens the story's page, or plays it right away in kid mode.
struct StoryOpenLink<Label: View>: View {
    let story: Story
    let queue: [Story]
    @ViewBuilder var label: () -> Label
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid

    var body: some View {
        if kid.active {
            Button {
                Task { await player.play(story, queue: queue, store: store) }
                player.showsPlayer = true
            } label: { label() }
        } else {
            NavigationLink(value: StoryRoute(id: story.id)) { label() }
        }
    }
}

/// How far into a story this phone got, 0…1, or nil when it was not started.
enum StoryProgress {
    static func of(_ story: Story) -> Double? {
        let pos = PlaybackMemory.position(story.id)
        guard pos > 5, let total = story.durationSec, total > 0 else { return nil }
        return min(1, pos / total)
    }

    /// "mai sunt 6 min", or nil when the story was not started.
    static func left(_ story: Story) -> String? {
        let pos = PlaybackMemory.position(story.id)
        guard pos > 5, let total = story.durationSec, total > pos else { return nil }
        return "mai sunt " + StoryHomePlan.minutes(total - pos)
    }

    /// The stories started on this phone and not finished, the last one played first.
    static func started(_ stories: [Story]) -> [Story] {
        let list = stories.filter { PlaybackMemory.position($0.id) > 5 }
        guard let last = PlaybackMemory.lastStoryId, let i = list.firstIndex(where: { $0.id == last }) else { return list }
        var out = list
        out.insert(out.remove(at: i), at: 0)
        return out
    }
}

/// A thin gold line on a faint track: how much of a story was heard.
struct StoryProgressLine: View {
    let value: Double
    var height: CGFloat = 3

    var body: some View {
        Capsule().fill(FamilyPalette.stories.ink.opacity(0.15))
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(FamilyPalette.stories.accent).frame(width: geo.size.width * CGFloat(min(1, max(0, value))))
                }
            }
            .accessibilityHidden(true)
    }
}


struct StoryDetailView: View {
    let storyId: String
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dismiss) private var dismiss
    @State private var text: String?
    @State private var reading = false

    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if let story = store.story(storyId) {
            page(story)
        } else {
            ScrollView {
                if store.phase == .loaded {
                    EmptyStateView(symbol: "books.vertical", title: "Poveste indisponibilă",
                                   message: "Povestea nu mai este în bibliotecă.", palette: .stories)
                } else {
                    FamilyLoadNotice(state: store.phase.display(hasContent: false), subject: "povestea", palette: .stories) {
                        await store.refresh()
                    }
                    .padding(FamilyLayout.gutter)
                }
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .storyPaper()
        }
    }

    private func page(_ story: Story) -> some View {
        let folder = StoryLibrary.folderOf(story)
        let siblings = Self.folderStories(store.stories, of: story)
        return ScrollView {
            VStack(spacing: 0) {
                let edge: CGFloat = size.isAccessibilitySize ? 140 : 226
                StoryCover(story: story, cornerRadius: 22)
                    .frame(width: edge, height: edge)
                    .shadow(color: .black.opacity(0.16), radius: 12, y: 7)
                    .accessibilityHidden(true)
                    .padding(.top, 12)
                Text(story.title)
                    .font(.ktLargeTitle)
                    .foregroundStyle(FamilyPalette.stories.ink)
                    .multilineTextAlignment(.center)
                    .padding(.top, 22)
                    .accessibilityAddTraits(.isHeader)
                let meta = Self.meta(story)
                if !meta.isEmpty {
                    Text(meta).font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                        .padding(.top, 6)
                }
                VStack(spacing: 10) {
                    StoryDetailPlayButton(story: story, queue: siblings)
                    if text?.isEmpty == false {
                        Button { reading = true } label: { Label("Citește tu", systemImage: "book") }
                            .buttonStyle(StoryActionStyle(primary: false))
                    }
                }
                .padding(.top, 20)
                if let p = StoryProgress.of(story) {
                    StoryProgressLine(value: p).padding(.horizontal, 8).padding(.top, 10)
                }
                about
                actions(story)
                    .padding(.top, 22)
                more(story, siblings: siblings, folder: folder)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .storyPaper()
        .navigationTitle(folder)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { favoriteButton(story) }
            ToolbarItem(placement: .topBarTrailing) { StoryMoreMenu(story: story) }
        }
        .sheet(isPresented: $reading) { StoryTextSheet(story: story) }
        .task(id: story.id) {
            text = nil
            text = await store.text(of: story.id)
        }
    }

    private func favoriteButton(_ story: Story) -> some View {
        Button {
            Task { await store.toggleFavorite(story.id) }
        } label: {
            Image(systemName: story.favorite ? "heart.fill" : "heart")
                .contentTransition(.symbolEffect(.replace))
        }
        .sensoryFeedback(.selection, trigger: story.favorite)
        .accessibilityLabel(story.favorite ? "Scoate de la favorite" : "Adaugă la favorite")
    }

    /// La coadă and Pe telefon, as a grouped list.
    private func actions(_ story: Story) -> some View {
        let saved = store.offline.saved.contains(story.id)
        let downloading = store.offline.downloading.contains(story.id)
        return VStack(spacing: 0) {
            row("text.line.last.and.arrowtriangle.forward", "Adaugă la coadă") {
                kitchen.say(StoryPlayer.message(player.addToQueue(story, byKid: false), playing: player.current != nil))
            }
            .disabled(player.current?.id == story.id)
            NotebookDivider(inset: 50, palette: .stories)
            row(saved ? "checkmark.circle.fill" : "arrow.down.circle", saved ? "Pe telefon · șterge copia" : "Salvează pe telefon", busy: downloading) {
                if saved { store.offline.remove([story.id]) } else { Task { await store.offline.download(story, links: store.links) } }
            }
        }
        .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private func row(_ symbol: String, _ title: String, busy: Bool = false, run: @escaping () -> Void) -> some View {
        Button { run() } label: {
            HStack(spacing: 14) {
                Group {
                    if busy { ProgressView().tint(FamilyPalette.stories.accent) }
                    else { Image(systemName: symbol).font(.system(size: 17, weight: .medium)) }
                }
                .foregroundStyle(FamilyPalette.stories.accent)
                .frame(width: 22)
                Text(title).font(.ktBody).foregroundStyle(FamilyPalette.stories.ink)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// The opening lines in the italic serif; a tap opens the whole text.
    @ViewBuilder private var about: some View {
        if let text, let excerpt = Self.excerpt(text, limit: 160) {
            Button { reading = true } label: {
                Text("„" + excerpt + "”")
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(FamilyPalette.stories.muted)
                    .lineSpacing(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Deschide textul poveștii")
            .padding(.top, 22)
        }
    }

    @ViewBuilder private func more(_ story: Story, siblings: [Story], folder: String) -> some View {
        let others = siblings.filter { $0.id != story.id }
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Tot din \(folder)")
                    .font(.ktTitle3)
                    .foregroundStyle(FamilyPalette.stories.ink)
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 10) {
                        ForEach(others.prefix(12)) { s in
                            NavigationLink(value: StoryRoute(id: s.id)) {
                                StoryCover(story: s, cornerRadius: 10).frame(width: 84, height: 84)
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityLabel(s.title)
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -24)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 26)
        }
    }

    // MARK: Text

    /// "Vocea noastră · 10 min": where it came from (when that says something) and the length.
    static func meta(_ s: Story) -> String {
        let source: String? = switch s.source {
        case .recording: "Vocea noastră"
        case .generated: "Poveste creată de noi"
        case .upload: nil
        }
        return [source, s.minutesLabel].compactMap { $0 }.joined(separator: " · ")
    }

    /// The first ~200 characters of the story, cut at a word, with "…".
    static func excerpt(_ text: String, limit: Int = 200) -> String? {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard !flat.isEmpty else { return nil }
        guard flat.count > limit else { return flat }
        let cut = String(flat.prefix(limit))
        let words = cut.split(separator: " ").dropLast()
        return words.joined(separator: " ") + "…"
    }

    /// The stories of the same folder, in the library's order (the queue for Ascultă).
    static func folderStories(_ all: [Story], of story: Story) -> [Story] {
        let folder = StoryLibrary.folderOf(story)
        return all.filter { StoryLibrary.folderOf($0) == folder }
    }
}

/// The wide gold button: "Continuă · mai sunt 6 min", "Ascultă", or "Pauză" while it plays.
private struct StoryDetailPlayButton: View {
    let story: Story
    let queue: [Story]
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        let isCurrent = player.current?.id == story.id
        let playing = isCurrent && player.isPlaying
        Button {
            if isCurrent {
                player.togglePlay()
                if !playing { player.showsPlayer = true }
            } else {
                Task { await player.play(story, queue: queue.isEmpty ? [story] : queue, store: store) }
                player.showsPlayer = true
            }
        } label: {
            Label(Self.title(story, playing: playing), systemImage: playing ? "pause.fill" : "play.fill")
        }
        .buttonStyle(StoryActionStyle())
    }

    static func title(_ story: Story, playing: Bool) -> String {
        if playing { return "Pauză" }
        if let left = StoryProgress.left(story) { return "Continuă · " + left }
        return "Ascultă"
    }
}
