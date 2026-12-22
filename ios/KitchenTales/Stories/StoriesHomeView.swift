import SwiftUI

/// Acasă on the stories side, style B "Caiet de familie" by night: "Cartea de seară ⌄" in the
/// italic serif (the side menu), today in handwriting, "Ora de culcare" in the evening, the story to
/// continue (or the day's) on a card with a line from it, then the other started ones, the queue, the
/// newest, the first folders as a grouped list and today's dish from the kitchen.
struct StoriesHomeView: View {
    let openLibrary: (LibraryView.Filter) -> Void
    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @Environment(ProfileStore.self) private var profile
    @State private var scrolled = false
    @State private var parallax = NightParallax()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    if store.stories.isEmpty {
                        emptyState
                    } else {
                        if !kid.active { BedtimeCard() }
                        let slides = StoryHomePlan.slides(store.stories, child: profile.settings.childName)
                        if let first = slides.first {
                            ContinueCard(slide: first, queue: slides.map(\.story))
                        }
                        sections(onTop: Set(slides.prefix(1).map(\.story.id)))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 60 } action: { _, now in scrolled = now }
            .onScrollGeometryChange(for: CGFloat.self) { Self.parallaxOffset($0) } action: { _, now in parallax.offset = now }
            .scrollIndicators(.hidden)
            .ktNightBackground()
            .environment(parallax)
            .refreshable { await store.refresh() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    AreaSwitchTitle(title: "Cartea de seară", italic: true, large: false)
                        .opacity(scrolled ? 1 : 0)
                        .allowsHitTesting(scrolled)
                        .accessibilityHidden(!scrolled)
                }
                ToolbarItem(placement: .topBarTrailing) { AlbumButton() }
                ToolbarItem(placement: .topBarTrailing) { AddStoryButton() }
                ToolbarItem(placement: .topBarTrailing) { ProfileButton() }
            }
            .navigationDestination(for: StoryFolder.self) { FolderView(folderName: $0.name) }
            .storyDetailDestination()
        }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            AreaSwitchTitle(title: "Cartea de seară", italic: true)
            Text(NotebookDate.today())
                .font(.ktHand)
                .foregroundStyle(Theme.Night.muted)
        }
    }

    /// The scroll offset the forest follows, in whole points and capped, so scrolling past the
    /// first screen stops updating the background.
    static func parallaxOffset(_ geometry: ScrollGeometry) -> CGFloat {
        min(max((geometry.contentOffset.y + geometry.contentInsets.top).rounded(), 0), 320)
    }

    // MARK: Sections

    @ViewBuilder private func sections(onTop: Set<String>) -> some View {
        let started = StoryProgress.started(store.stories).filter { !onTop.contains($0.id) }
        let shown = onTop.union(started.map(\.id))
        StoryCoverRow(title: "Începute", stories: started, openAll: { openLibrary(.started) })
        QueueTonightCard()
        if kid.active {
            StoryCoverRow(title: "Pentru azi", stories: StoryHomePlan.tonight(store.stories).filter { !shown.contains($0.id) }, openAll: nil)
        }
        StoryCoverRow(title: "Noi", stories: store.recent.filter { !shown.contains($0.id) }, openAll: { openLibrary(.all) })
        collections
        if !kid.active { FromTheKitchen() }
    }

    /// The first folders; the rest are one tap away in Bibliotecă.
    @ViewBuilder private var collections: some View {
        let all = store.folders.filter { !$0.items.isEmpty }
        let folders = Array(all.prefix(all.count > 5 ? 4 : 5))
        if !folders.isEmpty {
            NotebookGroup(title: "Foldere") {
                ForEach(Array(folders.enumerated()), id: \.element.id) { i, folder in
                    if i > 0 { NotebookDivider(inset: 68) }
                    NavigationLink(value: folder) { FolderRow(folder: folder) }
                        .buttonStyle(.plain)
                }
                if folders.count < all.count {
                    NotebookDivider(inset: 16)
                    Button { openLibrary(.collections) } label: {
                        HStack {
                            Text("Toate folderele").font(.ktBodyEmphasis).foregroundStyle(Theme.Night.moon)
                            Spacer()
                            RowChevron()
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 50)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 100)
            switch store.phase {
            case .loading, .idle:
                ProgressView().tint(Theme.Night.moon)
                Text("Se încarcă poveștile…").font(.ktCallout).foregroundStyle(Theme.Night.muted)
            case .failed(let message):
                EmptyStateView(symbol: "wifi.exclamationmark", title: "Nu am putut încărca", message: message)
                Button("Încearcă din nou") { Task { await store.refresh() } }.buttonStyle(.ktPrimary)
            case .loaded:
                EmptyStateView(symbol: "moon.stars", title: "Nicio poveste încă",
                               message: "Cu + poți crea o poveste, o înregistrezi cu vocea ta sau încarci un fișier audio.")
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
                Text(folder.subtitle + CollectionCard.tags(folder)).font(.ktFootnote).foregroundStyle(Theme.Night.muted).lineLimit(1)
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

/// The story to continue (or tonight's), on a night card with a gold edge: the kicker, the
/// cover, the title and a line from the story in the italic serif, the progress, then Ascultă /
/// Continuă, the heart and the length in handwriting.
private struct ContinueCard: View {
    let slide: StoryHomePlan.Slide
    let queue: [Story]
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let story = slide.story
        let isCurrent = player.current?.id == story.id
        let playing = isCurrent && player.isPlaying
        VStack(alignment: .leading, spacing: 14) {
            Text(slide.kicker.uppercased(with: Locale(identifier: "ro")))
                .font(.ktLabel).tracking(1.2)
                .foregroundStyle(Theme.Night.moon)
                .lineLimit(1)
            StoryOpenLink(story: story, queue: queue) {
                HStack(alignment: .top, spacing: 14) {
                    StoryCover(story: story, cornerRadius: 6)
                        .frame(width: 88, height: 110)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(story.title)
                            .font(.ktTitle2)
                            .foregroundStyle(Theme.text)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        if let quote = StoryQuote.opening(story) {
                            Text(quote)
                                .font(.system(.callout, design: .serif).italic())
                                .foregroundStyle(Theme.Night.muted)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .storyContextMenu(story)
            if let p = slide.progress {
                ProgressView(value: p).tint(Theme.Night.moon)
            }
            // With the largest text the button gets a row of its own, so its word stays whole.
            let actions = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            actions {
                Button {
                    if isCurrent { player.togglePlay() } else {
                        Task { await player.play(story, queue: queue, store: store) }
                        player.showsPlayer = true
                    }
                } label: {
                    Label(playing ? "Pauză" : slide.action, systemImage: playing ? "pause.fill" : "play.fill")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.ktPrimary)
                .accessibilityLabel(StoryPlayWord.label(playing ? "Pauză" : slide.action, story))
                FavoriteButton(story: story)
                Spacer(minLength: 0)
                if let minutes = story.minutesLabel {
                    Text(minutes).font(.ktHand).foregroundStyle(Theme.Night.moon)
                }
            }
        }
        .padding(18)
        .background(Theme.Night.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 16, style: .continuous)
                .fill(Theme.Night.moon)
                .frame(width: 4)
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

    static func slides(_ stories: [Story], child: String) -> [Slide] {
        var out: [Slide] = []
        func add(_ s: Slide?) { if let s, !out.contains(where: { $0.id == s.id }) { out.append(s) } }
        let forChild = child.isEmpty ? "" : " pentru \(child)"
        if let c = continuing(stories) {
            let pos = PlaybackMemory.position(c.id)
            let kicker: String
            if let d = c.durationSec, d > 0 { kicker = "Continuă · mai sunt " + minutes(max(0, d - pos)) }
            else { kicker = "Continuă · de la " + clockTime(pos) }
            add(Slide(story: c, kicker: kicker, action: "Continuă", progress: c.durationSec.map { min(1, pos / $0) }))
        }
        let night = tonight(stories)
        if let first = night.first {
            add(Slide(story: first, kicker: "Povestea zilei" + forChild, action: "Ascultă"))
        }
        if let newest = stories.first { add(Slide(story: newest, kicker: "Adăugată recent", action: "Ascultă")) }
        for s in night where out.count < 3 {
            add(Slide(story: s, kicker: "Tot pentru azi", action: "Ascultă"))
        }
        return out
    }
}

/// A section of covers: the title with "Toate", then a row of 132-point covers with the length,
/// "Nou" and a gold progress line, the folder (or what is left) under the title. A tap opens the
/// story's page.
struct StoryCoverRow: View {
    let title: String
    let stories: [Story]
    var openAll: (() -> Void)?
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        if !stories.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title).font(.ktTitle3).foregroundStyle(Theme.text)
                    Spacer()
                    if let openAll {
                        Button("Toate", action: openAll)
                            .font(.system(.subheadline, weight: .semibold))
                            .foregroundStyle(Theme.Night.moon)
                    }
                }
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(stories) { story in
                            StoryOpenLink(story: story, queue: stories) {
                                CoverTile(story: story, width: 132)
                            }
                            .buttonStyle(PressableStyle())
                            .coverPlayButton(story, queue: stories)
                            .storyContextMenu(story)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -20)
            }
        }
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

/// "Din bucătărie": today's dishes, when some are planned; a tap opens the recipe itself.
private struct FromTheKitchen: View {
    @Environment(RecipeStore.self) private var recipes
    @Environment(KitchenModel.self) private var kitchen
    @Environment(AreaModel.self) private var area

    var body: some View {
        let today = recipes.entries(on: Date()).filter { !$0.leftovers }.compactMap { recipes.recipe($0.recipeId) }
        if !today.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Din bucătărie").font(.ktTitle3).foregroundStyle(Theme.text)
                    Spacer()
                    Button("Săptămâna") { go(.week) }
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.Night.moon)
                }
                ForEach(Array(today.prefix(2).enumerated()), id: \.offset) { _, r in peek(r, label: "Azi în meniu") }
            }
        }
    }

    private func go(_ tab: AppTab) {
        kitchen.tab = tab
        area.current = .recipes
    }

    private func peek(_ r: Recipe, label: String) -> some View {
        Button { kitchen.openRecipe = r.id; go(.recipes) } label: {
            HStack(spacing: 12) {
                RecipePhoto(recipe: r, cornerRadius: 14).frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).font(.system(.caption)).foregroundStyle(Theme.Night.muted)
                    Text(r.title).font(.system(.headline, design: .serif)).foregroundStyle(Theme.text).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.Night.muted)
            }
            .padding(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 12))
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.Night.surface))
        }
        .buttonStyle(PressableStyle())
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
    /// The heart itself; the area to touch is always 44 points.
    var symbol: CGFloat = 24
    @Environment(StoryStore.self) private var store

    var body: some View {
        let favorite = store.story(story.id)?.favorite ?? story.favorite
        Button {
            Task { await store.toggleFavorite(story.id) }
        } label: {
            Image(systemName: favorite ? "heart.fill" : "heart")
                .font(.system(size: symbol, weight: .medium))
                .foregroundStyle(favorite ? Theme.Night.moon : Theme.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: favorite)
        .accessibilityLabel(favorite ? "Scoate din favorite" : "Adaugă la favorite")
    }
}

/// What a play button says to VoiceOver: the word on it and which story it plays.
enum StoryPlayWord {
    static func label(_ word: String, _ story: Story) -> String { "\(word) „\(story.title)”" }

    static func word(_ story: Story, playing: Bool) -> String {
        if playing { return "Pauză" }
        return StoryProgress.of(story) == nil ? "Ascultă" : "Continuă"
    }
}

extension View {
    /// The small play button in the bottom left corner of a square cover as wide as this view: one
    /// tap plays, while the cover opens the story's page. Not in kid mode, where the cover plays.
    func coverPlayButton(_ story: Story, queue: [Story]) -> some View {
        modifier(CoverPlayOverlay(story: story, queue: queue))
    }
}

private struct CoverPlayOverlay: ViewModifier {
    let story: Story
    let queue: [Story]
    @Environment(KidMode.self) private var kid

    func body(content: Content) -> some View {
        content.overlay {
            if !kid.active {
                GeometryReader { geo in
                    CoverPlayButton(story: story, queue: queue)
                        .position(x: 24, y: geo.size.width - 24)
                }
            }
        }
    }
}

/// A 30-point round play button (44 points to touch).
struct CoverPlayButton: View {
    let story: Story
    let queue: [Story]
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player

    var body: some View {
        let isCurrent = player.current?.id == story.id
        let playing = isCurrent && player.isPlaying
        Button {
            if isCurrent { player.togglePlay() } else { Task { await player.play(story, queue: queue, store: store) } }
        } label: {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Theme.Night.ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(.white.opacity(0.94)))
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(StoryPlayWord.label(StoryPlayWord.word(story, playing: playing), story))
    }
}

/// "Ora de culcare" in the evening, when the family uses it: starts the night screen.
private struct BedtimeCard: View {
    var body: some View {
        let bedtime = Bedtime.shared
        if bedtime.settings.enabled, StoryHomePlan.evening {
            HStack(spacing: 12) {
                Image(systemName: "moon.stars.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.Night.moon)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Ora de culcare").font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                    Text("la " + Bedtime.timeLabel(bedtime.settings)).font(.ktFootnote).foregroundStyle(Theme.Night.muted)
                }
                Spacer(minLength: 4)
                Button("Începe") { bedtime.open() }
                    .buttonStyle(.ktSecondary)
                    .accessibilityLabel("Începe ora de culcare")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.Night.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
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
                Label(favorite ? "Scoate din favorite" : "Adaugă la favorite", systemImage: favorite ? "heart.slash" : "heart")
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
