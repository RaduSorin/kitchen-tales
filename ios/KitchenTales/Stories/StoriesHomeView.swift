import SwiftUI

private enum StorySection: Hashable {
    case library, favorites, search
}

extension View {
    func storyDestinations() -> some View {
        navigationDestination(for: StoryFolder.self) { folder in
            FolderView(folderName: folder.name).nightDestination()
        }
        .storyDetailDestination()
    }

    /// The immersive library and detail screens still use the night backdrop.
    func nightDestination() -> some View {
        environment(\.colorScheme, .dark)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .tint(Theme.Night.moon)
    }
}

struct StoriesHomeView: View {
    var childLibrary: (() -> Void)? = nil
    var surprise: (() -> Void)? = nil
    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var size
    @State private var path = NavigationPath()
    @State private var handledLaunch = false
    private let palette = FamilyPalette.stories

    var body: some View {
        let slides = StoryHomePlan.slides(store.stories, child: profile.settings.childName, currentID: player.current?.id)
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 0) {
                    FamilyLead(palette: .stories, title: "Povești") {
                        if let first = slides.first {
                            StoryCover(story: first.story, cornerRadius: 0).id(first.id)
                        } else {
                            Image(systemName: "moon.stars").font(.system(size: 80)).foregroundStyle(.white.opacity(0.35))
                        }
                    } tools: {
                        if kid.active {
                            AlbumButton()
                        } else {
                            NavigationLink(value: StorySection.search) {
                                Image(systemName: "magnifyingglass").familyCircle(.stories)
                            }.accessibilityLabel("Caută o poveste")
                            AddStoryButton()
                        }
                    } detail: {
                        if let first = slides.first {
                            StoryLeadActions(slide: first, queue: slides.map(\.story))
                        }
                    }
                    .padding(.top, kid.active ? 48 : 0)

                    VStack(alignment: .leading, spacing: 20) {
                        if store.showingCopy { FamilyCopyNotice { await store.refresh() } }
                        shortcuts
                        if store.stories.isEmpty {
                            emptyState
                        } else {
                            tonight(onTop: Set(slides.prefix(1).map(\.story.id)))
                        }
                        if !kid.active {
                            HStack(spacing: 12) {
                                AlbumButton()
                                Text("Insigne").font(.headline)
                                Spacer()
                                ProfileButton()
                            }
                            .foregroundStyle(palette.ink)
                        }
                    }
                    .familyPanel(palette)
                }
            }
            .background(palette.paper.ignoresSafeArea())
            .refreshable { await store.refresh() }
            .navigationTitle("Povești")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .storyDestinations()
            .navigationDestination(for: StorySection.self) { section in
                if !kid.active {
                    switch section {
                    case .library: LibraryView(path: $path).nightDestination()
                    case .favorites: FavoritesView().nightDestination()
                    case .search: SearchView(scope: .stories).recipeDestinations()
                    }
                }
            }
        }
        .task {
            guard !kid.active, !handledLaunch, LaunchOptions.area == .stories else { return }
            handledLaunch = true
            switch LaunchOptions.tab.flatMap(StoryTab.init(rawValue:)) {
            case .library: path.append(StorySection.library)
            case .favorites: path.append(StorySection.favorites)
            case .search: path.append(StorySection.search)
            default: break
            }
        }
    }

    private func openLibrary() {
        if let childLibrary { childLibrary() } else { path.append(StorySection.library) }
    }

    @ViewBuilder private var shortcuts: some View {
        if kid.active {
            if let surprise {
                Button(action: surprise) { Label("Surpriză", systemImage: "shuffle") }
                    .buttonStyle(.ktPrimaryWide)
                    .disabled(store.stories.isEmpty)
            }
        } else {
            FamilyLayout.row(size) {
                sectionLink(.library, title: "Bibliotecă", icon: "books.vertical")
                sectionLink(.favorites, title: "Favorite", icon: "heart")
            }
            Button { Bedtime.shared.open() } label: {
                let bedtime = Bedtime.shared.settings
                FamilyShortcut(palette: .stories, icon: "moon.stars", title: "Noapte bună",
                               subtitle: bedtime.enabled ? Self.subtitle(bedtime) : "Rutina de seară")
            }.buttonStyle(PressableStyle())
        }
    }

    private func sectionLink(_ section: StorySection, title: String, icon: String) -> some View {
        NavigationLink(value: section) {
            Label(title, systemImage: icon)
                .font(.body.weight(.medium))
                .foregroundStyle(palette.accent)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card))
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(palette.ink.opacity(0.12)))
        }
        .buttonStyle(PressableStyle())
    }

    /// "diseară la 20:30, culcarea", or today's date when no bedtime is set.
    static func subtitle(_ bedtime: Bedtime.Settings) -> String {
        bedtime.enabled ? "diseară la " + Bedtime.timeLabel(bedtime) + ", culcarea" : NotebookDate.today()
    }

    // MARK: Sections

    @ViewBuilder private func tonight(onTop: Set<String>) -> some View {
        let stories = store.stories
        let listened = StoryHomePlan.recentlyPlayed(stories, played: PlaybackMemory.playedIDs, excluding: onTop)
        let used = onTop.union(listened.map(\.id))
        let started = StoryProgress.started(stories).filter { !used.contains($0.id) }
        let continued = used.union(started.map(\.id))
        let tonightRow = StoryHomePlan.tonight(stories).filter { !continued.contains($0.id) }
        let recent = store.recent.filter { !continued.contains($0.id) && !tonightRow.contains($0) }
        QueueTonightCard()
        StoryCoverRow(title: "Ascultate recent", stories: listened)
        StoryCoverRow(title: StoryHomePlan.evening ? "Pentru diseară" : "Pentru azi", stories: tonightRow, openAll: openLibrary)
        StoryCoverRow(title: "Începute", stories: started)
        StoryCoverRow(title: "Adăugate recent", stories: recent, openAll: openLibrary)
        collections
    }

    @ViewBuilder private var collections: some View {
        let folders = store.folders.filter { !$0.items.isEmpty }
        if !folders.isEmpty {
            NotebookGroup(title: "Dosare") {
                ForEach(Array(folders.enumerated()), id: \.element.id) { i, folder in
                    if i > 0 { NotebookDivider(inset: 68) }
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        VStack(spacing: 16) {
            switch store.phase {
            case .loading, .idle:
                ProgressView().tint(palette.accent)
                Text("Se încarcă poveștile…").font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
            case .failed(let message):
                EmptyStateView(symbol: "wifi.exclamationmark", title: "Nu am putut încărca", message: message)
                Button("Încearcă din nou") { Task { await store.refresh() } }.buttonStyle(.ktPrimary)
            case .loaded:
                EmptyStateView(symbol: "moon.stars", title: "Nicio poveste încă",
                               message: kid.active ? "Nu sunt povești disponibile acum." : "Cu + poți crea o poveste, o citești tu sau încarci un fișier audio.")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// A folder as a grouped-list row: its first cover, the name and "23 de povești · 2 noi".
struct FolderRow: View {
    let folder: StoryFolder

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let first = folder.items.first(where: { $0.coverKey != nil }) ?? folder.items.first {
                    StoryCover(story: first, cornerRadius: 6, showsEmoji: false)
                } else {
                    Text(folder.icon ?? "📁").font(.title3)
                }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(CollectionCard.title(folder)).font(.ktBody).foregroundStyle(Theme.text).lineLimit(1)
                Text(folder.subtitle + CollectionCard.tags(folder)).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            RowChevron()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct StoryLeadActions: View {
    let slide: StoryHomePlan.Slide
    let queue: [Story]
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let story = slide.story
        let isCurrent = player.current?.id == story.id
        let playing = isCurrent && player.isPlaying
        FamilyLayout.row(size) {
            StoryOpenLink(story: story, queue: queue) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(slide.kicker).font(.footnote.bold()).textCase(.uppercase)
                    Text(story.title).font(.ktTitle)
                    if isCurrent, player.duration > 0 {
                        ProgressView(value: min(1, max(0, player.position / player.duration)))
                            .tint(Color(hex: 0xFFDA8B))
                        Text("\(clockTime(player.remaining)) rămase").font(.footnote.monospacedDigit())
                    } else if let progress = slide.progress {
                        ProgressView(value: progress).tint(Color(hex: 0xFFDA8B))
                    } else if let quote = StoryQuote.opening(story) {
                        Text(quote).font(.subheadline).lineLimit(size.isAccessibilitySize ? nil : 2)
                    } else if let minutes = story.minutesLabel {
                        Text(minutes).font(.subheadline)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .storyContextMenu(story)
            HStack(spacing: 4) {
                FavoriteButton(story: story).environment(\.colorScheme, .dark)
                Button {
                    if isCurrent { player.togglePlay() }
                    else {
                        Task { await player.play(story, queue: queue, store: store) }
                        player.showsPlayer = true
                    }
                } label: {
                    Image(systemName: playing ? "pause.fill" : "play.fill").familyCircle(.stories, size: 48)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel((playing ? "Pauză" : slide.action) + ", " + story.title)
            }
        }
    }
}

/// A line from the story for the italic quote: its opening words, in Romanian quotes.
enum StoryQuote {
    static func opening(_ story: Story, limit: Int = 90) -> String? {
        let text = (story.text ?? "").split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("#") }
        guard let text else { return nil }
        let short = text.count > limit ? String(text.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…" : text
        return "„" + short + "”"
    }
}

/// What the stories Acasă shows, by the web's rules (storiesOfTheDay and the slides in
/// StoriesHome.tsx).
enum StoryHomePlan {
    struct Slide: Identifiable {
        let story: Story
        let kicker: String
        let action: String
        var progress: Double?
        var id: String { story.id }
    }

    /// "Tonight" from 17:00 (the web follows the sunset over București).
    static var evening: Bool {
        let h = Calendar.current.component(.hour, from: Date())
        return h >= 17 || h < 5
    }

    /// Local days since 1970, so tonight's stories change at midnight here.
    static var day: Int {
        let now = Date()
        return Int((now.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: now))) / 86400)
    }

    static func continuing(_ stories: [Story]) -> Story? {
        guard let id = PlaybackMemory.lastStoryId, PlaybackMemory.position(id) > 5 else { return nil }
        return stories.first { $0.id == id }
    }

    /// A different set each day, starting with the story of the day, without the one to continue.
    static func tonight(_ stories: [Story], n: Int = 8) -> [Story] {
        let skip = continuing(stories)?.id
        // In a fixed order (not the order the list arrived in, which differs between the saved
        // copy and the server), so the day's pick stays the same all day.
        let sorted = stories.sorted { $0.id < $1.id }
        let pool = sorted.count > 1 ? sorted.filter { $0.id != skip } : sorted
        guard !pool.isEmpty else { return [] }
        let start = day % pool.count
        return Array((pool[start...] + pool[..<start]).prefix(n))
    }

    static func minutes(_ sec: Double) -> String { "\(max(1, Int((sec / 60).rounded()))) min" }

    /// Only resolve IDs against the active library. In child mode this excludes hidden folders.
    static func recentlyPlayed(_ stories: [Story], played: [String], excluding: Set<String>) -> [Story] {
        let visible = Dictionary(stories.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = excluding
        var result: [Story] = []
        for id in played.reversed() {
            if let story = visible[id], seen.insert(id).inserted { result.append(story) }
            if result.count == 6 { break }
        }
        return result
    }

    static func slides(_ stories: [Story], child: String, currentID: String? = nil) -> [Slide] {
        var out: [Slide] = []
        func add(_ s: Slide?) { if let s, !out.contains(where: { $0.id == s.id }) { out.append(s) } }
        let forChild = child.isEmpty ? "" : " pentru \(child)"
        if let current = stories.first(where: { $0.id == currentID }) {
            add(Slide(story: current, kicker: "În player", action: "Continuă"))
        }
        if let c = continuing(stories) {
            let pos = PlaybackMemory.position(c.id)
            let kicker: String
            if let d = c.durationSec, d > 0 { kicker = "Continuă · mai sunt " + minutes(max(0, d - pos)) }
            else { kicker = "Continuă · de la " + clockTime(pos) }
            add(Slide(story: c, kicker: kicker, action: "Continuă", progress: StoryProgress.of(c)))
        }
        let night = tonight(stories)
        if let first = night.first {
            add(Slide(story: first, kicker: evening ? "Povestea de diseară" + forChild : "Povestea zilei", action: "Ascultă"))
        }
        if let newest = stories.first { add(Slide(story: newest, kicker: "Adăugată recent", action: "Ascultă")) }
        for s in night where out.count < 3 {
            add(Slide(story: s, kicker: evening ? "Tot pentru diseară" : "Tot pentru azi", action: "Ascultă"))
        }
        return out
    }
}

struct StoryCoverRow: View {
    let title: String
    let stories: [Story]
    var openAll: (() -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var size
    private let palette = FamilyPalette.stories

    var body: some View {
        if !stories.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                FamilyLayout.row(size) {
                    Text(title).font(.ktTitle2).foregroundStyle(palette.ink)
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let openAll {
                        Button("Toate", action: openAll)
                            .foregroundStyle(palette.accent)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Deschide biblioteca")
                    }
                }
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: FamilyLayout.gap) {
                        ForEach(stories) { story in
                            StoryOpenLink(story: story, queue: stories) {
                                tile(story)
                                    .containerRelativeFrame(.horizontal, count: size.isAccessibilitySize ? 1 : 2,
                                                            spacing: FamilyLayout.gap)
                            }
                            .buttonStyle(PressableStyle())
                            .storyContextMenu(story)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
            }
        }
    }

    private func tile(_ story: Story) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.aspectRatio(1.2, contentMode: .fit)
                .overlay { StoryCover(story: story, cornerRadius: Theme.Radius.card) }
                .overlay(alignment: .bottom) {
                    if let progress = StoryProgress.of(story) {
                        ProgressView(value: progress).tint(Color(hex: 0xFFDA8B))
                            .padding(.horizontal, 12).padding(.bottom, 8)
                    }
                }
            Text(story.title).font(.headline).foregroundStyle(palette.ink)
                .lineLimit(size.isAccessibilitySize ? nil : 2).multilineTextAlignment(.leading)
            if let line = CoverTile.line(story, showsFolder: false) {
                Label(line, systemImage: "clock").font(.footnote).foregroundStyle(palette.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Toată biblioteca Bibliotecă": a muted line with a gold link.
struct NoteLink: View {
    let text: String
    let link: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            (Text(text + " ").foregroundStyle(Theme.Night.muted) + Text(link).foregroundStyle(Theme.Night.moon).bold())
                .font(.system(.subheadline))
        }
        .buttonStyle(.plain)
    }
}

/// A folder as a calm collection card: a faint neutral card, the name in serif, "4 povești ·
/// 36 min" with "2 noi" or "1 în curs" in gold text, and three covers fanned on the right.
struct CollectionCard: View {
    let folder: StoryFolder
    /// 104 points at the default text size, taller with bigger text so the title fits.
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 104

    var body: some View {
        let art = folder.items.filter { $0.coverKey != nil } + folder.items.filter { $0.coverKey == nil }
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title(folder))
                    .font(.system(.headline, design: .serif, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                (Text(folder.items.isEmpty ? "gol" : folder.subtitle).foregroundStyle(Theme.Night.muted)
                    + Text(Self.tags(folder)).foregroundStyle(Theme.Night.moon).bold())
                    .font(.system(.footnote))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if art.isEmpty {
                Text(folder.icon ?? "📁").font(.system(size: 40))
                    .frame(width: 76, height: 76)
            } else {
                HStack(spacing: -50) {
                    ForEach(Array(art.prefix(3).reversed().enumerated()), id: \.offset) { _, s in
                        StoryCover(story: s, cornerRadius: 9)
                            .frame(width: 76, height: 76)
                            .shadow(color: .black.opacity(0.5), radius: 8, x: -6, y: 6)
                    }
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 14)
        .frame(minHeight: height)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.07)))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(folder.name), \(folder.subtitle)")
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
                .foregroundStyle(favorite ? Theme.Night.moon : Theme.text)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!enabled ? 0.55 : configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: configuration.isPressed)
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
                    Label("Descarcă pentru offline", systemImage: "arrow.down.circle")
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
