import SwiftUI

/// The two halves of the app: recipes, plan and list on one, stories on the other. Each has its own
/// colours and page.
enum AppArea: String, CaseIterable, Hashable {
    case recipes, stories
    var label: String { self == .recipes ? "Rețete" : "Povești" }
}

/// The places on the recipes side that other screens, Siri and the widgets can ask for. `recipes`
/// and `search` are pages opened from the first one (see `RecipesHomeView`).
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
    @AppStorage(PhoneSettings.appearanceKey) private var appearance: AppAppearance = .phone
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
            // The child sees only the stories, with tabs of their own.
            if kid.active {
                StoriesTabs().talesSide().transition(.opacity)
            } else {
                MainTabs().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: kid.active)
        // Light by day and dark in the evening, like the phone, unless Profil says otherwise.
        // Kid mode is always the calm evening.
        .preferredColorScheme(kid.active ? .dark : appearance.scheme)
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
                .talesSide()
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
            kitchen.tab = .home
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

/// Which side is showing, and the "Poveste nouă" sheet.
@MainActor @Observable
final class AreaModel {
    var current: AppArea = LaunchOptions.area ?? .recipes
    var addingStory = false
}

/// The app's one tab bar: Rețete, Plan, Listă, Povești, Profil.
enum MainTab: Hashable {
    case recipes, plan, list, stories, profile

    /// The tab for the side and the place that are asked for.
    static func of(_ area: AppArea, _ place: AppTab) -> MainTab {
        guard area == .recipes else { return .stories }
        switch place {
        case .home, .recipes, .search: return .recipes
        case .week: return .plan
        case .list: return .list
        case .profile: return .profile
        }
    }

    /// The place on the recipes side a tap on this tab asks for (nil: the stories).
    var place: AppTab? {
        switch self {
        case .recipes: .home
        case .plan: .week
        case .list: .list
        case .profile: .profile
        case .stories: nil
        }
    }
}

struct MainTabs: View {
    @Environment(KitchenModel.self) private var kitchen
    @Environment(RecipeStore.self) private var store
    @Environment(AreaModel.self) private var area

    private var selection: Binding<MainTab> {
        Binding(get: { MainTab.of(area.current, kitchen.tab) }, set: { choose($0) })
    }

    private func choose(_ tab: MainTab) {
        if let place = tab.place {
            kitchen.tab = place
            area.current = .recipes
        } else {
            area.current = .stories
        }
    }

    var body: some View {
        @Bindable var kitchen = kitchen
        @Bindable var area = area
        TabView(selection: selection) {
            Tab("Rețete", systemImage: "fork.knife", value: MainTab.recipes) { RecipesHomeView().miniPlayerInset() }
            Tab("Plan", systemImage: "calendar", value: MainTab.plan) { WeekView().miniPlayerInset() }
            Tab("Listă", systemImage: "basket", value: MainTab.list) { ShoppingView().miniPlayerInset() }
                .badge(store.toBuyCount)
            Tab("Povești", systemImage: "headphones", value: MainTab.stories) { StoriesHomeView().miniPlayerInset().talesSide() }
            Tab("Profil", systemImage: "person.crop.circle", value: MainTab.profile) { ProfileView().miniPlayerInset() }
        }
        .appShell(tales: area.current == .stories)
        .sheet(item: $kitchen.planning) { ask in
            DayPickerSheet(recipe: ask.recipe, servings: ask.servings)
        }
        .sheet(isPresented: $area.addingStory) {
            AddStoryView(onAdded: { area.addingStory = false })
                .talesSide()
                .presentationDragIndicator(.visible)
        }
        .kitchenToast()
        .modifier(StoriesUpkeep())
        .storyPlayerSheet()
        .fullScreenCover(item: $kitchen.cooking) { session in
            CookModeView(session: session)
                .environment(store)
                // Cook mode has one look, in the evening too.
                .preferredColorScheme(.light)
                .tint(Theme.Cook.accent)
        }
        .onAppear { if LaunchOptions.tab == "add" { area.addingStory = true } }
        .task { await store.refresh() }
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

