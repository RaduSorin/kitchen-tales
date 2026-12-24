import SwiftUI

struct RecipesHomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(AuthModel.self) private var auth
    @Environment(\.dynamicTypeSize) private var size
    @State private var heroPage: String?
    @State private var handledLaunch = false
    /// How many times "Alte idei" was tapped.
    @State private var ideaRound = 0
    /// Past the lead photo: the clock sits on paper again.
    @State private var scrolled = false

    private var greeting: String {
        guard let first = auth.account?.name?.split(whereSeparator: \.isWhitespace).first else { return "Bună!" }
        return "Bună, \(first)!"
    }

    var body: some View {
        @Bindable var kitchen = kitchen
        let unplanned = showsFreeDay
        let ideas = shownIdeas
        NavigationStack(path: $kitchen.homePath) {
            ScrollView {
                VStack(spacing: 0) {
                    if unplanned, let first = ideas.first { ideaLead(first.recipe) } else { hero }
                    VStack(alignment: .leading, spacing: 32) {
                        FamilyLoadNotice(state: store.recipeState, subject: "rețetele") { await store.refresh() }
                        if unplanned {
                            TodayIdeasGroup(ideas: Array(ideas.dropFirst()), another: anotherIdea, add: planToday)
                        }
                        shortcuts
                        if store.recipes.isEmpty {
                            if store.recipeState == .ready {
                                EmptyStateView(symbol: "fork.knife", title: "Caietul e gol",
                                               message: "Adaugă prima rețetă din Rețete cu butonul +.")
                            }
                        } else {
                            if store.phase == .loaded {
                                FamilyLoadNotice(state: store.planState, subject: "planul de mese") { await store.refresh() }
                            }
                            if !unplanned {
                                TodayIdeasGroup(ideas: Array(ideas.prefix(2)), another: anotherIdea, add: planToday)
                            }
                            highlights
                            if store.planState.canDisplay { RestOfWeek() }
                            categories
                        }
                    }
                    .familyPanel(.kitchen)
                }
            }
            .leadReachesTop()
            .modifier(ClearTopEdge(clear: !scrolled))
            .onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y + $0.contentInsets.top > 260
            } action: { _, now in scrolled = now }
            .background { FamilyPaper(palette: .kitchen).ignoresSafeArea() }
            .refreshable { await store.refresh() }
            .navigationTitle("Acasă")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .recipeDestinations()
        }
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

    /// The lead of a day without a plan: the first idea, with one button.
    private func ideaLead(_ recipe: Recipe) -> some View {
        lead(recipe) {
            HeroDish(recipe: recipe, hint: "Idee pentru azi. Deschide rețeta") {
                Button { planToday(recipe) } label: {
                    Label("Adaugă azi", systemImage: "plus").modifier(HeroPill())
                }
                .accessibilityLabel("Pune \(recipe.title) în meniul de azi")
            }
        }
    }

    @ViewBuilder private var hero: some View {
        let slides = store.heroSlides
        if slides.isEmpty {
            page(nil)
        } else {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(slides) { slide in
                        page(slide)
                            .containerRelativeFrame(.horizontal)
                            .accessibilityHidden(slide.id != (heroPage ?? slides.first?.id))
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $heroPage)
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .onChange(of: slides.map(\.id), initial: true) { _, ids in
                if let heroPage, !ids.contains(heroPage) { self.heroPage = ids.first }
            }
            .overlay(alignment: .bottom) {
                if slides.count > 1 {
                    HStack(spacing: 8) {
                        ForEach(slides) { slide in
                            Capsule().fill(.white).frame(width: slide.id == (heroPage ?? slides.first?.id) ? 18 : 6, height: 6)
                        }
                    }
                    .padding(.bottom, FamilyLayout.overlap + 8)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func page(_ slide: HeroSlide?) -> some View {
        lead(slide?.recipe) {
            if let slide {
                HeroDish(recipe: slide.recipe, hint: slide.eyebrow + ". Deschide rețeta") { slideButton(slide) }
            } else {
                Text("Ce gătim azi?").font(.ktTitle2)
            }
        }
    }

    @ViewBuilder private func slideButton(_ slide: HeroSlide) -> some View {
        let r = slide.recipe
        if r.steps.isEmpty {
            NavigationLink(value: RecipeRoute.recipe(r.id)) { Text("Deschide").modifier(HeroPill()) }
                .accessibilityLabel("Citește rețeta, \(r.title)")
        } else {
            Button { kitchen.cook(r) } label: { Text(slide.shortAction).modifier(HeroPill()) }
                .accessibilityLabel("\(slide.primary), \(r.title)")
        }
    }

    private func lead<Detail: View>(_ recipe: Recipe?, @ViewBuilder detail: @escaping () -> Detail) -> some View {
        FamilyLead(palette: .kitchen, title: greeting) {
            if let recipe, recipe.hasPhoto {
                RecipePhoto(recipe: recipe, cornerRadius: 0)
            } else {
                Image(systemName: "fork.knife").font(.system(size: 76)).foregroundStyle(.white.opacity(0.24))
            }
        } tools: {
            NavigationLink(value: RecipeRoute.search) {
                Image(systemName: "magnifyingglass").familyCircle()
            }.accessibilityLabel("Caută o rețetă")
            ProfileButton()
        } detail: {
            detail()
        }
    }

    private var shortcuts: some View {
        let tomorrow = RestOfWeek.nextDays().first
        let planned = tomorrow.map { day in store.entries(on: day).compactMap { store.recipe($0.recipeId) } } ?? []
        let pending = ShoppingMerge.rows(store.shopping.filter { !$0.checked })
        let planPreview = planned.isEmpty ? "Alege meniul de mâine" : "Mâine · " + RestOfWeek.dishes(planned)
        let shoppingPreview = Self.preview(pending)
        return VStack(spacing: 4) {
            NavigationLink(value: RecipeRoute.week) {
                FamilyShortcut(icon: "calendar", title: "Săptămâna mea",
                               subtitle: Self.preview(planPreview, state: store.planState))
            }
            NavigationLink(value: RecipeRoute.list) {
                FamilyShortcut(icon: "basket", title: "Cumpărături",
                               subtitle: Self.preview(shoppingPreview, state: store.shoppingState))
                    .accessibilityValue(store.shoppingState == .ready ? "\(pending.count) de cumpărat" : "")
            }
        }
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
                RecipeGrid(recipes: Array(favorites.prefix(2)))
            }
        }
        let excluded = Set(favorites.prefix(2).map(\.id))
        let recent = store.recent.filter { !excluded.contains($0.id) }
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                Text("Adăugate recent").font(.ktTitle2).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
                RecipeGrid(recipes: Array(recent.prefix(4)))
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

// MARK: - Lead

/// The dish on the lead photo: its name on at most two lines and one button to its right.
private struct HeroDish<Action: View>: View {
    let recipe: Recipe
    let hint: String
    @ViewBuilder var action: () -> Action
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: FamilyLayout.gap))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 16))
        layout {
            NavigationLink(value: RecipeRoute.recipe(recipe.id)) {
                Text(recipe.title).font(.ktTitle2)
                    .lineLimit(size.isAccessibilitySize ? nil : 2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: FamilyLayout.target, alignment: .bottomLeading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .recipeContextMenu(recipe)
            .accessibilityHint(hint)
            action().buttonStyle(PressableStyle())
        }
    }
}

/// The ivory button on the lead photo.
private struct HeroPill: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.subheadline.bold())
            .foregroundStyle(FamilyPalette.kitchen.photoInk)
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(FamilyPalette.coverIvory, in: Capsule())
            .contentShape(Capsule())
            .fixedSize()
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
            NavigationLink(value: RecipeRoute.recipe(recipe.id)) { RecipeTile(recipe: recipe) }
                .buttonStyle(PressableStyle())
                .recipeContextMenu(recipe)
            Button { add(recipe) } label: { Image(systemName: "plus").recipeCornerCircle() }
                .padding(4)
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Pune \(recipe.title) în meniul de azi")
        }
    }
}
