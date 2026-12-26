import SwiftUI

/// The Azi tab: today's dishes as photos that fill the top of the page, then the week, the shopping
/// list and the notebook.
struct RecipesHomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dynamicTypeSize) private var size
    @State private var handledLaunch = false
    /// How many times "Alte idei" was tapped.
    @State private var ideaRound = 0
    @State private var pageWidth: CGFloat = 0
    /// The page has moved up far enough for the bar to stand on paper instead of the photo.
    @State private var scrolled = false

    var body: some View {
        @Bindable var kitchen = kitchen
        NavigationStack(path: $kitchen.homePath) {
            page(lead: showsLead)
                .recipeDestinations()
        }
        .recipeZoomSpace()
        .task {
            guard !handledLaunch else { return }
            handledLaunch = true
            if ["recipe", "cook", "cook-ingredients", "recipe-delete", "recipe-steps", "recipe-notes", "recipe-facts"].contains(LaunchOptions.screen),
               let first = store.recipes.first, kitchen.homePath.isEmpty {
                kitchen.homePath.append(RecipeRoute.recipe(first.id))
            }
            if ["search", "search-results"].contains(LaunchOptions.screen), kitchen.homePath.isEmpty {
                kitchen.homePath.append(RecipeRoute.search)
            }
        }
    }

    /// The photos already say what today is about, so the title comes only once they are gone. Without
    /// a dish, and at the accessibility text sizes, the page keeps its title and date.
    private func page(lead: Bool) -> some View {
        let clearBar = lead && !scrolled
        return scroll(lead: lead)
            .modifier(ClearTopEdge(clear: clearBar))
            .paperGround()
            .refreshable { await store.refresh() }
            .navigationTitle(clearBar ? "" : "Azi")
            .navigationBarTitleDisplayMode(lead ? .inline : .large)
            .toolbar {
                if clearBar && showsIdeas {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: anotherIdea) { Image(systemName: "arrow.clockwise") }
                            .accessibilityLabel("Alte idei")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: RecipeRoute.search) { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Caută o rețetă")
                    ProfileBarButton()
                }
            }
            .toolbarBackground(clearBar ? .hidden : .automatic, for: .navigationBar)
            .toolbarColorScheme(clearBar ? .dark : nil, for: .navigationBar)
            .tint(clearBar ? Color.white : Theme.accent)
    }

    private func scroll(lead: Bool) -> some View {
        let edges: Edge.Set = lead ? .top : []
        let limit = max(50, DishCard<EmptyView>.leadHeight(pageWidth) - 130)
        return ScrollView {
            Group {
                if lead {
                    VStack(spacing: 0) {
                        today(lead: true)
                        rest.familyPanel(.kitchen)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 24) {
                        Text(NotebookDate.today())
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, FamilyLayout.gutter)
                        today(lead: false)
                        rest.padding(.horizontal, FamilyLayout.gutter)
                    }
                    .padding(.bottom, 32)
                }
            }
            .tint(Theme.accent)
        }
        .ignoresSafeArea(edges: edges)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pageWidth = $0 }
        .onScrollGeometryChange(for: Bool.self) {
            $0.contentOffset.y + $0.contentInsets.top > limit
        } action: { _, now in scrolled = now }
    }

    private var rest: some View {
        VStack(alignment: .leading, spacing: 32) {
            FamilyLoadNotice(state: store.recipeState, subject: "rețetele") { await store.refresh() }
            shortcuts
            notebook
        }
    }

    private var showsIdeas: Bool { showsFreeDay && !shownIdeas.isEmpty }
    private var showsLead: Bool { !size.isAccessibilitySize && (showsIdeas || !store.heroSlides.isEmpty) }

    /// Today's dishes, or three ideas on a day without a plan.
    @ViewBuilder private func today(lead: Bool) -> some View {
        let slides = store.heroSlides
        if showsIdeas {
            VStack(alignment: .leading, spacing: 8) {
                if !lead {
                    FamilyHeading(title: "Idei pentru azi") {
                        Button(action: anotherIdea) {
                            Label("Alte idei", systemImage: "arrow.clockwise")
                                .font(.subheadline.bold()).frame(minHeight: 44)
                        }
                    }
                    .padding(.horizontal, FamilyLayout.gutter)
                }
                DishDeck(items: shownIdeas, pageWidth: pageWidth, lead: lead) { idea, width in
                    ideaCard(idea, width, lead: lead)
                }
            }
        } else if !slides.isEmpty {
            DishDeck(items: slides, pageWidth: pageWidth, lead: lead) { slide, width in
                slideCard(slide, width, lead: lead)
            }
        }
    }

    private func ideaCard(_ idea: TodayIdea, _ width: CGFloat, lead: Bool) -> some View {
        let r = idea.recipe
        return DishCard(recipe: r, width: width, place: "deck", note: idea.why, lead: lead,
                        hint: "Idee pentru azi. Deschide rețeta") {
            Button { planToday(r) } label: {
                Label("Adaugă azi", systemImage: "plus").modifier(DishPill())
            }
            .accessibilityLabel("Pune \(r.title) în meniul de azi")
        }
    }

    private func slideCard(_ slide: HeroSlide, _ width: CGFloat, lead: Bool) -> some View {
        let hint = slide.eyebrow + ". Deschide rețeta"
        return DishCard(recipe: slide.recipe, width: width, place: "deck", note: slide.cardNote, lead: lead,
                        hint: hint) {
            if !slide.recipe.steps.isEmpty {
                Button { kitchen.cook(slide.recipe) } label: { Text(slide.shortAction).modifier(DishPill()) }
                    .accessibilityLabel("\(slide.primary), \(slide.recipe.title)")
            }
        }
    }

    @ViewBuilder private var notebook: some View {
        if store.recipes.isEmpty {
            if store.recipeState == .ready {
                EmptyStateView(symbol: "fork.knife", title: "Caietul e gol",
                               message: "Adaugă prima rețetă din Rețete cu butonul +.")
            }
        } else {
            if store.phase == .loaded {
                FamilyLoadNotice(state: store.planState, subject: "planul de mese") { await store.refresh() }
            }
            if !showsFreeDay {
                TodayIdeasGroup(ideas: Array(shownIdeas.prefix(2)), another: anotherIdea, add: planToday)
            }
            highlights
            if store.planState.canDisplay { RestOfWeek() }
            categories
        }
    }

    /// Keep a cooking session above suggestions, even on a day without a plan.
    private var showsFreeDay: Bool {
        guard store.planState == .ready, store.today.isEmpty, !store.recipes.isEmpty else { return false }
        if case .cooking(_)? = store.heroSlides.first?.kind { return false }
        return true
    }

    /// Ideas only when nothing is planned today. The first one becomes the lead, so a dish with a
    /// photo goes in front.
    private var shownIdeas: [TodayIdea] {
        guard store.planState == .ready, store.today.isEmpty else { return [] }
        let list = TodayIdeas.ideas(store.recipes, logs: store.logsById, exclude: store.plannedThisWeek, round: ideaRound)
        return TodayIdeas.photoFirst(list)
    }

    private func anotherIdea() { ideaRound += 1 }

    private func planToday(_ recipe: Recipe) {
        Task {
            if await store.planRecipe(recipe, on: Date()) {
                kitchen.say("\(recipe.title) e în meniul de azi")
            } else {
                kitchen.say("Nu am putut salva meniul de azi. Încearcă din nou.")
            }
        }
    }

    private var shortcuts: some View {
        let tomorrow = RestOfWeek.nextDays().first
        let planned = tomorrow.map { day in store.entries(on: day).compactMap { store.recipe($0.recipeId) } } ?? []
        let pending = ShoppingMerge.rows(store.shopping.filter { !$0.checked })
        let planPreview = planned.isEmpty ? "Alege meniul de mâine" : "Mâine · " + RestOfWeek.dishes(planned)
        let shoppingPreview = Self.preview(pending)
        return VStack(spacing: 0) {
            NavigationLink(value: RecipeRoute.list) {
                FamilyShortcut(icon: "basket", title: "Cumpărături",
                               subtitle: Self.preview(shoppingPreview, state: store.shoppingState))
                    .accessibilityValue(store.shoppingState == .ready ? "\(pending.count) de cumpărat" : "")
            }
            NotebookDivider(inset: size.isAccessibilitySize ? 0 : 60)
            NavigationLink(value: RecipeRoute.week) {
                FamilyShortcut(icon: "calendar", title: "Săptămâna mea",
                               subtitle: Self.preview(planPreview, state: store.planState))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
        .softShadow()
        .buttonStyle(PressableStyle())
    }

    static func preview(_ text: String, state: LibraryPhase.Display) -> String {
        switch state {
        case .ready: text
        case .loading: "Se încarcă…"
        case .cached: "Copie pe telefon · " + text
        case .unavailable: "Actualizare nereușită. Deschide pentru a reîncerca."
        }
    }

    static func preview(_ pending: [ShoppingRow]) -> String {
        guard !pending.isEmpty else { return "Nimic de cumpărat" }
        let first = pending.prefix(2).map(\.text).joined(separator: ", ")
        return pending.count > 2 ? "\(first) și încă \(pending.count - 2)" : first
    }

    @ViewBuilder private var highlights: some View {
        let favorites = store.recipes.filter { store.isFavorite($0.id) }
        if !favorites.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FamilyHeading(title: "Rețete favorite") {
                    NavigationLink(value: RecipeRoute.category(RecipeListView.favorites)) {
                        Text("Toate").frame(minWidth: FamilyLayout.target, minHeight: FamilyLayout.target)
                    }
                        .accessibilityLabel("Toate rețetele favorite")
                }
                favoriteCards(Array(favorites.prefix(2)))
            }
        }
        let excluded = Set(favorites.prefix(2).map(\.id))
        let recent = store.recent.filter { !excluded.contains($0.id) }
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text("Adăugate recent").font(.ktTitle2).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                RecipeGrid(recipes: Array(recent.prefix(4)), place: "recent")
            }
        }
    }

    private func favoriteCards(_ recipes: [Recipe]) -> some View {
        let width = FamilyLayout.tileWidth(in: pageWidth - 2 * FamilyLayout.gutter, size: size)
        return LazyVGrid(columns: FamilyLayout.columns(size), alignment: .leading, spacing: FamilyLayout.gap) {
            ForEach(recipes) { r in
                DishCard(recipe: r, width: width, place: "favorite", note: RecipeTile.time(r), large: false)
            }
        }
    }

    // MARK: Categories

    @ViewBuilder private var categories: some View {
        if !store.categories.isEmpty {
            NotebookGroup(title: "Caietul tău") {
                ForEach(Array(store.categories.enumerated()), id: \.element.name) { i, group in
                    if i > 0 { NotebookDivider(inset: 72) }
                    NavigationLink(value: RecipeRoute.category(group.name)) {
                        HStack(spacing: 16) {
                            if let first = group.recipes.first {
                                RecipePhoto(recipe: first, cornerRadius: 8).frame(width: 40, height: 40)
                            }
                            Text(group.name).font(.ktBody).foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(group.recipes.count)").font(.ktCallout).foregroundStyle(Theme.muted).monospacedDigit()
                            RowChevron()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

}

// MARK: - The rest of the week

/// "Restul săptămânii": the next days with their first dish, or "Nimic plănuit" and Alege.
private struct RestOfWeek: View {
    @Environment(\.dynamicTypeSize) private var size
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen

    var body: some View {
        let days = Self.nextDays()
        NotebookGroup(title: "Restul săptămânii") {
            ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                if i > 0 { NotebookDivider() }
                row(day)
            }
        }
    }

    @ViewBuilder private func row(_ day: Date) -> some View {
        let dishes = store.entries(on: day).compactMap { store.recipe($0.recipeId) }
        let name = RecipeText.dayName(day)
        if let first = dishes.first {
            NavigationLink(value: RecipeRoute.recipe(first.id)) {
                FamilyLayout.row(size) {
                    dayLabel(name)
                    Text(Self.dishes(dishes))
                        .font(.ktBody).foregroundStyle(Theme.text)
                    if !size.isAccessibilitySize {
                        Spacer(minLength: 4)
                        RowChevron()
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .recipeContextMenu(first)
        } else {
            FamilyLayout.row(size) {
                dayLabel(name)
                Text("Nimic plănuit").font(.ktBody).foregroundStyle(Theme.muted)
                Spacer(minLength: 4)
                Button("Alege") { kitchen.homePath.append(RecipeRoute.week) }
                    .font(.ktBodyEmphasis).frame(minHeight: 44)
                    .foregroundStyle(Theme.accent)
                    .accessibilityLabel("Alege ceva pentru \(name.lowercased(with: Locale(identifier: "ro")))")
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
        }
    }

    private func dayLabel(_ name: String) -> some View {
        Text(name)
            .font(.body)
            .foregroundStyle(Theme.text)
            .frame(minWidth: 72, alignment: .leading)
    }

    /// "Ciorbă de perișoare", or "Ciorbă de perișoare +1" when the day has more.
    static func dishes(_ list: [Recipe]) -> String {
        guard let first = list.first else { return "" }
        return list.count > 1 ? "\(first.title) +\(list.count - 1)" : first.title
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

// MARK: - Ideas

/// Nothing planned today: dishes from the notebook, each with a "+" that puts it in today's menu.
private struct TodayIdeasGroup: View {
    let ideas: [TodayIdea]
    let another: () -> Void
    let add: (Recipe) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if !ideas.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                FamilyHeading(title: "Idei pentru azi") {
                    Button(action: another) {
                        Label("Alte idei", systemImage: "arrow.clockwise")
                            .font(.subheadline.bold()).frame(minHeight: 44)
                    }
                    .foregroundStyle(Theme.accent)
                }
                LazyVGrid(columns: FamilyLayout.columns(size), alignment: .leading, spacing: 24) {
                    ForEach(ideas) { idea in card(idea.recipe) }
                }
            }
        }
    }

    private func card(_ recipe: Recipe) -> some View {
        ZStack(alignment: .topTrailing) {
            NavigationLink(value: RecipeRoute.recipe(recipe.id, from: "idea-" + recipe.id)) {
                RecipeTile(recipe: recipe).environment(\.zoomKey, "idea-" + recipe.id)
            }
                .buttonStyle(PressableStyle())
                .recipeContextMenu(recipe)
            Button { add(recipe) } label: { Image(systemName: "plus").recipeCornerCircle() }
                .padding(4)
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Pune \(recipe.title) în meniul de azi")
        }
    }
}
