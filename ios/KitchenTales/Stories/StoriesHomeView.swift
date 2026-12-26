import SwiftUI

private enum StorySection: Hashable {
    case library, favorites
}

extension View {
    func storyDestinations() -> some View {
        navigationDestination(for: StoryFolder.self) { folder in
            FolderView(folderName: folder.name)
        }
        .storyDetailDestination()
    }
}

/// The Povești tab: tonight's stories as covers that fill the top of the page, then the library and
/// the rows of covers.
struct StoriesHomeView: View {
    var childLibrary: (() -> Void)? = nil
    var surprise: (() -> Void)? = nil
    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.leadMelts) private var melts
    @Binding var path: NavigationPath
    @State private var handledLaunch = false
    @State private var pageWidth: CGFloat = 0
    /// The page has moved up far enough for the bar to stand on paper instead of the cover.
    @State private var scrolled = false
    private let palette = FamilyPalette.stories

    var body: some View {
        let slides = StoryHomePlan.slides(store.stories, child: profile.settings.childName, currentID: player.current?.id)
        NavigationStack(path: $path) {
            page(slides, lead: showsLead(slides))
            .toolbar { bar(onPicture: showsLead(slides) && !scrolled && melts) }
            .storyDestinations()
            .navigationDestination(for: StorySection.self) { section in
                if !kid.active {
                    switch section {
                    case .library: LibraryView(path: $path)
                    case .favorites: FavoritesView()
                    }
                }
            }
        }
        .recipeZoomSpace()
        .tabBarForPages()
        .task {
            guard !kid.active, !handledLaunch, LaunchOptions.area == .stories else { return }
            handledLaunch = true
            switch LaunchOptions.tab.flatMap(StoryTab.init(rawValue:)) {
            case .library: path.append(StorySection.library)
            case .favorites: path.append(StorySection.favorites)
            default: break
            }
        }
    }

    @ToolbarContentBuilder private func bar(onPicture: Bool) -> some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if kid.active {
                AlbumButton()
            } else {
                AddStoryBarButton().leadBarButton(onPicture, palette: .stories)
                ProfileBarButton().leadBarButton(onPicture, palette: .stories)
            }
        }
    }

    /// Kid mode has its own bar above the page, so there the covers stay in a row under the title.
    private func showsLead(_ slides: [StoryHomePlan.Slide]) -> Bool {
        !slides.isEmpty && !kid.active && !size.isAccessibilitySize
    }

    private func page(_ slides: [StoryHomePlan.Slide], lead: Bool) -> some View {
        scroll(slides, lead: lead)
            .storyPaper()
            .refreshable { await store.refresh() }
            .leadBar(kid.active ? "Poveștile mele" : "Povești", lead: lead, scrolled: scrolled, accent: palette.accent)
    }

    private func scroll(_ slides: [StoryHomePlan.Slide], lead: Bool) -> some View {
        let edges: Edge.Set = lead ? .top : []
        let limit = LeadBarLimit.offset(height: StorySlideCard.leadHeight(pageWidth), melted: melts)
        return ScrollView {
            Group {
                if lead {
                    VStack(spacing: 0) {
                        deck(slides, lead: true).overlay(alignment: .top) { LeadBarShade(shown: !scrolled) }
                        rest(slides).familyPanel(.stories, melted: melts)
                    }
                } else {
                    VStack(alignment: .leading, spacing: FamilyLayout.section) {
                        if !slides.isEmpty { deck(slides, lead: false) }
                        rest(slides).padding(.horizontal, FamilyLayout.gutter)
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .tint(palette.accent)
        }
        .ignoresSafeArea(edges: edges)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y + $0.contentInsets.top > limit
        } action: { _, now in scrolled = now }
    }

    /// The story to go on with, tonight's and the newest, side by side.
    private func deck(_ slides: [StoryHomePlan.Slide], lead: Bool) -> some View {
        let queue = slides.map(\.story)
        return DishDeck(items: slides, pageWidth: pageWidth, ink: palette.ink, lead: lead) { slide, width in
            StorySlideCard(slide: slide, queue: queue, width: width, lead: lead)
        }
    }

    private func rest(_ slides: [StoryHomePlan.Slide]) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            FamilyLoadNotice(state: store.storyState, subject: "poveștile", palette: .stories) { await store.refresh() }
            shortcuts
            if store.stories.isEmpty {
                if store.storyState == .ready { emptyState }
            } else {
                tonight(onTop: Set(slides.map(\.story.id)))
            }
            if !kid.active {
                HStack(spacing: 16) {
                    AlbumButton()
                    Text("Insigne").font(.headline)
                }
                .foregroundStyle(palette.ink)
            }
        }
    }

    private func openLibrary() {
        if let childLibrary { childLibrary() } else { path.append(StorySection.library) }
    }

    @ViewBuilder private var shortcuts: some View {
        if kid.active {
            if let surprise {
                Button(action: surprise) { Label("Surpriză", systemImage: "sparkles") }
                    .buttonStyle(StoryActionStyle())
                    .disabled(store.stories.isEmpty)
            }
        } else {
            VStack(spacing: 0) {
                NavigationLink(value: StorySection.library) {
                    shortcut("books.vertical", "Bibliotecă", count(store.stories.count))
                }
                NotebookDivider(inset: size.isAccessibilitySize ? 0 : 60, palette: .stories)
                NavigationLink(value: StorySection.favorites) {
                    shortcut("heart", "Favorite", count(store.stories.filter(\.favorite).count))
                }
                NotebookDivider(inset: size.isAccessibilitySize ? 0 : 60, palette: .stories)
                Button { Bedtime.shared.open() } label: { bedtimeShortcut }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(palette.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
            .softShadow()
            .buttonStyle(PressableStyle())
        }
    }

    private var bedtimeShortcut: some View {
        let bedtime = Bedtime.shared.settings
        return shortcut("moon.stars", "Noapte bună", bedtime.enabled ? Self.subtitle(bedtime) : "Rutina de seară")
    }

    private func count(_ n: Int) -> String {
        n == 0 ? "Nicio poveste încă" : n.ro("poveste", "povești")
    }

    /// VoiceOver reads the name first and the line under it as its value.
    private func shortcut(_ icon: String, _ title: String, _ line: String) -> some View {
        FamilyShortcut(palette: .stories, icon: icon, title: title, subtitle: line)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityValue(line)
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
            NotebookGroup(title: "Dosare", palette: .stories) {
                ForEach(Array(folders.enumerated()), id: \.element.id) { i, folder in
                    if i > 0 { NotebookDivider(inset: 72, palette: .stories) }
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    private var emptyState: some View {
        EmptyStateView(symbol: "moon.stars", title: "Nicio poveste încă",
                       message: kid.active ? "Nu sunt povești disponibile acum." : "Cu + poți crea o poveste, o citești tu sau încarci un fișier audio.",
                       palette: .stories)
    }
}

/// The picture the family chose for a folder, or the plain folder symbol when there is none.
struct FolderGlyph: View {
    let icon: String?
    var size: CGFloat = 20

    var body: some View {
        if let icon {
            Text(icon).font(.system(size: size))
        } else {
            Image(systemName: "folder").font(.system(size: size)).foregroundStyle(FamilyPalette.stories.accent)
        }
    }
}

/// A folder as a grouped-list row: its first cover, the name and "23 de povești · 2 noi".
struct FolderRow: View {
    let folder: StoryFolder

    var body: some View {
        HStack(spacing: 16) {
            Group {
                if let first = folder.items.first(where: { $0.coverKey != nil }) ?? folder.items.first {
                    StoryCover(story: first, cornerRadius: 8, showsEmoji: false)
                } else {
                    FolderGlyph(icon: folder.icon, size: 20)
                }
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(CollectionCard.title(folder)).font(.ktBodyEmphasis).foregroundStyle(FamilyPalette.stories.ink)
                Text(folder.subtitle + CollectionCard.tags(folder)).font(.ktFootnote).foregroundStyle(FamilyPalette.stories.muted)
            }
            Spacer(minLength: 4)
            RowChevron(palette: .stories)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A story as one large cover with its name on it. A tap grows the cover into the story's page;
/// the round button starts it.
private struct StorySlideCard: View {
    let slide: StoryHomePlan.Slide
    let queue: [Story]
    let width: CGFloat
    /// The cover reaches the screen's edges, and the page's paper lies over its bottom.
    let lead: Bool
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.leadMelts) private var canMelt

    private var melts: Bool { lead && canMelt }
    private var isCurrent: Bool { player.current?.id == slide.story.id }
    private var playing: Bool { isCurrent && player.isPlaying }
    private var stacked: Bool { size.isAccessibilitySize }
    private var radius: CGFloat { lead ? 0 : Theme.Radius.sheet }
    private var height: CGFloat { lead ? Self.leadHeight(width) : width }
    private var foot: CGFloat { lead ? DishCard<EmptyView>.leadFoot : 16 }

    /// Covers are square: a little taller, so the buttons on top do not hide the picture.
    static func leadHeight(_ width: CGFloat) -> CGFloat { min((width * 1.2).rounded(), 520) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            StoryOpenLink(story: slide.story, queue: queue, place: "deck") { face }
                .buttonStyle(PressableStyle())
                .storyContextMenu(slide.story)
                .overlay(alignment: .bottomTrailing) {
                    if !stacked { playButton.padding(.horizontal, 16).padding(.bottom, foot) }
                }
            if stacked { playButton }
        }
        .frame(width: width)
    }

    private var face: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return words
            .padding([.horizontal, .top], 16)
            .padding(.bottom, foot)
            .padding(.trailing, stacked ? 0 : 68)
            .frame(width: width, alignment: .leading)
            .background { if melts { LeadMelt(paper: FamilyPalette.stories.paper) } }
            .frame(minHeight: height, alignment: .bottom)
            .background { picture }
            .clipShape(shape)
            .contentShape(shape)
            .zoomPicture(cornerRadius: radius)
            .softShadow(!melts)
            .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(slide.kicker).font(.footnote.bold())
                .foregroundStyle(melts ? FamilyPalette.stories.accent : FamilyPalette.coverGold)
            Text(slide.story.title).font(.ktTitle).lineLimit(stacked ? nil : 3)
            if isCurrent, player.duration > 0 {
                progress(min(1, max(0, player.position / player.duration)))
            } else if let part = slide.progress {
                progress(part)
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(melts ? FamilyPalette.stories.ink : .white)
    }

    private func progress(_ value: Double) -> some View {
        ProgressView(value: value).tint(melts ? FamilyPalette.stories.accent : FamilyPalette.coverGold).padding(.top, 4)
    }

    private var picture: some View {
        (melts ? FamilyPalette.stories.paper : FamilyPalette.stories.photoInk)
            .overlay { StoryCover(story: slide.story, cornerRadius: 0).padding(.bottom, melts ? 104 : 0) }
            .overlay {
                if melts {
                    EmptyView()
                } else if opaque || contrast == .increased || stacked {
                    FamilyPalette.stories.photoInk.opacity(0.88)
                } else {
                    shade
                    if lead { LeadShade() }
                }
            }
            .accessibilityHidden(true)
    }

    /// Dark only behind the words.
    private var shade: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0.36),
                               .init(color: .black.opacity(0.62), location: 0.66),
                               .init(color: .black.opacity(0.86), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }

    private var playButton: some View {
        Button {
            if isCurrent { player.togglePlay() }
            else {
                Task { await player.play(slide.story, queue: queue, store: store) }
                player.showsPlayer = true
            }
        } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(melts ? FamilyPalette.stories.onAccent : FamilyPalette.stories.photoInk)
                .frame(width: 56, height: 56)
                .background(melts ? FamilyPalette.stories.accent : FamilyPalette.coverGold, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel((playing ? "Pauză" : slide.action) + ", " + slide.story.title)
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
            VStack(alignment: .leading, spacing: 8) {
                FamilyHeading(title: title, palette: palette) {
                    if let openAll {
                        Button(action: openAll) {
                            Text("Toate").frame(minWidth: FamilyLayout.target, minHeight: FamilyLayout.target)
                        }
                        .accessibilityLabel("Deschide biblioteca")
                    }
                }
                ScrollView(.horizontal) {
                    // Not lazy: a lazy row takes its height from the first story, and a longer title
                    // then made its own cover smaller.
                    HStack(alignment: .top, spacing: FamilyLayout.gap) {
                        ForEach(stories) { story in
                            StoryOpenLink(story: story, queue: stories, place: title) {
                                tile(story)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .containerRelativeFrame(.horizontal) { [size] width, _ in
                                        FamilyLayout.tileWidth(in: width, size: size)
                                    }
                            }
                            .buttonStyle(PressableStyle())
                            .storyContextMenu(story)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned)
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
    }

    private func tile(_ story: Story) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.aspectRatio(1.2, contentMode: .fit)
                .overlay { StoryCover(story: story, cornerRadius: Theme.Radius.card) }
                .zoomPicture(cornerRadius: Theme.Radius.card)
                .padding(.bottom, 4)
                .overlay(alignment: .bottom) {
                    if let progress = StoryProgress.of(story) { StoryProgressLine(value: progress) }
                }
            PhotoCardWords(title: story.title, time: CoverTile.line(story, showsFolder: false), palette: palette,
                           lines: size >= .xxLarge ? nil : 2)
        }
        .photoCard(palette)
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
        HStack(spacing: 16) {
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
                FolderGlyph(icon: folder.icon, size: 40)
                    .frame(width: 76, height: 76)
            } else {
                HStack(spacing: -50) {
                    ForEach(Array(art.prefix(3).reversed().enumerated()), id: \.offset) { _, s in
                        StoryCover(story: s, cornerRadius: 8)
                            .frame(width: 76, height: 76)
                            .shadow(color: .black.opacity(0.5), radius: 8, x: -6, y: 6)
                    }
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 16)
        .frame(minHeight: height)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.07)))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                .foregroundStyle(favorite ? FamilyPalette.stories.accent : FamilyPalette.stories.ink)
                .frame(width: max(44, size), height: max(44, size))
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
            if kid?.active != true {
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
