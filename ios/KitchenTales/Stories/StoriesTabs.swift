import SwiftUI

/// The stories-side tabs from the concept: Acasă, Favorite, Bibliotecă, Adaugă, Profil.
enum StoryTab: String, CaseIterable, Hashable {
    case home, favorites, library, add, profile
    /// Kid mode, in place of Adaugă and Profil: a random story, and search.
    case surprise, search
}

struct StoriesTabs: View {
    @State private var tab: StoryTab = LaunchOptions.tab.flatMap(StoryTab.init(rawValue:)) ?? .home
    @Environment(StoryStore.self) private var store
    @Environment(KidMode.self) private var kid

    var body: some View {
        TabView(selection: $tab) {
            Tab("Acasă", systemImage: "circle", value: StoryTab.home) {
                StoriesHomeView(openLibrary: { tab = .library }).miniPlayerInset().toolbar(.hidden, for: .tabBar)
            }
            Tab("Favorite", systemImage: "circle", value: StoryTab.favorites) { FavoritesView().miniPlayerInset().toolbar(.hidden, for: .tabBar) }
            Tab("Bibliotecă", systemImage: "circle", value: StoryTab.library) { LibraryView().miniPlayerInset().toolbar(.hidden, for: .tabBar) }
            // In kid mode the child sees only listening: Surpriză and Caută instead of Adaugă and Profil.
            if kid.active {
                Tab("Caută", systemImage: "circle", value: StoryTab.search) { KidSearchView().miniPlayerInset().toolbar(.hidden, for: .tabBar) }
            } else {
                Tab("Adaugă", systemImage: "circle", value: StoryTab.add) {
                    AddStoryView(onAdded: { tab = .home }).miniPlayerInset().toolbar(.hidden, for: .tabBar)
                }
                Tab("Profil", systemImage: "circle", value: StoryTab.profile) { ProfileView(night: true).miniPlayerInset().toolbar(.hidden, for: .tabBar) }
            }
        }
        .appTabBar(tabItems, selection: $tab, night: true)
        .onChange(of: tab) { old, new in
            Haptics.select()
            // Surpriză is a button, not a page: a random story (not the last one) starts.
            if new == .surprise {
                tab = old
                surprise()
            }
        }
        .onChange(of: kid.active) {
            if kid.active, [.add, .profile].contains(tab) { tab = .home }
            if !kid.active, tab == .search { tab = .home }
        }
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
    private var tabItems: [KTTabItem<StoryTab>] {
        var items = [KTTabItem(value: StoryTab.home, label: "Acasă", glyph: .home),
                     KTTabItem(value: StoryTab.favorites, label: "Favorite", glyph: .favorites),
                     KTTabItem(value: StoryTab.library, label: "Bibliotecă", glyph: .library)]
        if kid.active {
            items += [KTTabItem(value: StoryTab.surprise, label: "Surpriză", glyph: .surprise),
                      KTTabItem(value: StoryTab.search, label: "Caută", glyph: .search)]
        } else {
            items += [KTTabItem(value: StoryTab.add, label: "Adaugă", glyph: .add),
                      KTTabItem(value: StoryTab.profile, label: "Profil", glyph: .profile)]
        }
        return items
    }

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
                    .font(.custom(AppFont.displaySemibold, size: 34, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.text)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.Night.muted)
                    TextField("", text: $query, prompt: Text("Caută o poveste").foregroundStyle(Theme.Night.muted))
                        .font(.custom(AppFont.kidsSemibold, size: 18, relativeTo: .body)).foregroundStyle(Theme.text)
                        .focused($focused)
                }
                .padding(.horizontal, 14).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.08)))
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
            .padding(.bottom, KTTabBarMetrics.height + 24)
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

private struct MiniPlayerInset: ViewModifier {
    @Environment(StoryPlayer.self) private var player

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if player.current != nil {
                MiniPlayer()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: player.current?.id)
        .tabBarRoom()
    }
}

private struct PlayerSheet: ViewModifier {
    @Environment(StoryPlayer.self) private var player

    func body(content: Content) -> some View {
        @Bindable var player = player
        // A full page, like the web; the page itself handles drag-down to close.
        content.fullScreenCover(isPresented: $player.showsPlayer) {
            PlayerView()
                .volumeCapNotice()
                .presentationBackground(.clear)
        }
    }
}

struct MiniPlayer: View {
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
            HStack(spacing: 12) {
                StoryCover(story: story, cornerRadius: 9)
                    .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(story.title)
                        .font(.custom(AppFont.bodySemibold, size: 15, relativeTo: .subheadline))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(Self.subtitle(player, story))
                        .font(.ktCaption)
                        .foregroundStyle(player.queuedNext != nil && !player.isLoading ? Theme.Night.moon : Theme.Night.muted)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Button { player.togglePlay(); Haptics.tap() } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel(player.isPlaying ? "Pauză" : "Redă")
                Button { player.skip(-15); Haptics.tap() } label: {
                    Image(systemName: "gobackward.15")
                        .font(.title3)
                        .frame(width: 40, height: 40)
                }
                .accessibilityLabel("Înapoi 15 secunde")
                // Stops the story and takes the mini player away (the place in the story is kept).
                Button { Haptics.tap(); withAnimation(.snappy) { player.close() } } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.text.opacity(0.75))
                        .frame(width: 34, height: 40)
                }
                .accessibilityLabel("Închide playerul")
            }
            .foregroundStyle(Theme.text)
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
            .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.12)))
            .shadow(color: .black.opacity(0.35), radius: 12, y: 4)
            .contentShape(Capsule())
            .onTapGesture { player.showsPlayer = true }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Deschide playerul") { player.showsPlayer = true }
            .environment(\.colorScheme, .dark)
        }
    }
}
