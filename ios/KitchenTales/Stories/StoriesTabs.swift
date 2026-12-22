import SwiftUI

/// The child's tabs in kid mode: only listening. (Outside kid mode the stories are one tab of
/// `MainTabs`.)
enum StoryTab: String, CaseIterable, Hashable {
    case home, favorites, library
    /// A random story, and search.
    case surprise, search
}

struct StoriesTabs: View {
    @State private var libraryFilter: LibraryView.Filter = .collections
    @State private var tab: StoryTab = .home
    @Environment(StoryStore.self) private var store

    var body: some View {
        TabView(selection: $tab) {
            Tab("Ascultă", systemImage: "headphones", value: StoryTab.home) {
                StoriesHomeView(openLibrary: { libraryFilter = $0; tab = .library }).miniPlayerInset()
            }
            Tab("Favorite", systemImage: "heart", value: StoryTab.favorites) { FavoritesView().miniPlayerInset() }
            Tab("Bibliotecă", systemImage: "books.vertical", value: StoryTab.library) { LibraryView(filter: $libraryFilter).miniPlayerInset() }
            // Surpriză is a button that starts a story.
            Tab("Surpriză", systemImage: "sparkles", value: StoryTab.surprise) { Color.clear }
            Tab("Caută", systemImage: "magnifyingglass", value: StoryTab.search, role: .search) {
                KidSearchView().miniPlayerInset()
            }
        }
        .appShell(tales: true)
        .onChange(of: tab) { old, new in
            // Not a page: a random story (not the last one) starts.
            if new == .surprise { tab = old == .surprise ? .home : old; surprise() }
        }
        .kidModeChrome()
        .kitchenToast()
        .modifier(StoriesUpkeep())
        .storyPlayerSheet()
    }
}

/// What the stories need whichever tab bar is on: fresh data, and a word when a download failed.
struct StoriesUpkeep: ViewModifier {
    @Environment(StoryStore.self) private var store

    private static let playerScreens = ["player", "mini-player", "story-move", "story-move-new", "story-text", "story-delete",
                                        "story-cover", "story-voice", "player-goodnight"]

    func body(content: Content) -> some View {
        content
            .alert("Descărcarea nu a mers", isPresented: Binding(get: { store.offline.lastError != nil },
                                                                  set: { if !$0 { store.offline.clearError() } })) {
                Button("OK") { store.offline.clearError() }
            } message: {
                Text(store.offline.lastError ?? "")
            }
            .task {
                await openPlayerForScreenshots()
                await store.refresh()
            }
    }

    private func openPlayerForScreenshots() async {
        guard let screen = LaunchOptions.screen, Self.playerScreens.contains(screen) else { return }
        let asked = screen == "story-text" ? store.story("d5") : nil
        guard let first = asked ?? store.stories.first else { return }
        await StoryPlayer.shared.play(first, queue: store.stories, store: store)
        StoryPlayer.shared.showsPlayer = screen != "mini-player"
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
                    .font(.ktSerif(.largeTitle))
                    .foregroundStyle(Theme.Tale.text)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.Night.muted)
                    TextField("", text: $query, prompt: Text("Caută o poveste").foregroundStyle(Theme.Night.muted))
                        .font(.custom(AppFont.kidsSemibold, size: 18, relativeTo: .body)).foregroundStyle(Theme.Tale.text)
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
                                    .foregroundStyle(Theme.Tale.text).lineLimit(2).multilineTextAlignment(.leading)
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
                .talesSide()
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
                    .font(.kt(.subheadline, .semibold))
                    .foregroundStyle(Theme.Tale.text)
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
                        .foregroundStyle(Theme.Tale.text.opacity(0.75))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Închide playerul")
            }
        }
        .foregroundStyle(Theme.Tale.text)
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
            .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
            .contentShape(Capsule())
            .onTapGesture { player.showsPlayer = true }
            .accessibilityElement(children: .contain)
            .accessibilityAction(named: "Deschide playerul") { player.showsPlayer = true }
    }
}
