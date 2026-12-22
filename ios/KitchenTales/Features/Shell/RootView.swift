import SwiftUI

/// The two halves of the app. Acasă on each side has the Rețete / Povești switch, like the web;
/// each half has its own tab bar.
enum AppArea: String, CaseIterable, Hashable {
    case recipes, stories
    var label: String { self == .recipes ? "Rețete" : "Povești" }
}

/// The recipes-side tabs: Acasă, Săptămâna, Rețete, Listă and the search tab. Profil is not a tab
/// any more: it opens from your initial at the top of Acasă (kept here so `-tab profile` still works).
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

    var body: some View {
        ZStack {
            switch area.current {
            case .recipes: RecipesTabs().transition(.opacity)
            case .stories: StoriesTabs().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: area.current)
        // "Revista": both sides are a light page. Kid mode keeps the calm night forest.
        .preferredColorScheme(kid.active ? .dark : .light)
        .overlay { BadgeCelebration() }
        .environment(stories)
        .environment(recipes)
        .environment(profile)
        .environment(badges)
        .environment(kid)
        .environment(kitchen)
        .environment(StoryPlayer.shared)
        .environment(area)
        .onAppear {
            area.current = LaunchOptions.area ?? savedArea
            // Kid mode stays on after the app is closed: the child is back on the stories side.
            if kid.active {
                stories.kidFolders = profile.settings.kidFolders
                area.current = .stories
            }
        }
        .onChange(of: area.current) {
            if kid.active, area.current != .stories { area.current = .stories; return }
            savedArea = area.current
            Haptics.select()
        }
        .onChange(of: kid.active) { if !kid.active { stories.kidFolders = [] } }
        .task { await badges.start() }
        .onAppear { Bedtime.shared.restoreBrightnessIfLeftDim() }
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
            area.current = .recipes
            kitchen.tab = .recipes
            kitchen.openRecipe = id
        case .bedtime:
            area.current = .stories
            Bedtime.shared.open()
        case .openList, .openWeek:
            guard !kid.active else { return }
            area.current = .recipes
            kitchen.tab = command == .openList ? .list : .week
        }
    }
}

/// Which side is showing (the menu in Acasă's title switches it), and the two sheets the top of
/// Acasă opens on both sides: Profil and Poveste nouă.
@MainActor @Observable
final class AreaModel {
    var current: AppArea = LaunchOptions.area ?? .recipes
    var profileOpen = false
    var addingStory = false
}

struct RecipesTabs: View {
    @Environment(KitchenModel.self) private var kitchen
    @Environment(RecipeStore.self) private var store
    @Environment(AreaModel.self) private var area

    var body: some View {
        @Bindable var kitchen = kitchen
        @Bindable var area = area
        // The system tab bar: Liquid Glass on iOS 26, the finger can slide along it, and search is
        // the round button on its own at the right, like in Music.
        TabView(selection: $kitchen.tab) {
            Tab("Acasă", systemImage: "house", value: AppTab.home) { RecipesHomeView().miniPlayerInset() }
            Tab("Săptămâna", systemImage: "calendar", value: AppTab.week) { WeekView().miniPlayerInset() }
            Tab("Rețete", systemImage: "book.closed", value: AppTab.recipes) { RecipesTabRoot().miniPlayerInset() }
            Tab("Listă", systemImage: "checklist", value: AppTab.list) { ShoppingView().miniPlayerInset() }
                .badge(store.toBuyCount)
            Tab("Caută", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                NavigationStack { SearchView(inTab: true).recipeDestinations() }.miniPlayerInset()
            }
        }
        .appShell()
        .onChange(of: kitchen.tab, initial: true) {
            // Profil opens as a sheet from your initial; a `-tab profile` launch lands there too.
            if kitchen.tab == .profile { kitchen.tab = .home; area.profileOpen = true }
        }
        .sheet(isPresented: $area.profileOpen) { ProfileView().presentationDragIndicator(.visible) }
        .sheet(item: $kitchen.planning) { ask in
            DayPickerSheet(recipe: ask.recipe, servings: ask.servings)
        }
        .kitchenToast()
        .storyPlayerSheet()
        .fullScreenCover(item: $kitchen.cooking) { session in
            CookModeView(session: session)
                .environment(store)
        }
        .task { await store.refresh() }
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

