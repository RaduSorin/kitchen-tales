import SwiftUI

struct RecipesHomeView: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(AuthModel.self) private var auth
    @Environment(\.dynamicTypeSize) private var size
    @State private var heroPage: String?
    @State private var handledLaunch = false

    private var greeting: String {
        guard let first = auth.account?.name?.split(whereSeparator: \.isWhitespace).first else { return "Bună!" }
        return "Bună, \(first)!"
    }

    var body: some View {
        @Bindable var kitchen = kitchen
        let unplanned = showsFreeDay
        NavigationStack(path: $kitchen.homePath) {
            ScrollView {
                VStack(spacing: 0) {
                    if !unplanned { hero }
                    VStack(alignment: .leading, spacing: FamilyLayout.section) {
                        FamilyLoadNotice(state: store.recipeState, subject: "rețetele") { await store.refresh() }
                        if unplanned {
                            freeDay
                            TodayIdeasGroup()
                        }
                        shortcuts(unplanned: unplanned)
                        if store.recipes.isEmpty {
                            if store.recipeState == .ready {
                                EmptyStateView(symbol: "fork.knife", title: "Caietul e gol",
                                               message: "Adaugă prima rețetă din Rețete cu butonul +.")
                            }
                        } else {
                            if store.phase == .loaded {
                                FamilyLoadNotice(state: store.planState, subject: "planul de mese") { await store.refresh() }
                            }
                            if !unplanned && store.today.isEmpty && store.planState == .ready { TodayIdeasGroup() }
                            highlights
                            if store.planState.canDisplay { RestOfWeek() }
                            categories
                        }
                    }
                    .padding(.top, unplanned ? FamilyLayout.overlap : 0)
                    .familyPanel(.kitchen)
                }
            }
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

    private var freeDay: some View {
        VStack(alignment: .leading, spacing: 16) {
            FamilyLayout.row(size) {
                Text(greeting).font(.ktLargeTitle).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 8) {
                    NavigationLink(value: RecipeRoute.search) {
                        Image(systemName: "magnifyingglass").familyCircle()
                    }
                    .accessibilityLabel("Caută o rețetă")
                    ProfileButton()
                }
            }
            Text(NotebookDate.today()).font(.subheadline.bold()).foregroundStyle(Theme.accent)
            Text("Ce gătim azi?").font(.ktTitle).accessibilityAddTraits(.isHeader)
            Text("Încă nu ai ales o rețetă pentru azi.").font(.ktBody).foregroundStyle(Theme.muted)
            NavigationLink(value: RecipeRoute.week) { Label("Deschide săptămâna", systemImage: "calendar") }
                .buttonStyle(EditorBigButtonStyle())
        }
        .foregroundStyle(Theme.text)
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
                    HStack(spacing: 6) {
                        ForEach(slides) { slide in
                            Capsule().fill(.white).frame(width: slide.id == (heroPage ?? slides.first?.id) ? 18 : 6, height: 6)
                        }
                    }
                    .padding(.bottom, FamilyLayout.overlap + 6)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func page(_ slide: HeroSlide?) -> some View {
        FamilyLead(palette: .kitchen, title: greeting, date: NotebookDate.today()) {
            if let r = slide?.recipe, r.hasPhoto {
                RecipePhoto(recipe: r, cornerRadius: 0)
            } else {
                Image(systemName: "fork.knife").font(.system(size: 76)).foregroundStyle(.white.opacity(0.24))
            }
        } tools: {
            NavigationLink(value: RecipeRoute.search) {
                Image(systemName: "magnifyingglass").familyCircle()
            }.accessibilityLabel("Caută o rețetă")
            ProfileButton()
        } detail: {
            if let slide {
                let r = slide.recipe
                FamilyLayout.row(size) {
                    NavigationLink(value: RecipeRoute.recipe(r.id)) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(slide.eyebrow).font(.footnote.bold()).textCase(.uppercase)
                            Text(r.title).font(.ktTitle2)
                            if let note = r.stickyNote {
                                Text(note).font(.subheadline).lineLimit(size.isAccessibilitySize ? nil : 2)
                            } else if let servings = r.servings {
                                Label("\(servings) porții", systemImage: "person.2").font(.subheadline)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .recipeContextMenu(r)
                    .accessibilityHint("Deschide rețeta")
                    if r.steps.isEmpty {
                        NavigationLink(value: RecipeRoute.recipe(r.id)) {
                            Image(systemName: "arrow.up.right").familyCircle(size: 48)
                        }.accessibilityLabel("Citește rețeta, \(r.title)")
                    } else {
                        Button { kitchen.cook(r) } label: {
                            Image(systemName: "arrow.up.right").familyCircle(size: 48)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("\(slide.primary), \(r.title)")
                    }
                }
            } else {
                Text("Ce gătim azi?").font(.ktTitle2)
            }
        }
    }

    private func shortcuts(unplanned: Bool) -> some View {
        let tomorrow = RestOfWeek.nextDays().first
        let planned = tomorrow.map { day in store.entries(on: day).compactMap { store.recipe($0.recipeId) } } ?? []
        let pending = ShoppingMerge.rows(store.shopping.filter { !$0.checked })
        let planPreview = planned.isEmpty ? "Alege meniul de mâine" : "Mâine · " + RestOfWeek.dishes(planned)
        let shoppingPreview = Self.preview(pending)
        return VStack(spacing: 4) {
            if !unplanned {
                NavigationLink(value: RecipeRoute.week) {
                    FamilyShortcut(icon: "calendar", title: "Săptămâna mea",
                                   subtitle: Self.preview(planPreview, state: store.planState))
                }
                Divider()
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
                FamilyLayout.row(size) {
                    Text("Rețete favorite").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    NavigationLink("Toate", value: RecipeRoute.category(RecipeListView.favorites))
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Toate rețetele favorite")
                }
                RecipeGrid(recipes: Array(favorites.prefix(2)))
            }
        }
        let excluded = Set(favorites.prefix(2).map(\.id))
        let recent = store.recent.filter { !excluded.contains($0.id) }
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Adăugate recent").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                RecipeGrid(recipes: Array(recent.prefix(4)))
            }
        }
    }

    // MARK: Categories

    @ViewBuilder private var categories: some View {
        if !store.categories.isEmpty {
            NotebookGroup(title: "Caietul tău") {
                ForEach(Array(store.categories.enumerated()), id: \.element.name) { i, group in
                    if i > 0 { NotebookDivider(inset: 68) }
                    NavigationLink(value: RecipeRoute.category(group.name)) {
                        HStack(spacing: 12) {
                            if let first = group.recipes.first {
                                RecipePhoto(recipe: first, cornerRadius: 8).frame(width: 40, height: 40)
                            }
                            Text(group.name).font(.ktBody).foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(group.recipes.count)").font(.ktCallout).foregroundStyle(Theme.muted).monospacedDigit()
                            RowChevron()
                        }
                        .padding(.horizontal, 12)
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
                .frame(minHeight: 50)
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
            .frame(minHeight: 50)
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

/// Nothing planned today: three dishes from the notebook, each with "+ Azi".
private struct TodayIdeasGroup: View {
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @State private var round = 0

    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let list = TodayIdeas.ideas(store.recipes, logs: store.logsById, exclude: store.plannedThisWeek, round: round)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FamilyLayout.row(size) {
                    Text("Idei pentru azi").font(.ktTitle2).accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button { round += 1 } label: {
                        Label("Alte idei", systemImage: "arrow.clockwise")
                            .font(.subheadline.bold()).frame(minHeight: 44)
                    }
                    .foregroundStyle(Theme.accent)
                }
                LazyVGrid(columns: FamilyLayout.columns(size), alignment: .leading, spacing: 16) {
                    ForEach(list) { idea in
                        VStack(alignment: .leading, spacing: 4) {
                            RecipeGridCard(recipe: idea.recipe)
                            Text(idea.why).font(.ktFootnote).foregroundStyle(Theme.muted)
                            Button {
                                Task {
                                    if await store.planRecipe(idea.recipe, on: Date()) {
                                        kitchen.say("\(idea.recipe.title) e în meniul de azi")
                                    } else {
                                        kitchen.say("Nu am putut salva meniul de azi. Încearcă din nou.")
                                    }
                                }
                            } label: {
                                Label("Adaugă azi", systemImage: "plus.circle")
                                    .font(.subheadline.bold()).frame(minHeight: 44)
                            }
                            .accessibilityLabel("Pune \(idea.recipe.title) în meniul de azi")
                        }
                    }
                }
            }
        }
    }
}
