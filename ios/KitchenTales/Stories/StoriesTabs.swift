import SwiftUI

/// Story launch arguments and the child mode destinations.
enum StoryTab: String, CaseIterable, Hashable {
    case home, favorites, library, add, profile
    case search
}

/// Only the listening tabs are mounted while child mode is active.
struct KidStoryTabs: View {
    @State private var tab: StoryTab = {
        switch LaunchOptions.tab.flatMap(StoryTab.init(rawValue:)) {
        case .library: return .library
        case .favorites: return .favorites
        case .search: return .search
        default: return .home
        }
    }()
    @State private var homePath = NavigationPath()
    @State private var libraryPath = NavigationPath()
    @Environment(StoryStore.self) private var store

    var body: some View {
        TabView(selection: $tab) {
            Tab("Povești", systemImage: "headphones", value: StoryTab.home) {
                StoriesHomeView(childLibrary: { tab = .library }, surprise: surprise, path: $homePath)
                    .miniPlayerInset()
            }
            Tab("Favorite", systemImage: "heart", value: StoryTab.favorites) {
                NavigationStack { FavoritesView().storyDestinations() }.miniPlayerInset()
            }
            Tab("Bibliotecă", systemImage: "books.vertical", value: StoryTab.library) {
                NavigationStack(path: $libraryPath) {
                    LibraryView(path: $libraryPath).storyDestinations()
                }
                .miniPlayerInset()
            }
            Tab("Caută", systemImage: "magnifyingglass", value: StoryTab.search, role: .search) {
                KidSearchView().miniPlayerInset()
            }
        }
        .appShell()
        .kidModeChrome()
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

/// Attach the playback sheet once so switching tabs never recreates it.
struct StoryPresentations: ViewModifier {
    @Environment(StoryStore.self) private var store
    func body(content: Content) -> some View {
        content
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

/// Kid mode's Caută: a big search box and the covers that match (every story while it is empty).
struct KidSearchView: View {
    @Environment(StoryStore.self) private var store
    @Environment(StoryPlayer.self) private var player
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var size
    @FocusState private var focused: Bool

    var body: some View {
        let found = query.trimmingCharacters(in: .whitespaces).isEmpty ? store.stories : store.search(query)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Caută")
                    .font(.ktLargeTitle)
                    .foregroundStyle(FamilyPalette.stories.ink)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(FamilyPalette.stories.muted)
                    TextField("Caută o poveste", text: $query, prompt: Text("Caută o poveste").foregroundStyle(FamilyPalette.stories.muted))
                        .font(.custom(AppFont.kidsSemibold, size: 18, relativeTo: .body)).foregroundStyle(FamilyPalette.stories.ink)
                        .focused($focused)
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Șterge căutarea")
                    }
                }
                .padding(.horizontal, 14).frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FamilyPalette.stories.surface))
                FamilyLoadNotice(state: store.storyState, subject: "poveștile", palette: .stories) { await store.refresh() }
                if found.isEmpty && store.storyState.canDisplay {
                    Text(query.trimmingCharacters(in: .whitespaces).isEmpty ? "Nu sunt povești disponibile acum." : "Nicio poveste găsită pentru „\(query)”.").font(.ktCallout).foregroundStyle(FamilyPalette.stories.muted)
                        .frame(maxWidth: .infinity).padding(.top, 30)
                }
                LazyVGrid(columns: FamilyLayout.columns(size), spacing: 18) {
                    ForEach(found) { s in
                        Button { Task { await player.play(s, queue: found, store: store); player.showsPlayer = true } } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                StoryCover(story: s, cornerRadius: 18).aspectRatio(1, contentMode: .fit)
                                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                                Text(s.title).font(.custom(AppFont.kidsSemibold, size: 16, relativeTo: .callout))
                                    .foregroundStyle(FamilyPalette.stories.ink).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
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
        .storyPaper()
    }
}

// MARK: Mini-player

extension View {
    /// The mini-player above the tab bar while a story is open (on both sides of the app).
    func miniPlayerInset() -> some View { modifier(MiniPlayerInset()) }

    /// The full-page player.
    func storyPlayerSheet() -> some View { modifier(PlayerSheet()) }
}

/// Keep the navigation stack mounted across changes of Dynamic Type. Exactly
/// one host owns the player, even if the size changes during playback.
enum MiniPlayerHost: Equatable {
    case accessory, inset

    static func resolve(size: DynamicTypeSize, supportsAccessory: Bool) -> Self {
        supportsAccessory && !size.isAccessibilitySize ? .accessory : .inset
    }

    static func current(size: DynamicTypeSize) -> Self {
        if #available(iOS 26.1, *) { return resolve(size: size, supportsAccessory: true) }
        return .inset
    }
}

private struct MiniPlayerInset: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(StoryPlayer.self) private var player

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if MiniPlayerHost.current(size: size) == .inset, player.current != nil {
                MiniPlayer()
                    .padding(.horizontal, 14)
                    .padding(.bottom, 6)
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: player.current?.id)
    }
}

private struct PlayerSheet: ViewModifier {
    @Environment(StoryPlayer.self) private var player

    func body(content: Content) -> some View {
        @Bindable var player = player
        content.sheet(isPresented: $player.showsPlayer) {
            PlayerView()
                .volumeCapNotice()
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
        }
    }
}

enum MiniPlayerLayout: Equatable {
    case compact, regular, stacked

    static func resolve(size: DynamicTypeSize, inline: Bool, typing: Bool, shortScreen: Bool) -> Self {
        if inline || typing || shortScreen { return .compact }
        if size.isAccessibilitySize { return .stacked }
        return size >= .xxLarge ? .compact : .regular
    }
}

struct MiniPlayer: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.familyKeyboardVisible) private var typing
    @Environment(StoryPlayer.self) private var player
    var inAccessory = false
    var inline = false

    #if DEBUG
    @Environment(\.colorScheme) private var scheme
    #endif

    /// A QA run reads the actual SwiftUI traits, not the requested launch arguments.
    private var openIdentifier: String {
        #if DEBUG
        if LaunchOptions.demoAppearance != nil {
            let category: String = switch size {
            case .large: "standard"
            case .accessibility3: "ax3"
            case .accessibility5: "ax5"
            default: "other"
            }
            return "mini.open.\(scheme == .dark ? "dark" : "light").\(category)"
        }
        #endif
        return "mini.open"
    }

    private var layout: MiniPlayerLayout {
        .resolve(size: size, inline: inline, typing: typing, shortScreen: height == .compact)
    }

    /// "Se deschide…", "Urmează: Punguța cu doi bani" when something waits in the queue, or the time left.
    static func subtitle(_ player: StoryPlayer, _ story: Story) -> String {
        if player.isLoading { return "Se deschide…" }
        if player.failure != nil { return "Nu se poate reda" }
        if player.storiesUntilStop == 0 { return "Se oprește după această poveste" }
        if player.duration > 0 { return "\(clockTime(player.remaining)) rămase" }
        if let next = player.queuedNext { return "Urmează: \(next.title)" }
        return StoryLibrary.folderOf(story)
    }

    var body: some View {
        if let story = player.current {
            if inAccessory {
                row(story)
                    .padding(.horizontal, 6)
            } else {
                card(story)
            }
        }
    }

    private func row(_ story: Story) -> some View {
        let flow = layout == .stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        return flow {
            open(story)
            controls
        }
        .buttonStyle(.plain)
        .foregroundStyle(FamilyPalette.stories.ink)
    }

    private func open(_ story: Story) -> some View {
        let compact = layout == .compact
        return Button { player.showsPlayer = true } label: {
            HStack(spacing: compact ? 6 : 8) {
                if !compact || size < .xxLarge {
                    StoryCover(story: story, cornerRadius: compact ? 6 : 9)
                        .frame(width: compact ? 30 : 40, height: compact ? 30 : 40)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(story.title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(layout == .stacked ? 2 : 1)
                    if layout == .regular {
                        Text(Self.subtitle(player, story))
                            .font(.ktCaption)
                            .foregroundStyle(FamilyPalette.stories.muted)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Deschide playerul, \(story.title)")
        .accessibilityValue(Self.subtitle(player, story))
        .accessibilityIdentifier(openIdentifier)
        .accessibilityActions {
            if compact {
                Button("Înapoi 15 secunde") { player.skip(-15) }
                Button("Închide playerul") { player.close() }
            }
        }
        .contextMenu {
            if compact {
                Button("Înapoi 15 secunde", systemImage: "gobackward.15") { player.skip(-15) }
                Button("Închide playerul", systemImage: "xmark") { player.close() }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 0) {
            Button {
                if player.failure != nil { player.showsPlayer = true } else { player.togglePlay() }
            } label: {
                Image(systemName: player.failure != nil ? "exclamationmark.circle" : player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .disabled(player.isLoading)
            .accessibilityLabel(player.failure != nil ? "Vezi eroarea de redare" : player.isPlaying ? "Pauză" : "Redă")
            .accessibilityIdentifier("mini.play")
            if layout != .compact {
                Button { player.skip(-15) } label: {
                    Image(systemName: "gobackward.15")
                        .font(.system(size: 20))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Înapoi 15 secunde")
                Button { player.close() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Închide playerul")
                .accessibilityIdentifier("mini.close")
            }
        }
        .fixedSize()
    }

    private func card(_ story: Story) -> some View {
        row(story)
            .padding(.horizontal, 12)
            .padding(.vertical, layout == .compact ? 2 : 6)
            .background(FamilyPalette.stories.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.sheet))
            .overlay(alignment: .bottom) {
                if player.duration > 0 {
                    ProgressView(value: min(1, max(0, player.position / player.duration)))
                        .tint(FamilyPalette.stories.accent)
                        .padding(.horizontal, 24)
                        .accessibilityHidden(true)
                }
            }
            .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
    }
}
