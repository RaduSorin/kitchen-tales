import SwiftUI

/// Persisted area and legacy launch arguments.
enum AppArea: String, CaseIterable, Hashable {
    case recipes, stories
    var label: String { self == .recipes ? "Rețete" : "Povești" }
}

/// Older deep links and UI tests still address these destinations.
enum AppTab: String, CaseIterable, Hashable {
    case home, week, recipes, list, search, profile
}

/// Signed in: the side last used (remembered on the phone), with the stories library and the
/// player shared by both sides, so a story keeps playing while you look at a recipe.
struct RootView: View {
    @Environment(AuthModel.self) private var auth

    var body: some View {
        SignedInRoot(auth: auth)
    }
}

private struct SignedInRoot: View {
    @AppStorage("area") private var savedArea: AppArea = .recipes
    @State private var stories: StoryStore
    @State private var recipes: RecipeStore
    @State private var profile: ProfileStore
    @State private var badges: BadgeStore
    @State private var kid = KidMode()
    @State private var kitchen = KitchenModel()
    @State private var area = AreaModel()
    private let commands = AppCommands.shared
    @Bindable private var bedtime = Bedtime.shared
    @Environment(\.scenePhase) private var scenePhase

    init(auth: AuthModel) {
        _stories = State(initialValue: StoryStore(auth: auth))
        _recipes = State(initialValue: RecipeStore(auth: auth))
        _profile = State(initialValue: ProfileStore(auth: auth))
        _badges = State(initialValue: BadgeStore(auth: auth))
    }

    // One short chain per concern: Xcode 26.3 gives up on type-checking them as one expression.
    var body: some View {
        systemLinks
        // Recipes the Share card left importing in the background.
        .task { await collectShared() }
        .onChange(of: scenePhase) {
            if scenePhase == .active { Task { await collectShared() } } else { bedtime.dim(false) }
        }
        // "Ora de culcare": from the reminder, a Shortcut or Profil.
        .fullScreenCover(isPresented: $bedtime.showsNight) {
            // Attached outside the .environment(...) chain above, so it gets the stores itself.
            BedtimeNightView()
                .environment(stories).environment(recipes).environment(profile).environment(badges)
                .environment(kid).environment(kitchen).environment(StoryPlayer.shared).environment(area)
        }
        .task {
            if LaunchOptions.screen == "bedtime-night" { area.current = .stories; bedtime.open() }
            await bedtime.schedule()
        }
    }

    private var shell: some View {
        Group {
            if kid.active {
                KidStoryTabs()
                    .environment(\.colorScheme, .dark)
            } else {
                FamilyTabs()
            }
        }
        .modifier(StoryPresentations())
        .kitchenToast()
        .overlay { BadgeCelebration() }
        .environment(stories)
        .environment(recipes)
        .environment(profile)
        .environment(badges)
        .environment(kid)
        .environment(kitchen)
        .environment(StoryPlayer.shared)
        .environment(area)
    }

    private var areaRules: some View {
        shell
        .onAppear {
            if area.current != savedArea { area.current = savedArea }
        }
        .onChange(of: area.current) {
            if kid.active, area.current != .stories { area.current = .stories; return }
            savedArea = area.current
        }
        .onChange(of: kid.active, initial: true) {
            kidModeChanged()
        }
        .onChange(of: area.selection) { Haptics.select() }
        .task { await badges.start() }
        .onAppear { Bedtime.shared.restoreBrightnessIfLeftDim() }
    }

    private var systemLinks: some View {
        areaRules
        // Siri, Shortcuts and Spotlight.
        .onAppear { commands.recipes = recipes; commands.stories = stories }
        // The widgets' copy of tonight's stories, the plan and the list.
        .modifier(WidgetSyncing(recipes: recipes, stories: stories))
        .onChange(of: commands.pending, initial: true) { Task { await runCommand() } }
        .task(id: stories.allStories.count &+ recipes.recipes.count &* 7919) {
            guard LaunchOptions.demoAccount == nil else { return }
            await SpotlightIndex.update(stories: stories.allStories, recipes: recipes.recipes)
        }
        .onDisappear { Task { await SpotlightIndex.clear() } }
    }

    private func kidModeChanged() {
        if kid.active {
            area.profileOpen = false
            area.addingStory = false
            stories.kidFolders = profile.settings.kidFolders
            area.current = .stories
        } else {
            stories.kidFolders = []
        }
        StoryPlayer.shared.useLibrary(stories)
    }

    private func collectShared() async {
        guard LaunchOptions.demoAccount == nil, !PendingImports().load().isEmpty, let share = ShareKitchen.open() else { return }
        let titles = await share.collectPending()
        guard !titles.isEmpty else { return }
        trackBadge(.fromShare)
        await recipes.refresh()
        kitchen.say(titles.count == 1 ? "Am salvat „\(titles[0])”" : "Am salvat \(titles.count) rețete trimise cu Share")
    }

    /// Carries out what Siri, a Shortcut or a Spotlight result asked for.
    private func runCommand() async {
        guard let command = commands.pending else { return }
        commands.pending = nil
        switch command {
        case .openStories:
            guard !kid.active else { return }
            area.selection = .stories
            area.storyPath = NavigationPath()
        case .playStory(let id):
            area.current = .stories
            if stories.allStories.isEmpty { await stories.refresh() }
            let pool = stories.stories
            guard let story = ShortcutText.storyToPlay(id, last: PlaybackMemory.lastStoryId, stories: pool) else { return }
            let folder = StoryLibrary.folderOf(story)
            let queue = pool.filter { StoryLibrary.folderOf($0) == folder }
            StoryPlayer.shared.showsPlayer = true
            await StoryPlayer.shared.play(story, queue: queue, store: stories)
        case .openRecipe(let id):
            guard !kid.active else { return }
            area.selection = .recipes
            kitchen.recipePath = NavigationPath([RecipeRoute.recipe(id)])
        case .bedtime:
            area.current = .stories
            await area.openNight()
        case .openList, .openWeek:
            guard !kid.active else { return }
            area.selection = .home
            kitchen.homePath = NavigationPath([command == .openList ? RecipeRoute.list : RecipeRoute.week])
        }
    }
}

/// Each destination keeps its own NavigationStack. Opening a list never
/// changes the selected tab to a value that the TabView cannot represent.
enum FamilyTab: Hashable, CaseIterable {
    case home, recipes, stories, search

    static func initial(area: AppArea, tab: AppTab?) -> Self {
        if tab == .search { return .search }
        if area == .stories { return .stories }
        return tab == .recipes ? .recipes : .home
    }
}

@MainActor @Observable
final class AreaModel {
    var selection = FamilyTab.initial(area: LaunchOptions.area ?? .recipes, tab: AreaModel.launchTab) {
        didSet {
            if selection != .search { section = selection == .stories ? .stories : .recipes }
        }
    }
    /// The side of the app. Caută belongs to the side it was opened from.
    private var section = LaunchOptions.area ?? .recipes
    var current: AppArea {
        get { section }
        set {
            if section != newValue { selection = newValue == .stories ? .stories : .home }
        }
    }
    private static var launchTab: AppTab? {
        if ["search", "search-results"].contains(LaunchOptions.screen) { return .search }
        return LaunchOptions.tab.flatMap(AppTab.init(rawValue:))
    }
    var storyPath = NavigationPath()
    var profileOpen = LaunchOptions.tab == "profile"
    var addingStory = LaunchOptions.area == .stories && LaunchOptions.tab == "add"

    /// The night screen opens from the root, which cannot present over the open Profil sheet.
    func openNight() async {
        if profileOpen {
            profileOpen = false
            try? await Task.sleep(for: .milliseconds(600))
        }
        Bedtime.shared.open()
    }
}

private struct FamilyTabs: View {
    @Environment(KitchenModel.self) private var kitchen
    @Environment(RecipeStore.self) private var store
    @Environment(AreaModel.self) private var area

    var body: some View {
        @Bindable var kitchen = kitchen
        @Bindable var area = area
        TabView(selection: $area.selection) {
            Tab("Azi", systemImage: "sun.max", value: FamilyTab.home) {
                RecipesHomeView().miniPlayerInset()
            }
            Tab("Rețete", systemImage: "book", value: FamilyTab.recipes) {
                RecipesTabRoot().miniPlayerInset()
            }
            Tab("Povești", systemImage: "headphones", value: FamilyTab.stories) {
                StoriesHomeView(path: $area.storyPath).miniPlayerInset()
            }
            // iOS 26 shows this one as a round button of its own, to the right of the tab bar.
            Tab("Caută", systemImage: "magnifyingglass", value: FamilyTab.search, role: .search) {
                SearchTabRoot().miniPlayerInset(bottomSearch: true)
            }
        }
        .appShell()
        .modifier(SearchTabTyping())
        .sheet(isPresented: $area.profileOpen) {
            ProfileView(night: area.current == .stories).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $area.addingStory) {
            AddStoryView(onAdded: { area.addingStory = false })
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $kitchen.cooking) { session in
            CookModeView(session: session).environment(store)
        }
        .task { await store.refresh() }
    }
}

/// A tap on Caută goes straight to typing.
private struct SearchTabTyping: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.tabViewSearchActivation(.searchTabSelection)
        } else {
            content
        }
    }
}

struct PlaceholderScreen: View {
    let title: String
    let symbol: String
    let message: String

    var body: some View {
        NavigationStack {
            EmptyStateView(symbol: symbol, title: "În curând", message: message)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ktKitchenBackground()
                .navigationTitle(title)
        }
    }
}

enum AppInfo {
    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
