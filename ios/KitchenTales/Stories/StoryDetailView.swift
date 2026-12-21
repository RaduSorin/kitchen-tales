import SwiftUI

// The story's own page ("Revista"): tapping a cover opens it, like a book in a bookstore app,
// instead of starting the story. In kid mode a tap still plays straight away.

/// A story to push onto a NavigationStack.
struct StoryRoute: Hashable {
    let id: String
    /// The cover the page grows from (its `StoryZoomSource`), nil for the usual push.
    var zoom: String?
}

extension View {
    /// Lets a NavigationStack open a story's page (`NavigationLink(value: StoryRoute(...))`).
    func storyDetailDestination() -> some View { modifier(StoryDetailDestination()) }
}

private struct StoryDetailDestination: ViewModifier {
    @Namespace private var zoom

    func body(content: Content) -> some View {
        content
            .environment(\.storyZoom, zoom)
            .navigationDestination(for: StoryRoute.self) { route in page(route) }
    }

    @ViewBuilder private func page(_ route: StoryRoute) -> some View {
        if let source = route.zoom {
            StoryDetailView(storyId: route.id).navigationTransition(.zoom(sourceID: source, in: zoom))
        } else {
            StoryDetailView(storyId: route.id)
        }
    }
}

/// A cover or row that opens the story's page, or plays it right away in kid mode.
struct StoryOpenLink<Label: View>: View {
    let story: Story
    let queue: [Story]
    /// A name unique on the page: the story's page grows from this cover.
    var zoom: String?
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
            NavigationLink(value: StoryRoute(id: story.id, zoom: zoom)) { label() }
                .modifier(StoryZoomSource(id: zoom))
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

/// A thin accent line on a faint track: how much of a story was heard.
struct StoryProgressLine: View {
    let value: Double
    var height: CGFloat = 3

    var body: some View {
        Capsule().fill(Theme.ink.opacity(0.15))
            .frame(height: height)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(Theme.Night.moon).frame(width: geo.size.width * CGFloat(min(1, max(0, value))))
                }
            }
            .accessibilityHidden(true)
    }
}

/// The page: the story's picture from edge to edge, the title in the italic serif with where it
/// comes from and its length, the opening lines, two plain rows (queue, download) and the other
/// stories of the folder. Ascultă / Continuă and Text stay at the bottom, under the thumb.
struct StoryDetailView: View {
    let storyId: String
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KitchenModel.self) private var kitchen
    @State private var text: String?
    @State private var reading = false
    @State private var scrolled = false

    var body: some View {
        if let story = store.story(storyId) {
            page(story)
        } else {
            Text("Povestea nu mai este în bibliotecă.")
                .font(.ktCallout).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ktNightBackground()
        }
    }

    private func page(_ story: Story) -> some View {
        let siblings = Self.folderStories(store.stories, of: story)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                StoryHeroArt(story: story, height: 410)
                VStack(alignment: .leading, spacing: 0) {
                    heading(story)
                    about
                    actions(story)
                    more(story, siblings: siblings)
                }
                .padding(.horizontal, 20)
                .padding(.top, 22)
            }
            .padding(.bottom, 32)
        }
        .ignoresSafeArea(edges: .top)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 340 } action: { _, now in scrolled = now }
        .scrollIndicators(.hidden)
        .ktNightBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StoryDetailBar(story: story, queue: siblings) { reading = true }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(story.title).font(.ktTitle3).foregroundStyle(Theme.text).lineLimit(1)
                    .opacity(scrolled ? 1 : 0)
                    .accessibilityHidden(!scrolled)
            }
            ToolbarItem(placement: .topBarTrailing) { favoriteButton(story) }
            ToolbarItem(placement: .topBarTrailing) { StoryMoreMenu(story: story) }
        }
        .toolbarBackground(scrolled ? .automatic : .hidden, for: .navigationBar)
        .toolbarColorScheme(scrolled ? nil : .dark, for: .navigationBar)
        .hidesAppTabBar()
        .sheet(isPresented: $reading) { StoryTextSheet(story: story) }
        .task(id: story.id) { text = await store.text(of: story.id) }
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

    private func heading(_ story: Story) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(story.title)
                .font(.system(.largeTitle, design: .serif, weight: .semibold).italic())
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(Self.meta(story))
                .font(.system(.body))
                .foregroundStyle(Theme.muted)
            if let value = StoryProgress.of(story), let left = StoryProgress.left(story) {
                HStack(spacing: 12) {
                    StoryProgressLine(value: value, height: 4)
                    Text(left).font(.system(.footnote, weight: .semibold)).foregroundStyle(Theme.accent)
                }
                .padding(.top, 6)
            }
            Rectangle().fill(Theme.text).frame(height: 1)
                .padding(.top, 10)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Adaugă la coadă and Descarcă, as plain rows with a hairline under each.
    private func actions(_ story: Story) -> some View {
        let saved = store.offline.saved.contains(story.id)
        let downloading = store.offline.downloading.contains(story.id)
        return VStack(spacing: 0) {
            row("text.line.last.and.arrowtriangle.forward", "Adaugă la coadă") {
                kitchen.say(StoryPlayer.message(player.addToQueue(story, byKid: false), playing: player.current != nil))
            }
            .disabled(player.current?.id == story.id)
            PageRule()
            row(saved ? "checkmark.circle.fill" : "arrow.down.circle", Self.downloadTitle(saved: saved, busy: downloading), busy: downloading) {
                if saved { store.offline.remove([story.id]) } else { Task { await store.offline.download(story, links: store.links) } }
            }
            .disabled(downloading)
            PageRule()
        }
    }

    private func row(_ symbol: String, _ title: String, busy: Bool = false, run: @escaping () -> Void) -> some View {
        Button { run() } label: {
            HStack(spacing: 14) {
                Group {
                    if busy { ProgressView().tint(Theme.accent) }
                    else { Image(systemName: symbol).font(.system(size: 18, weight: .medium)) }
                }
                .foregroundStyle(Theme.accent)
                .frame(width: 26)
                Text(title).font(.ktBody).foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 56)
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
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Deschide textul poveștii")
            .padding(.top, 18)
            .padding(.bottom, 10)
        }
    }

    @ViewBuilder private func more(_ story: Story, siblings: [Story]) -> some View {
        let others = siblings.filter { $0.id != story.id }
        StoryCoverRow(title: "Tot din " + StoryLibrary.folderOf(story), stories: Array(others.prefix(12)))
            .padding(.top, 28)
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

    static func downloadTitle(saved: Bool, busy: Bool) -> String {
        if busy { return "Se descarcă…" }
        return saved ? "Descărcată · șterge de pe telefon" : "Descarcă"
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

/// The bar at the bottom of the page: Ascultă / Continuă and Text. The tab bar is hidden here, so
/// while another story plays the mini player shows above the buttons.
private struct StoryDetailBar: View {
    let story: Story
    let queue: [Story]
    let read: () -> Void
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        VStack(spacing: 12) {
            miniPlayer
            layout {
                playButton
                Button(action: read) { Text("Text").padding(.horizontal, 8) }
                    .buttonStyle(.ktSecondary)
                    .accessibilityLabel("Textul poveștii „\(story.title)”")
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background {
            Theme.background
                .overlay(alignment: .top) { PageRule() }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    /// Before iOS 26.1 the mini player already sits above this bar (`miniPlayerInset`).
    @ViewBuilder private var miniPlayer: some View {
        if #available(iOS 26.1, *), player.current != nil { MiniPlayer() }
    }

    private var playButton: some View {
        let isCurrent = player.current?.id == story.id
        let playing = isCurrent && player.isPlaying
        let word = StoryPlayWord.of(story, playing: playing)
        return Button {
            if isCurrent {
                player.togglePlay()
            } else {
                Task { await player.play(story, queue: queue.isEmpty ? [story] : queue, store: store) }
                player.showsPlayer = true
            }
        } label: {
            Label(word, systemImage: playing ? "pause.fill" : "play.fill").lineLimit(1)
        }
        .buttonStyle(.ktPrimaryWide)
        .accessibilityLabel("\(word) „\(story.title)”")
    }
}
