import SwiftUI

/// Acasă on the recipes side ("Revista"): today's date, one dish as a photo from edge to edge with
/// its title and two buttons under it, then only what is about today and this week: the other
/// dishes of today (or ideas when nothing is planned), the next days and the newest recipes.
struct RecipesHomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var path: [RecipeRoute] = []
    /// How many times "Altele" was tapped on the ideas.
    @State private var round = 0
    @State private var adding: DayPick?
    @State private var showsNew = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                page.padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .ktKitchenBackground()
            .refreshable { await store.refresh() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                titleItem
                ToolbarItem(placement: .topBarTrailing) { AddRecipeButton { showsNew = true } }
                ToolbarItem(placement: .topBarTrailing) { ProfileButton() }
            }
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
        .task {
            if ["recipe", "cook", "cook-ingredients", "recipe-delete", "recipe-steps", "recipe-notes", "recipe-facts"].contains(LaunchOptions.screen), let first = store.recipes.first, path.isEmpty {
                path = [.recipe(first.id)]
            }
            if ["search", "search-results"].contains(LaunchOptions.screen), path.isEmpty { path = [.search] }
        }
    }

    /// "Rețete ⌄" at the left of the bar, in the same place as "Povești ⌄" on the other side.
    @ToolbarContentBuilder private var titleItem: some ToolbarContent {
        if #available(iOS 26, *) {
            ToolbarItem(placement: .topBarLeading) { RecipesBarTitle() }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { RecipesBarTitle() }
        }
    }

    // MARK: Page

    @ViewBuilder private var page: some View {
        let firstIdeas = store.today.isEmpty ? ideas(0) : []
        let hero = RecipeHomePlan.hero(cooking: store.cooking, today: store.today, ideas: firstIdeas, recipes: store.recipes)
        if let hero {
            VStack(alignment: .leading, spacing: 0) {
                Text(NotebookDate.today().uppercased(with: Locale(identifier: "ro")))
                    .font(.ktLabel).tracking(1.4)
                    .foregroundStyle(Theme.muted)
                    .padding(.horizontal, 20)
                    .padding(.top, 6)
                    .padding(.bottom, 14)
                RecipeHero(plan: hero) { path.append(.recipe(hero.recipe.id)) }
                sections(hero)
                    .padding(.horizontal, 20)
                    .padding(.top, 34)
            }
        } else {
            emptyState
        }
    }

    private func sections(_ hero: RecipeHomePlan.Hero) -> some View {
        let alsoToday = store.today.filter { $0.id != hero.recipe.id }
        let shown = [hero.recipe.id] + alsoToday.map(\.id)
        return VStack(alignment: .leading, spacing: 34) {
            if !alsoToday.isEmpty { AlsoToday(recipes: alsoToday, heroIsToday: hero.isToday) }
            if store.today.isEmpty {
                IdeaRows(ideas: ideas(round).filter { $0.recipe.id != hero.recipe.id }) {
                    withAnimation(.snappy) { round += 1 }
                }
            }
            RestOfWeek(week: { kitchen.tab = .week }, choose: { adding = DayPick(day: $0) })
            RecipePhotoRow(title: "Adăugate recent", recipes: RecipeHomePlan.recent(store.recipes, without: shown),
                           link: "Toate", action: { kitchen.tab = .recipes })
        }
    }

    private func ideas(_ round: Int) -> [TodayIdea] {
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

private struct RecipesBarTitle: View {
    var body: some View {
        AreaSwitchTitle(title: "Rețete", size: .bar)
            // The bar has a fixed height: bigger text would be cut.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .fixedSize()
    }
}

/// "+" at the top of Acasă: a new recipe.
private struct AddRecipeButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Theme.text)
                .frame(width: 44, height: 44)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(Theme.ink.opacity(0.08)))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Rețetă nouă")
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

        /// "Azi la masă · 50 min · 6 porții", "Continuă · pasul 3".
        var kicker: String {
            var parts: [String] = []
            switch kind {
            case .cooking(let step): return "Continuă · pasul \(step + 1)"
            case .planned: parts.append("Azi la masă")
            case .idea: parts.append("Idee pentru azi")
            case .newest: parts.append("Adăugată recent")
            }
            if let m = recipe.minutes { parts.append(RecipeText.formatMinutes(m)) }
            if let s = recipe.servings { parts.append(RecipeText.portions(s)) }
            return parts.joined(separator: " · ")
        }

        /// The line under the title: why it is proposed, else the family's note.
        var line: String? {
            if case .idea(let why) = kind { return why }
            return recipe.pageNote ?? recipe.stickyNote
        }

        var cookWord: String {
            if case .cooking = kind { return "Continuă" }
            return "Gătește"
        }

        /// A dish already chosen needs its ingredients; one that is only proposed needs a day.
        var needsDay: Bool {
            switch kind {
            case .cooking, .planned: false
            case .idea, .newest: true
            }
        }
    }

    /// The dish left half-way, else today's first, else an idea for today, else the newest.
    static func hero(cooking: (recipe: Recipe, step: Int)?, today: [Recipe], ideas: [TodayIdea], recipes: [Recipe]) -> Hero? {
        if let cooking { return Hero(recipe: cooking.recipe, kind: .cooking(step: cooking.step)) }
        if let first = today.first { return Hero(recipe: first, kind: .planned) }
        if let idea = ideas.first { return Hero(recipe: idea.recipe, kind: .idea(why: idea.why)) }
        return recipes.first.map { Hero(recipe: $0, kind: .newest) }
    }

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

/// The day's dish: the photo from edge to edge (a tap opens the recipe), and under it on the page
/// the kicker, the title, a line in italics and the two things to do with it.
private struct RecipeHero: View {
    let plan: RecipeHomePlan.Hero
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let r = plan.recipe
        VStack(alignment: .leading, spacing: 0) {
            Button(action: open) {
                RecipePhoto(recipe: r, cornerRadius: 0, drawingOnly: true)
                    .frame(maxWidth: .infinity)
                    .frame(height: r.hasPhoto ? 300 : 180)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .recipeContextMenu(r)
            .accessibilityLabel(r.title)
            .accessibilityHint("Deschide rețeta")
            VStack(alignment: .leading, spacing: 8) {
                Text(plan.kicker.uppercased(with: Locale(identifier: "ro")))
                    .font(.ktLabel).tracking(1.4)
                    .foregroundStyle(Theme.accent)
                Text(r.title)
                    .font(.ktTitle)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let line = plan.line {
                    Text(line)
                        .font(.system(.body, design: .serif).italic())
                        .foregroundStyle(Theme.muted)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                }
                RecipeHeroButtons(plan: plan).padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
        }
    }
}

private struct RecipeHeroButtons: View {
    let plan: RecipeHomePlan.Hero
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With the largest text the buttons go one under the other, so their words stay whole.
        let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        let r = plan.recipe
        row {
            if !r.steps.isEmpty {
                Button { kitchen.cook(r) } label: { Label(plan.cookWord, systemImage: "play.fill") }
                    .buttonStyle(.ktPrimary)
                    .accessibilityLabel("\(plan.cookWord) \(r.title)")
            }
            if plan.needsDay {
                Button("Planifică") { kitchen.plan(r) }
                    .buttonStyle(.ktSecondary)
                    .accessibilityLabel("Planifică \(r.title)")
            } else if !r.ingredients.isEmpty {
                Button("Pune în listă") { kitchen.putOnList(r, store: store) }
                    .buttonStyle(.ktSecondary)
                    .accessibilityLabel("Pune în listă ingredientele pentru \(r.title)")
            }
        }
    }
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
            SectionHeading(title: "Zilele următoare", link: "Săptămâna", action: week)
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
                    .font(.system(.body, design: .serif).italic())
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
                SectionHeading(title: title, link: link, action: action)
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
                    .font(.system(.subheadline, weight: .semibold))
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
