import SwiftUI

/// Rețete, the first page of the recipes side: "Ce gătim azi?" with one dish as a big picture, then
/// only what is about today and this week: the other dishes of today (or ideas when nothing is
/// planned), the next days and the newest recipes. The whole list and the search open from here.
struct RecipesHomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var path: [RecipeRoute] = []
    /// How many times other ideas were asked for.
    @State private var round = 0
    @State private var adding: DayPick?
    @State private var showsNew = false
    @State private var topInset: CGFloat = 59

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                page.padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .statusBarVeil()
            .readsTopInset($topInset)
            .ktKitchenBackground()
            .refreshable { await store.refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .recipeDestinations()
            .sheet(item: $adding) { pick in
                PickRecipeSheet(day: pick.day)
                    .environment(store)
                    .environment(kitchen)
            }
            .fullScreenCover(isPresented: $showsNew) {
                RecipeEditorScreen(recipe: nil, server: store.server) { saved in
                    showsNew = false
                    if let saved { path.append(.recipe(saved.id)) }
                }
            }
        }
        // The list or the search asked for from another screen, and a recipe from Spotlight.
        .onChange(of: kitchen.tab, initial: true) { openAskedPage() }
        .onChange(of: kitchen.openRecipe, initial: true) { openAskedRecipe() }
        .task {
            if ["recipe", "cook", "cook-ingredients", "recipe-delete", "recipe-steps", "recipe-notes", "recipe-facts"].contains(LaunchOptions.screen), let first = store.recipes.first, path.isEmpty {
                path = [.recipe(first.id)]
            }
            if ["search", "search-results"].contains(LaunchOptions.screen), path.isEmpty { path = [.search] }
            if LaunchOptions.screen?.hasPrefix("editor-") == true, path.isEmpty { path = [.list] }
        }
    }

    private func openAskedPage() {
        switch kitchen.tab {
        case .recipes: path = [.list]
        case .search: path = [.search]
        default: return
        }
        kitchen.tab = .home
    }

    private func openAskedRecipe() {
        guard let id = kitchen.openRecipe else { return }
        kitchen.openRecipe = nil
        path = [.recipe(id)]
    }

    // MARK: Page

    @ViewBuilder private var page: some View {
        let proposed = store.today.isEmpty ? ideas : []
        let hero = RecipeHomePlan.hero(cooking: store.cooking, today: store.today, ideas: proposed, recipes: store.recipes)
        if let hero {
            VStack(alignment: .leading, spacing: 0) {
                RecipeHomeTop(plan: hero, topInset: topInset, search: { path.append(.search) }, add: { showsNew = true },
                              open: { path.append(.recipe(hero.recipe.id)) },
                              shuffle: hero.isIdea && proposed.count > 1 ? { withAnimation(.snappy) { round += 1 } } : nil)
                sections(hero, ideas: proposed)
                    .padding(.horizontal, 20)
                    .padding(.top, 34)
            }
        } else {
            HomeHeader { headerButtons }
            emptyState
        }
    }

    @ViewBuilder private var headerButtons: some View {
        Button { showsNew = true } label: { HeaderIcon(symbol: "plus", filled: true) }
            .buttonStyle(.plain)
            .accessibilityLabel("Rețetă nouă")
    }

    private func sections(_ hero: RecipeHomePlan.Hero, ideas: [TodayIdea]) -> some View {
        let alsoToday = store.today.filter { $0.id != hero.recipe.id }
        let shown = [hero.recipe.id] + alsoToday.map(\.id)
        return VStack(alignment: .leading, spacing: 34) {
            if !alsoToday.isEmpty { AlsoToday(recipes: alsoToday, heroIsToday: hero.isToday) }
            IdeaRows(ideas: ideas.filter { $0.recipe.id != hero.recipe.id }) {
                withAnimation(.snappy) { round += 1 }
            }
            RestOfWeek(week: { kitchen.tab = .week }, choose: { adding = DayPick(day: $0) })
            RecipePhotoRow(title: "Din caietul tău", recipes: RecipeHomePlan.recent(store.recipes, without: shown),
                           link: RecipeHomePlan.count(store.recipes.count), action: { path.append(.list) })
        }
    }

    private var ideas: [TodayIdea] {
        TodayIdeas.ideas(store.recipes, logs: store.logsById, exclude: store.plannedThisWeek, round: round)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 100)
            switch store.phase {
            case .loading, .idle:
                ProgressView().tint(Theme.accent)
                Text("Se încarcă rețetele…").font(.ktCallout).foregroundStyle(Theme.muted)
            case .failed(let message):
                EmptyStateView(symbol: "wifi.exclamationmark", title: "Nu am putut încărca", message: message)
                Button("Încearcă din nou") { Task { await store.refresh() } }.buttonStyle(.ktPrimary)
            case .loaded:
                EmptyStateView(symbol: "fork.knife", title: "Nicio rețetă încă",
                               message: "O scrii tu, o iei dintr-un link sau o faci cu AI.")
                Button("Adaugă prima rețetă") { showsNew = true }.buttonStyle(.ktPrimary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
    }
}

// MARK: - Hero

/// What the first page of the recipes side shows.
enum RecipeHomePlan {
    struct Hero: Hashable {
        enum Kind: Hashable { case cooking(step: Int), planned, idea(why: String), newest }
        let recipe: Recipe
        let kind: Kind

        /// Whether the dish is in today's menu.
        var isToday: Bool { kind == .planned }

        var isIdea: Bool {
            if case .idea = kind { return true }
            return false
        }

        var isCooking: Bool {
            if case .cooking = kind { return true }
            return false
        }

        /// Why this dish is here: "Azi la masă", "Continuă · pasul 3".
        var reason: String {
            switch kind {
            case .cooking(let step): "Continuă · pasul \(step + 1)"
            case .planned: "Azi la masă"
            case .idea: "Idee pentru azi"
            case .newest: "Adăugată recent"
            }
        }

        /// "Azi la masă · 50 min · 6 porții", "Continuă · pasul 3".
        var kicker: String {
            if isCooking { return reason }
            var parts = [reason]
            if let m = recipe.minutes { parts.append(RecipeText.formatMinutes(m)) }
            if let s = recipe.servings { parts.append(RecipeText.portions(s)) }
            return parts.joined(separator: " · ")
        }

        /// The line under the title: why it is proposed, else the family's note.
        var line: String? {
            if case .idea(let why) = kind { return why }
            return recipe.pageNote ?? recipe.stickyNote
        }
    }

    /// The dish left half-way, else today's first, else an idea for today, else the newest.
    static func hero(cooking: (recipe: Recipe, step: Int)?, today: [Recipe], ideas: [TodayIdea], recipes: [Recipe]) -> Hero? {
        if let cooking { return Hero(recipe: cooking.recipe, kind: .cooking(step: cooking.step)) }
        if let first = today.first { return Hero(recipe: first, kind: .planned) }
        if let idea = ideas.first { return Hero(recipe: idea.recipe, kind: .idea(why: idea.why)) }
        return recipes.first.map { Hero(recipe: $0, kind: .newest) }
    }

    /// "24 de rețete".
    static func count(_ n: Int) -> String { TodayIdeas.count(n, "1 rețetă", "rețete") }

    /// The newest recipes, without the ones already on the page.
    static func recent(_ recipes: [Recipe], without shown: [String], limit: Int = 8) -> [Recipe] {
        Array(recipes.filter { !shown.contains($0.id) }.prefix(limit))
    }

    /// Tomorrow to Sunday; on a Saturday or Sunday, the next three days.
    static func nextDays(from now: Date = Date()) -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let week = RecipeText.weekDays(of: today).filter { $0 > today }
        if week.count >= 2 { return week }
        return (1...3).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }
}

/// The top of the page: the logo, "Ce gătim azi?" and the day's dish. By day the picture sits in a
/// frame under the question; in the evening it starts behind the status bar and melts into the
/// page. A blurred frame of a video, or a recipe without a photo, always gets the frame.
private struct RecipeHomeTop: View {
    let plan: RecipeHomePlan.Hero
    let topInset: CGFloat
    let search: () -> Void
    let add: () -> Void
    let open: () -> Void
    /// Another idea for today, when the dish is only an idea.
    let shuffle: (() -> Void)?
    @Environment(\.colorScheme) private var scheme

    private var onArt: Bool { scheme == .dark && plan.recipe.hasPhoto && !plan.recipe.photoFromVideo }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HomeHeader(onArt: onArt) {
                Button(action: search) { HeaderIcon(symbol: "magnifyingglass", onArt: onArt) }
                    .accessibilityLabel("Caută o rețetă")
                if onArt { shuffleButton }
                Button(action: add) { HeaderIcon(symbol: "plus", filled: true) }
                    .accessibilityLabel("Rețetă nouă")
            }
            .buttonStyle(.plain)
            if onArt {
                picture { Color.clear.frame(height: 250) }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    HomeQuestion(start: "Ce gătim", end: "azi?")
                    Spacer(minLength: 0)
                    shuffleButton
                }
                .padding(.leading, 20)
                .padding(.trailing, 14)
                .padding(.top, 4)
                .padding(.bottom, 12)
                picture {
                    RecipePhoto(recipe: plan.recipe, cornerRadius: 18, drawingOnly: true)
                        .frame(height: plan.recipe.hasPhoto ? 212 : 170)
                        .shadow(color: .black.opacity(0.16), radius: 8, y: 4)
                }
                .padding(.horizontal, 20)
            }
            RecipeHeroWords(plan: plan, open: open)
                .padding(.horizontal, 20)
                .padding(.top, onArt ? 0 : 16)
        }
        .background(alignment: .top) {
            if onArt { RecipeEveningPhoto(recipe: plan.recipe, topInset: topInset) }
        }
    }

    private func picture<Face: View>(@ViewBuilder _ face: () -> Face) -> some View {
        Button(action: open) {
            face().frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .recipeContextMenu(plan.recipe)
        .accessibilityLabel(plan.recipe.title)
        .accessibilityHint("Deschide rețeta")
    }

    @ViewBuilder private var shuffleButton: some View {
        if let shuffle {
            Button { Haptics.select(); shuffle() } label: { HeaderIcon(symbol: "shuffle", onArt: onArt) }
                .buttonStyle(.plain)
                .accessibilityLabel("Altă idee pentru azi")
        }
    }
}

/// The evening's picture: from behind the status bar down to the title, fading into the page.
private struct RecipeEveningPhoto: View {
    let recipe: Recipe
    let topInset: CGFloat

    var body: some View {
        RecipePhoto(recipe: recipe, cornerRadius: 0)
            .frame(height: topInset + 420)
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.62), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: topInset + 90)
            }
            .overlay {
                LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: Theme.background.opacity(0.75), location: 0.8)],
                               startPoint: .top, endPoint: .bottom)
            }
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 0.98)],
                               startPoint: .top, endPoint: .bottom)
            }
            .padding(.top, -topInset)
            .allowsHitTesting(false)
    }
}

/// Why the dish is here, its title, the time and the portions, and the round button that opens it
/// (or goes on with the cooking).
private struct RecipeHeroWords: View {
    let plan: RecipeHomePlan.Hero
    let open: () -> Void
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let r = plan.recipe
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(plan.reason.uppercased(with: Locale(identifier: "ro")))
                    .font(.ktLabel).tracking(1.4)
                    .foregroundStyle(scheme == .dark ? Theme.Art.accent : Theme.accent)
                Text(r.title)
                    .font(.ktTitle)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                RecipeMetaLine(minutes: r.minutes, servings: r.servings)
                if let line = plan.line {
                    Text(line)
                        .font(.ktSerif(.callout, italic: true))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                }
            }
            Spacer(minLength: 0)
            Button {
                if plan.isCooking { kitchen.cook(r) } else { open() }
            } label: {
                RoundActionIcon(symbol: plan.isCooking ? "play.fill" : "arrow.right")
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(plan.isCooking ? "Continuă să gătești \(r.title)" : "Deschide \(r.title)")
        }
    }
}

/// "35 min  4 porții  320 kcal", each with its small icon.
struct RecipeMetaLine: View {
    let minutes: Int?
    let servings: Int?
    var kcal: Double?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 16))
        if minutes != nil || servings != nil || kcal != nil {
            layout {
                if let minutes { MetaItem(symbol: "clock", text: RecipeText.formatMinutes(minutes)) }
                if let servings { MetaItem(symbol: "person.2", text: RecipeText.portions(servings)) }
                if let kcal { MetaItem(symbol: "flame", text: Self.kcal(kcal)) }
            }
        }
    }

    static func kcal(_ value: Double) -> String { "\(Int(value.rounded())) kcal" }
}

// MARK: - Rows

/// The other dishes of today's menu.
private struct AlsoToday: View {
    let recipes: [Recipe]
    let heroIsToday: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading(title: heroIsToday ? "Tot azi" : "Azi la masă")
            ForEach(recipes) { r in
                NavigationLink(value: RecipeRoute.recipe(r.id)) { RecipeRow(recipe: r) }
                    .buttonStyle(.plain)
                    .recipeContextMenu(r)
            }
        }
    }
}

/// Nothing planned today: dishes from the notebook with the reason for each, and + to put one in
/// today's menu.
private struct IdeaRows: View {
    let ideas: [TodayIdea]
    let more: () -> Void

    var body: some View {
        if !ideas.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                SectionHeading(title: "Alte idei pentru azi", link: "Altele", action: more)
                ForEach(ideas) { idea in
                    IdeaRow(idea: idea)
                    PageRule()
                }
            }
        }
    }
}

private struct IdeaRow: View {
    let idea: TodayIdea
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    var body: some View {
        let r = idea.recipe
        HStack(spacing: 12) {
            NavigationLink(value: RecipeRoute.recipe(r.id)) {
                HStack(spacing: 14) {
                    RecipePhoto(recipe: r, cornerRadius: 8).frame(width: 64, height: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(r.title).font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                        Text(idea.why).font(.ktFootnote).foregroundStyle(Theme.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .recipeContextMenu(r)
            Button(action: putToday) {
                Image(systemName: "plus.circle")
                    .font(.title2)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pune \(r.title) în meniul de azi")
        }
        .padding(.vertical, 10)
    }

    private func putToday() {
        let title = idea.recipe.title
        Task {
            if await store.planRecipe(idea.recipe, on: Date()) {
                Haptics.success()
                kitchen.say("\(title) e în meniul de azi")
            } else {
                Haptics.warning()
                kitchen.say("Nu am putut pune în plan. Verifică internetul.")
            }
        }
    }
}

/// "Zilele următoare": the next days with their dishes, or "Nimic plănuit" and Alege, which opens
/// the choice for that very day.
private struct RestOfWeek: View {
    let week: () -> Void
    let choose: (Date) -> Void
    @Environment(RecipeStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeading(title: "Zilele următoare", link: "Săptămâna", opens: true, action: week)
            ForEach(RecipeHomePlan.nextDays(), id: \.self) { day in
                let dishes = store.entries(on: day).compactMap { store.recipe($0.recipeId) }
                NextDayRow(day: day, dishes: dishes) { choose(day) }
                PageRule()
            }
        }
    }
}

private struct NextDayRow: View {
    let day: Date
    let dishes: [Recipe]
    let choose: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let first = dishes.first {
            NavigationLink(value: RecipeRoute.recipe(first.id)) {
                row {
                    Text(Self.dishes(dishes)).font(.ktBody).foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                } end: { RowChevron() }
            }
            .buttonStyle(.plain)
            .recipeContextMenu(first)
        } else {
            Button(action: choose) {
                row {
                    Text("Nimic plănuit").font(.ktBody).foregroundStyle(Theme.muted)
                } end: {
                    Text("Alege").font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Self.chooseLabel(day))
        }
    }

    private func row<Middle: View, End: View>(@ViewBuilder _ middle: () -> Middle, @ViewBuilder end: () -> End) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 12))
        return HStack(spacing: 12) {
            layout {
                Text(RecipeText.dayName(day))
                    .font(.ktSerif(.body, .regular, italic: true))
                    .foregroundStyle(Theme.text)
                    .frame(minWidth: 88, alignment: .leading)
                middle()
            }
            Spacer(minLength: 4)
            end()
        }
        .padding(.vertical, 8)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }

    /// "Ciorbă de perișoare", or "Ciorbă de perișoare +1" when the day has more.
    static func dishes(_ list: [Recipe]) -> String {
        guard let first = list.first else { return "" }
        return list.count > 1 ? "\(first.title) +\(list.count - 1)" : first.title
    }

    static func chooseLabel(_ day: Date) -> String {
        "Alege ceva pentru " + RecipeText.dayName(day).lowercased(with: Locale(identifier: "ro"))
    }
}

/// A row of photos under a section title: the photo, the name and how long it takes.
struct RecipePhotoRow: View {
    let title: String
    let recipes: [Recipe]
    var link: String?
    var action: () -> Void = {}

    var body: some View {
        if !recipes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeading(title: title, link: link, opens: true, action: action)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(recipes) { r in tile(r) }
                    }
                    .padding(.horizontal, 20)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -20)
            }
        }
    }

    private func tile(_ r: Recipe) -> some View {
        NavigationLink(value: RecipeRoute.recipe(r.id)) {
            VStack(alignment: .leading, spacing: 3) {
                RecipePhoto(recipe: r, cornerRadius: 8).frame(width: 164, height: 124)
                Text(r.title)
                    .font(.kt(.subheadline, .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(3)
                    .padding(.top, 5)
                if let m = r.minutes {
                    Text(RecipeText.formatMinutes(m)).font(.ktFootnote).foregroundStyle(Theme.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(width: 164, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(PressableStyle())
        .recipeContextMenu(r)
    }
}
