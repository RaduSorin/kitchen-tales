import SwiftUI

/// The stories-side tabs: Ascultă, Bibliotecă and search. Favorite is a filter in Bibliotecă; in kid
/// mode, where the child has no filters, it stays a tab. Adaugă and Profil open as sheets
/// from the + and your initial at the top of Ascultă (the cases stay so `-tab add` / `-tab profile`
/// still work).
enum StoryTab: String, CaseIterable, Hashable {
    case home, favorites, library, add, profile
    /// Kid mode: a random story, and search.
    case surprise, search
}

struct StoriesTabs: View {
    @State private var libraryFilter: LibraryView.Filter = LaunchOptions.tab == "favorites" ? .favorites : .collections
    @State private var tab: StoryTab = LaunchOptions.tab.flatMap(StoryTab.init(rawValue:)) ?? .home
    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid
    @Environment(AreaModel.self) private var area

    var body: some View {
        @Bindable var area = area
        TabView(selection: $tab) {
            Tab("Ascultă", systemImage: "headphones", value: StoryTab.home) {
                StoriesHomeView(openLibrary: { libraryFilter = $0; tab = .library }).miniPlayerInset()
            }
            if kid.active {
                Tab("Favorite", systemImage: "heart", value: StoryTab.favorites) { FavoritesView().miniPlayerInset() }
            }
            Tab("Bibliotecă", systemImage: "books.vertical", value: StoryTab.library) { LibraryView(filter: $libraryFilter).miniPlayerInset() }
            // In kid mode the child sees only listening: Surpriză is a button that starts a story.
            if kid.active {
                Tab("Surpriză", systemImage: "sparkles", value: StoryTab.surprise) { Color.clear }
                Tab("Caută", systemImage: "magnifyingglass", value: StoryTab.search, role: .search) {
                    KidSearchView().miniPlayerInset()
                }
            } else {
                Tab("Caută", systemImage: "magnifyingglass", value: StoryTab.search, role: .search) {
                    StorySearchView().miniPlayerInset()
                }
            }
        }
        .appShell()
        .onChange(of: tab, initial: true) { old, new in
            switch new {
            // Surpriză is a button, not a page: a random story (not the last one) starts.
            case .surprise: tab = old == .surprise ? .home : old; surprise()
            // `-tab favorites` outside kid mode: Bibliotecă opens on the filter.
            case .favorites: if !kid.active { tab = .library }
            case .add: tab = .home; if !kid.active { area.addingStory = true }
            case .profile: tab = .home; if !kid.active { area.profileOpen = true }
            default: break
            }
        }
        .onChange(of: kid.active) {
            if kid.active { area.addingStory = false; area.profileOpen = false } else if [.favorites, .surprise].contains(tab) { tab = .home }
        }
        .sheet(isPresented: $area.addingStory) {
            AddStoryView(onAdded: { area.addingStory = false; tab = .home })
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $area.profileOpen) { ProfileView().presentationDragIndicator(.visible) }
        .kidModeChrome()
        .kitchenToast()
        .storyPlayerSheet()
        .alert("Descărcarea nu a mers", isPresented: Binding(get: { store.offline.lastError != nil },
                                                              set: { if !$0 { store.offline.clearError() } })) {
            Button("OK") { store.offline.clearError() }
        } message: {
            Text(store.offline.lastError ?? "")
        }
        .task {
            if let first = (LaunchOptions.screen == "story-text" ? store.story("d5") : nil) ?? store.stories.first, ["player", "mini-player", "story-move", "story-move-new", "story-text", "story-delete", "story-cover", "story-voice", "player-goodnight"].contains(LaunchOptions.screen) {
                await StoryPlayer.shared.play(first, queue: store.stories, store: store)
                StoryPlayer.shared.showsPlayer = LaunchOptions.screen != "mini-player"
            }
            await store.refresh()
        }
    }
}

extension StoriesTabs {
    private func surprise() {
        let all = store.stories
        let pool = all.count > 1 ? all.filter { $0.id != PlaybackMemory.lastStoryId } : all
        guard let pick = pool.randomElement() else { return }
        Haptics.success()
        Task {
            await StoryPlayer.shared.play(pick, queue: [pick], store: store)
            StoryPlayer.shared.showsPlayer = true
        }
    }
}

/// Kid mode's Caută: a big search box and the covers that match (every story while it is empty).
struct KidSearchView: View {
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @State private var query = ""
    @FocusState private var focused: Bool

    var body: some View {
        let found = query.trimmingCharacters(in: .whitespaces).isEmpty ? store.stories : store.search(query)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Caută")
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.Night.muted)
                    TextField("", text: $query, prompt: Text("Caută o poveste").foregroundStyle(Theme.Night.muted))
                        .font(.custom(AppFont.kidsSemibold, size: 18, relativeTo: .body)).foregroundStyle(Theme.text)
                        .focused($focused)
                }
                .padding(.horizontal, 14).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.ink.opacity(0.08)))
                if found.isEmpty {
                    Text("Nicio poveste găsită pentru „\(query)”.").font(.ktCallout).foregroundStyle(Theme.Night.muted)
                        .frame(maxWidth: .infinity).padding(.top, 30)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                    ForEach(found) { s in
                        Button { Task { await player.play(s, queue: found, store: store); player.showsPlayer = true } } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                StoryCover(story: s, cornerRadius: 18).aspectRatio(1, contentMode: .fit)
                                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                                Text(s.title).font(.custom(AppFont.kidsSemibold, size: 16, relativeTo: .callout))
                                    .foregroundStyle(Theme.text).lineLimit(2).multilineTextAlignment(.leading)
                            }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .ktNightBackground()
    }
}

// MARK: Mini-player

extension View {
    /// The mini-player above the tab bar while a story is open (on both sides of the app).
    func miniPlayerInset() -> some View { modifier(MiniPlayerInset()) }

    /// The full-page player.
    func storyPlayerSheet() -> some View { modifier(PlayerSheet()) }
}

/// Before iOS 26.1 the mini player sits above the tab bar inside each tab; from 26.1 the tab view's
/// bottom accessory shows it instead (see `appShell()`).
private struct MiniPlayerInset: ViewModifier {
    @Environment(StoryPlayer.self) private var player

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content
        } else {
            content.safeAreaInset(edge: .bottom, spacing: 0) {
                if player.current != nil {
                    MiniPlayer()
                        .padding(.horizontal, 14)
                        .padding(.bottom, 6)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: player.current?.id)
        }
    }
}

private struct PlayerSheet: ViewModifier {
    @Environment(StoryPlayer.self) private var player

    func body(content: Content) -> some View {
        @Bindable var player = player
        // A system sheet with its handle, dragged down to close like Music's player.
        content.sheet(isPresented: $player.showsPlayer) {
            PlayerView()
                .volumeCapNotice()
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
        }
    }
}

struct MiniPlayer: View {
    /// Inside the tab view's bottom accessory: the system draws the glass, so no card of its own.
    var inAccessory = false
    /// The accessory sits beside a shrunk tab bar: only the cover, the title and play.
    var compact = false
    @Environment(StoryPlayer.self) private var player

    /// "Se deschide…", "Urmează: Punguța cu doi bani" when something waits in the queue, or the time left.
    static func subtitle(_ player: StoryPlayer, _ story: Story) -> String {
        if player.isLoading { return "Se deschide…" }
        if let next = player.queuedNext { return "Urmează: \(next.title)" }
        if player.duration > 0 { return "\(clockTime(player.remaining)) rămase" }
        return StoryLibrary.folderOf(story)
    }

    var body: some View {
        if let story = player.current {
            if inAccessory {
                row(story)
                    // The accessory has the tab bar's fixed height: bigger text would be cut.
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
                    .onTapGesture { player.showsPlayer = true }
                    .accessibilityElement(children: .contain)
                    .accessibilityAction(named: "Deschide playerul") { player.showsPlayer = true }
            } else {
                card(story)
            }
        }
    }

    private func row(_ story: Story) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            StoryCover(story: story, cornerRadius: compact ? 6 : 9)
                .frame(width: compact ? 30 : 40, height: compact ? 30 : 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(story.title)
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                if !compact {
                    Text(Self.subtitle(player, story))
                        .font(.ktCaption)
                        .foregroundStyle(player.queuedNext != nil && !player.isLoading ? Theme.Night.moon : Theme.Night.muted)
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Button { player.togglePlay() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(player.isPlaying ? "Pauză" : "Redă")
            if !compact {
                Button { player.skip(-15) } label: {
                    Image(systemName: "gobackward.15")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Înapoi 15 secunde")
                // Stops the story and takes the mini player away (the place in the story is kept).
                Button { withAnimation(.snappy) { player.close() } } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.text.opacity(0.75))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Închide playerul")
            }
        }
        .foregroundStyle(Theme.text)
    }

    private func card(_ story: Story) -> some View {
        row(story)
            .padding(.leading, 8)
            .padding(.trailing, 8)
            .frame(height: 56)
            .background {
                ZStack(alignment: .bottomLeading) {
                    Capsule(style: .continuous).fill(.ultraThinMaterial)
                    Capsule(style: .continuous)
                        .fill(Color(hex: CoverScene.of(story).top).opacity(0.18))
                    if player.duration > 0 {
                        let done: Double = min(1, player.position / player.duration)
                        GeometryReader { geo in
                            Capsule().fill(Theme.Night.moon)
                                .frame(width: geo.size.width * CGFloat(done), height: 2)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 1)
                    }
                }
            }
            .overlay(Capsule(style: .continuous).strokeBorder(Theme.ink.opacity(0.12)))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
            .contentShape(Capsule())
            .onTapGesture { player.showsPlayer = true }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Deschide playerul") { player.showsPlayer = true }
            .environment(\.colorScheme, .dark)
    }
}
