import SwiftUI

/// Povești, the first page of the stories side: "Ce ascultăm azi?" with the story to continue (or the
/// story of the day) as a big picture, then at most three rows: what comes next, what is new and the
/// folders. The library and the search open from here.
struct StoriesHomeView: View {
    /// Kid mode has a Bibliotecă tab; otherwise the library is pushed on this page.
    var openLibrary: ((LibraryView.Filter) -> Void)?
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @State private var path = NavigationPath()
    @State private var queueOpen = false
    @State private var topInset: CGFloat = 59

    var body: some View {
        let hero = StoryHomePlan.hero(store.stories, continuing: player.current ?? StoryHomePlan.continuing(store.stories),
                                      child: profile.settings.childName)
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let hero {
                        StoryHomeTop(plan: hero, topInset: topInset, search: { path.append(StoryPage.search) })
                            .id(hero.story.id)
                        sections(hero.story)
                            .padding(.horizontal, 20)
                            .padding(.top, 30)
                    } else {
                        StoryHomeHeader(onArt: false, search: { path.append(StoryPage.search) })
                        emptyState
                    }
                }
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .statusBarVeil()
            .readsTopInset($topInset)
            .ktNightBackground()
            .refreshable { await store.refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: StoryPage.self) { page in
                switch page {
                case .library(let filter): LibraryPage(filter: filter)
                case .search: StorySearchView(pushed: true)
                }
            }
            .navigationDestination(for: StoryFolder.self) { FolderView(folderName: $0.name) }
            .storyDetailDestination()
            .sheet(isPresented: $queueOpen) { UpNextSheet() }
        }
        .onAppear { openAskedPage() }
    }

    private func show(_ filter: LibraryView.Filter) {
        if let openLibrary { openLibrary(filter) } else { path.append(StoryPage.library(filter)) }
    }

    /// Test launches: `-tab library`, `-tab favorites`, `-screen folder…`.
    private func openAskedPage() {
        guard !kid.active, path.isEmpty else { return }
        if LaunchOptions.tab == "library" { path.append(StoryPage.library(.collections)) }
        if LaunchOptions.tab == "favorites" { path.append(StoryPage.library(.favorites)) }
        if LaunchOptions.screen == "folder-new" { path.append(StoryPage.library(.collections)) }
        else if LaunchOptions.screen?.hasPrefix("folder") == true, let folder = LibraryView.screenshotFolder(store.folders) { path.append(folder) }
    }

    // MARK: Sections

    private func sections(_ onTop: Story) -> some View {
        let queued = player.queuedStories.map(\.story)
        let next = queued.isEmpty ? StoryHomePlan.today(store.stories).filter { $0.id != onTop.id } : queued
        let recent = StoryHomePlan.fresh(store.recent, without: [onTop.id] + next.prefix(4).map(\.id))
        return VStack(alignment: .leading, spacing: 30) {
            if queued.isEmpty {
                StoryCoverRow(title: "Pentru azi", stories: next, link: StoryHomePlan.count(store.stories.count), action: { show(.all) })
            } else {
                StoryCoverRow(title: "Urmează", stories: next, link: "Coada", action: { queueOpen = true },
                              play: { story in Task { await player.playFromQueue(story, store: store) } })
            }
            StoryCoverRow(title: "Noi", stories: recent, link: "Toate", action: { show(.all) })
            folders
        }
    }

    @ViewBuilder private var folders: some View {
        let list = StoryHomePlan.folders(store.folders)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SectionHeading(title: "Foldere", link: "Toate", opens: true, action: { show(.collections) })
                FolderRows(folders: list)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 100)
            switch store.phase {
            case .loading, .idle:
                ProgressView().tint(Theme.Tale.accent)
                Text("Se încarcă poveștile…").font(.ktCallout).foregroundStyle(Theme.Tale.muted)
            case .failed(let message):
                EmptyStateView(symbol: "wifi.exclamationmark", title: "Nu am putut încărca", message: message)
                Button("Încearcă din nou") { Task { await store.refresh() } }.buttonStyle(.ktPrimary)
            case .loaded:
                EmptyStateView(symbol: "headphones", title: "Nicio poveste încă",
                               message: "Cu + poți crea o poveste, o citești tu sau încarci un fișier audio.")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The pages pushed from the first one.
enum StoryPage: Hashable {
    case library(LibraryView.Filter), search
}

/// The logo, search and + ("Poveste nouă"). In kid mode the lock sits at the left and the sticker
/// album at the right; search has a tab there.
private struct StoryHomeHeader: View {
    let onArt: Bool
    let search: () -> Void
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area

    var body: some View {
        HomeHeader(onArt: onArt, showsName: !kid.active) {
            if kid.active {
                AlbumButton()
            } else {
                Button(action: search) { HeaderIcon(symbol: "magnifyingglass", onArt: onArt) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Caută o poveste")
                Button { area.addingStory = true } label: { HeaderIcon(symbol: "plus", filled: true) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Poveste nouă")
            }
        }
    }
}

/// The top of the page: the logo, "Ce ascultăm azi?" and the story. By day the cover sits in a frame
/// under the question; in the evening it melts into the night, with its own colours blurred behind the
/// status bar. A tap on the cover opens the story's page.
private struct StoryHomeTop: View {
    let plan: StoryHomePlan.Hero
    let topInset: CGFloat
    let search: () -> Void
    @Environment(StoryStore.self) private var store
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        VStack(alignment: .leading, spacing: 0) {
            StoryHomeHeader(onArt: dark, search: search)
            if dark {
                cover { EveningCover(story: plan.story) }
            } else {
                HomeQuestion(start: "Ce ascultăm", end: "azi?")
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 12)
                cover {
                    StoryCover(story: plan.story, cornerRadius: 18)
                        .frame(height: 226)
                        .shadow(color: .black.opacity(0.16), radius: 8, y: 4)
                }
                .padding(.horizontal, 20)
            }
            StoryHeroWords(plan: plan)
                .padding(.horizontal, 20)
                .padding(.top, dark ? -34 : 14)
        }
        .background(alignment: .top) {
            if dark { EveningGlow(story: plan.story, topInset: topInset) }
        }
    }

    private func cover<Face: View>(@ViewBuilder _ face: @escaping () -> Face) -> some View {
        StoryOpenLink(story: plan.story, queue: StoryDetailView.folderStories(store.stories, of: plan.story), zoom: "hero-" + plan.story.id) {
            face().frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(plan.story.title)
        .accessibilityHint("Deschide pagina poveștii")
        .storyContextMenu(plan.story)
    }
}

/// The cover in the evening: no frame, its edges fade into the glow behind it.
private struct EveningCover: View {
    let story: Story

    var body: some View {
        StoryCover(story: story, cornerRadius: 0)
            .frame(height: 320)
            .mask {
                LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12),
                                       .init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
    }
}

/// The cover's colours, blurred and darkened, from behind the status bar down to the title.
private struct EveningGlow: View {
    let story: Story
    let topInset: CGFloat

    var body: some View {
        StoryCover(story: story, cornerRadius: 0, showsEmoji: false)
            .frame(height: topInset + 400)
            .blur(radius: 34, opaque: true)
            .overlay(Color.black.opacity(0.42))
            .clipped()
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 0.97)],
                               startPoint: .top, endPoint: .bottom)
            }
            .padding(.top, -topInset)
            .allowsHitTesting(false)
    }
}

/// Why this story, its title, how much is left, and the round play button.
private struct StoryHeroWords: View {
    let plan: StoryHomePlan.Hero

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                PageKicker(text: plan.kicker)
                Text(plan.story.title)
                    .font(.ktTitle)
                    .foregroundStyle(Theme.Tale.text)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .accessibilityAddTraits(.isHeader)
                Text(StoryProgress.left(plan.story) ?? StoryDetailView.meta(plan.story))
                    .font(.kt(.subheadline))
                    .foregroundStyle(Theme.Tale.muted)
                    .lineLimit(2)
                if let value = StoryProgress.of(plan.story) {
                    StoryProgressLine(value: value, height: 5).padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            StoryHeroPlayButton(story: plan.story)
        }
    }
}

private struct StoryHeroPlayButton: View {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        let playing = player.current?.id == story.id && player.isPlaying
        let word = StoryPlayWord.of(story, playing: playing)
        Button {
            if player.current?.id == story.id { player.togglePlay() } else {
                let queue = StoryDetailView.folderStories(store.stories, of: story)
                Task { await player.play(story, queue: queue, store: store) }
                player.showsPlayer = true
            }
        } label: {
            RoundActionIcon(symbol: playing ? "pause.fill" : "play.fill")
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(word) „\(story.title)”")
    }
}

/// The one word on a story's main button, the same everywhere.
enum StoryPlayWord {
    static func of(_ story: Story, playing: Bool) -> String {
        if playing { return "Pauză" }
        return PlaybackMemory.position(story.id) > 5 ? "Continuă" : "Ascultă"
    }
}

/// What the first page of the stories side shows.
enum StoryHomePlan {
    struct Hero {
        let story: Story
        let kicker: String
    }

    /// Local days since 1970, so the day's stories change at midnight here.
    static var day: Int {
        let now = Date()
        return Int((now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: now))) / 86400)
    }

    static func continuing(_ stories: [Story]) -> Story? {
        guard let id = PlaybackMemory.lastStoryId, PlaybackMemory.position(id) > 5 else { return nil }
        return stories.first { $0.id == id }
    }

    /// The story playing or left half-way, else the story of the day.
    static func hero(_ stories: [Story], continuing: Story?, child: String, day: Int = StoryHomePlan.day) -> Hero? {
        if let continuing { return Hero(story: continuing, kicker: "Continuă") }
        guard let first = today(stories, day: day).first else { return nil }
        return Hero(story: first, kicker: child.isEmpty ? "Povestea zilei" : "Povestea zilei pentru \(child)")
    }

    /// A different set each day, starting with the story of the day.
    static func today(_ stories: [Story], n: Int = 8, day: Int = StoryHomePlan.day) -> [Story] {
        // In a fixed order (not the order the list arrived in, which differs between the saved
        // copy and the server), so the day's pick stays the same all day.
        let sorted = stories.sorted { $0.id < $1.id }
        guard !sorted.isEmpty else { return [] }
        let start = day % sorted.count
        return Array((sorted[start...] + sorted[..<start]).prefix(n))
    }

    /// The newest stories, without the ones already on the page.
    static func fresh(_ recent: [Story], without shown: [String]) -> [Story] {
        recent.filter { !shown.contains($0.id) }
    }

    /// The first few folders with something in them (ours come first); the rest are in Bibliotecă.
    static func folders(_ all: [StoryFolder], limit: Int = 4) -> [StoryFolder] {
        Array(all.filter { !$0.items.isEmpty }.prefix(limit))
    }

    /// "201 povești".
    static func count(_ n: Int) -> String { TodayIdeas.count(n, "o poveste", "povești") }

    static func minutes(_ sec: Double) -> String { "\(max(1, Int((sec / 60).rounded()))) min" }
}

/// Folders as rows on the page, with a hairline under each.
struct FolderRows: View {
    let folders: [StoryFolder]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(folders) { folder in
                NavigationLink(value: folder) { FolderRow(folder: folder, inset: 0) }
                    .buttonStyle(.plain)
                PageRule()
            }
        }
    }
}

/// A folder as a row: its first cover, the name and "23 de povești · 2 noi".
struct FolderRow: View {
    let folder: StoryFolder
    var inset: CGFloat = 12
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let first = folder.items.first(where: { $0.coverKey != nil }) ?? folder.items.first {
                    StoryCover(story: first, cornerRadius: 6, showsEmoji: false)
                } else {
                    Text(folder.icon ?? "📁").font(.kt(.title3, .semibold))
                }
            }
            .frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(Self.title(folder)).font(.ktBody).foregroundStyle(Theme.Tale.text)
                Text(folder.subtitle + Self.tags(folder)).font(.ktFootnote).foregroundStyle(Theme.Tale.muted)
            }
            .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
            Spacer(minLength: 4)
            RowChevron()
        }
        .padding(.horizontal, inset)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    static func title(_ folder: StoryFolder) -> String {
        [folder.icon, folder.name].compactMap { $0 }.joined(separator: " ")
    }

    /// " · 2 noi · 1 în curs" (empty when there is nothing new or started).
    static func tags(_ folder: StoryFolder) -> String {
        let fresh = folder.items.filter { PlaybackMemory.isNew($0) }.count
        let started = folder.items.filter { PlaybackMemory.position($0.id) > 5 }.count
        var out = ""
        if fresh > 0 { out += fresh == 1 ? " · 1 nouă" : " · \(fresh) noi" }
        if started > 0 { out += " · \(started) în curs" }
        return out
    }
}

/// A row of covers under a section title. A tap on a cover opens the story's page (it grows from
/// the cover); the small button in the cover's corner plays it at once.
struct StoryCoverRow: View {
    let title: String
    let stories: [Story]
    var link: String?
    var action: () -> Void = {}
    /// What the small button does; by default the story plays with this row after it.
    var play: ((Story) -> Void)?
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid

    private static let side: CGFloat = 136

    var body: some View {
        if !stories.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeading(title: title, link: link, opens: true, action: action)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(stories) { story in tile(story) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 6)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -20)
            }
        }
    }

    private func tile(_ story: Story) -> some View {
        StoryOpenLink(story: story, queue: stories, zoom: title + "-" + story.id) {
            CoverTile(story: story, width: Self.side)
        }
        .buttonStyle(PressableStyle())
        .storyContextMenu(story)
        .overlay(alignment: .topLeading) {
            // In kid mode the whole cover already plays.
            if !kid.active {
                CoverPlayButton(story: story) { start(story) }
                    .frame(width: Self.side, height: Self.side, alignment: .bottomTrailing)
            }
        }
    }

    private func start(_ story: Story) {
        if player.current?.id == story.id { player.togglePlay(); return }
        if let play { play(story); return }
        Task { await player.play(story, queue: stories, store: store) }
    }
}

/// The small round play button in the corner of a cover (44 points to touch).
struct CoverPlayButton: View {
    let story: Story
    let action: () -> Void
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        let playing = player.current?.id == story.id && player.isPlaying
        Button(action: action) {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.Art.ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.Art.text.opacity(0.94)))
                .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(StoryPlayWord.of(story, playing: playing)) „\(story.title)”")
    }
}

/// A plain heart (no circle), gold when the story is a favourite.
struct FavoriteButton: View {
    let story: Story
    var size: CGFloat = 44
    @Environment(StoryStore.self) private var store

    var body: some View {
        let favorite = store.story(story.id)?.favorite ?? story.favorite
        Button {
            Task { await store.toggleFavorite(story.id) }
        } label: {
            Image(systemName: favorite ? "heart.fill" : "heart")
                .font(.system(size: size * 0.56, weight: .medium))
                .foregroundStyle(favorite ? Theme.Night.moon : Theme.Tale.text)
                .frame(width: size, height: size)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: favorite)
        .accessibilityLabel(favorite ? "Scoate de la favorite" : "Adaugă la favorite")
    }
}

/// A light press: the tile shrinks a little while held.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

extension View {
    /// Long press on a story: play next, add to the queue, play, favourite.
    func storyContextMenu(_ story: Story) -> some View { modifier(StoryContextMenu(story: story)) }
}

private struct StoryContextMenu: ViewModifier {
    let story: Story
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(KidMode.self) private var kid: KidMode?
    @State private var confirmDelete = false
    @State private var failed = false

    func body(content: Content) -> some View {
        content.contextMenu {
            Section { QueueMenuItems(story: story) }
            Button { Task { await player.play(story, store: store) } } label: { Label("Ascultă acum", systemImage: "play.fill") }
            let favorite = store.story(story.id)?.favorite ?? story.favorite
            Button { Task { await store.toggleFavorite(story.id) } } label: {
                Label(favorite ? "Scoate de la favorite" : "Adaugă la favorite", systemImage: favorite ? "heart.slash" : "heart")
            }
            if store.offline.saved.contains(story.id) {
                Button(role: .destructive) { store.offline.remove([story.id]) } label: {
                    Label("Șterge de pe telefon", systemImage: "trash")
                }
            } else {
                Button { Task { await store.offline.download(story, links: store.links) } } label: {
                    Label("Descarcă", systemImage: "arrow.down.circle")
                }
            }
            // Our own story can be deleted for good (audio, cover and the copy on the phone),
            // not only from the phone.
            if (store.story(story.id) ?? story).mine && kid?.active != true {
                Section {
                    Button(role: .destructive) { confirmDelete = true } label: {
                        Label("Șterge povestea", systemImage: "trash.slash")
                    }
                }
            }
        } preview: {
            StoryCover(story: story).frame(width: 260, height: 260)
                .environment(store)
        }
        .confirmationDialog("Ștergi povestea „\(story.title)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Da, șterge de tot", role: .destructive) { remove() }
            Button("Nu", role: .cancel) {}
        } message: {
            Text("Dispare din aplicație și din cloud, pentru toată familia.")
        }
        .alert("Nu am putut șterge povestea", isPresented: $failed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Verifică internetul și încearcă din nou.")
        }
    }

    private func remove() {
        Task {
            do {
                if player.current?.id == story.id { player.close() }
                try await store.delete(story.id)
                Haptics.success()
            } catch {
                failed = true
            }
        }
    }
}
