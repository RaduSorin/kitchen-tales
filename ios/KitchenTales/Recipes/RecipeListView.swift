import SwiftUI

/// The Rețete tab: "Rețetele mele" with its own navigation stack.
struct RecipesTabRoot: View {
    @Environment(KitchenModel.self) private var kitchen

    var body: some View {
        @Bindable var kitchen = kitchen
        NavigationStack(path: $kitchen.recipePath) {
            RecipeListView()
                .recipeDestinations()
        }
        .recipeZoomSpace()
        .tabBarForPages()
    }
}

/// How "Rețetele mele" shows the recipes (the web's views, remembered on the phone).
enum RecipeListMode: String, CaseIterable {
    case list, grid, magazine, rows
    var label: String { switch self { case .list: "Listă"; case .grid: "Grilă"; case .magazine: "Revistă"; case .rows: "Categorii" } }
    var symbol: String {
        switch self {
        case .list: "list.bullet"
        case .grid: "square.grid.2x2"
        case .magazine: "rectangle.portrait.bottomhalf.inset.filled"
        case .rows: "square.grid.3x2"
        }
    }
}

enum RecipeSort: String, CaseIterable {
    case az, new, fast, cooked
    var label: String { switch self { case .az: "Alfabetic"; case .new: "Cele mai noi"; case .fast: "Cele mai rapide"; case .cooked: "Gătite des" } }
}

/// Persist the selected presentation and order independently of temporary filters.
struct RecipeListView: View {
    var category: String?
    @Environment(RecipeStore.self) private var store
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var chosen: String?
    @State private var showsNew = false
    @State private var opened: String?
    @State private var editing: Recipe?
    @AppStorage("kt-recipes-view") private var mode: RecipeListMode = .grid
    @AppStorage("kt-recipes-sort") private var sort: RecipeSort = .az

    /// The "Favorite" tab's value (no real category can have it).
    static let favorites = "\u{0}fav"
    static let quick = "\u{0}quick"

    static func isQuick(_ minutes: Int?) -> Bool {
        guard let minutes else { return false }
        return (1...30).contains(minutes)
    }

    init(category: String? = nil) {
        self.category = category
        _chosen = State(initialValue: category)
    }

    private var shown: [Recipe] {
        let base = store.search(query, category: chosen == Self.favorites || chosen == Self.quick ? nil : chosen)
            .filter { chosen != Self.quick || Self.isQuick($0.minutes) }
            .filter { chosen != Self.favorites || store.isFavorite($0.id) }
        let cooked = Dictionary(uniqueKeysWithValues: store.recipes.map { ($0.id, store.log($0.id)?.cooked.count ?? 0) })
        let byTitle: (Recipe, Recipe) -> Bool = { $0.title.compare($1.title, locale: Locale(identifier: "ro")) == .orderedAscending }
        return base.sorted { a, b in
            switch sort {
            case .az: return byTitle(a, b)
            case .new: return (a.createdAt ?? "") != (b.createdAt ?? "") ? (a.createdAt ?? "") > (b.createdAt ?? "") : byTitle(a, b)
            case .fast: return (a.minutes ?? 9999) != (b.minutes ?? 9999) ? (a.minutes ?? 9999) < (b.minutes ?? 9999) : byTitle(a, b)
            case .cooked: return cooked[a.id] != cooked[b.id] ? (cooked[a.id] ?? 0) > (cooked[b.id] ?? 0) : byTitle(a, b)
            }
        }
    }

    private var anyFavorite: Bool { store.recipes.contains { store.isFavorite($0.id) } }
    private var categories: [String] {
        Array(Set(store.recipes.map(\.category).filter { !$0.isEmpty })).sorted { $0.compare($1, locale: Locale(identifier: "ro")) == .orderedAscending }
    }

    var body: some View {
        let list = shown
        let rowsMode = mode == .rows && query.isEmpty && chosen == nil && category == nil
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                FamilyLoadNotice(state: store.recipeState, subject: "rețetele") { await store.refresh() }
                if category == nil && mode != .rows {
                    tabs
                    collectionHeader
                }
                if mode == .rows, chosen != nil, category == nil {
                    Button { chosen = nil } label: {
                        Label("Toate categoriile", systemImage: "chevron.left").font(.ktBodyEmphasis).foregroundStyle(Theme.accent)
                    }
                    .padding(.vertical, 8)
                }
                Group {
                    if list.isEmpty { if store.recipeState.canDisplay { empty } }
                    else if rowsMode { rows(list) }
                    else {
                        switch mode {
                        case .list:
                            LazyVStack(spacing: 0) {
                                ForEach(list) { r in link(r, "row") { RecipeRow(recipe: r) } }
                            }
                        case .magazine:
                            LazyVStack(spacing: 24) {
                                ForEach(list) { r in RecipeMagazineCard(recipe: r) }
                            }
                        default:
                            RecipeGrid(recipes: list, place: "grid-" + (category ?? ""))
                        }
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .paperGround()
        .refreshable { await store.refresh() }
        .navigationTitle(category == Self.favorites ? "Favorite" : (category ?? "Rețete"))
        .navigationBarTitleDisplayMode(.large)
        .modifier(SearchInside(query: $query, prompt: Self.searchPrompt(store.recipes.count), shows: category != nil))
        .toolbar { toolbar }
        .fullScreenCover(isPresented: $showsNew) {
            RecipeEditorScreen(recipe: nil, server: store.server) { saved in
                showsNew = false
                if let saved { opened = saved.id }
            }
        }
        .fullScreenCover(item: $editing) { r in
            RecipeEditorScreen(recipe: r, server: store.server) { _ in editing = nil }
        }
        .navigationDestination(item: $opened) { RecipeDetailView(recipeId: $0) }
        .task {
            guard category == nil, let screen = LaunchOptions.screen else { return }
            guard screen.hasPrefix("editor-") else { return }
            if DemoEditor.editingScreens.contains(screen) { editing = store.recipe("r1") } else { showsNew = true }
        }
    }

    /// `place` tells apart the photos of a dish shown more than once on this page.
    private func link<Label: View>(_ r: Recipe, _ place: String, @ViewBuilder _ label: () -> Label) -> some View {
        let key = place + "-" + (category ?? "") + "-" + r.id
        return NavigationLink(value: RecipeRoute.recipe(r.id, from: key)) { label().environment(\.zoomKey, key) }
            .buttonStyle(.plain)
            .recipeContextMenu(r)
    }

    // MARK: Bar

    /// "Caută în 42 de rețete".
    static func searchPrompt(_ n: Int) -> String {
        n < 2 ? "Caută o rețetă" : n < 20 ? "Caută în \(n) rețete" : "Caută în \(n) de rețete"
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Picker("Vizualizare", selection: $mode) {
                    ForEach(RecipeListMode.allCases, id: \.self) { m in Label(m.label, systemImage: m.symbol).tag(m) }
                }
                if mode == .rows || category != nil {
                    Picker("Ordine", selection: $sort) {
                        ForEach(RecipeSort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }.pickerStyle(.menu)
                }
            } label: { Image(systemName: mode.symbol) }
            .accessibilityLabel("Vizualizare: \(mode.label)")
            .onChange(of: mode) { chosen = category }
        }
        if category == nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsNew = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Rețetă nouă")
            }
        }
    }

    private var tabs: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                tab("Toate", nil)
                tab("Favorite", Self.favorites)
                tab("Rapide", Self.quick)
                ForEach(categories, id: \.self) { tab($0, $0) }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func tab(_ title: String, _ value: String?) -> some View {
        FamilyFilter(title: title, selected: chosen == value) {
            Haptics.select()
            // The dishes that stay move to their new places.
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.34)) { chosen = value }
        }
        .accessibilityHint(value == Self.quick ? "Cel mult 30 de minute" : "")
    }

    private var collectionHeader: some View {
        FamilyHeading(title: "Din colecția mea") {
            Menu {
                Picker("Ordine", selection: $sort) {
                    ForEach(RecipeSort.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            } label: {
                Label("Sortează", systemImage: "arrow.up.arrow.down").font(.subheadline)
                    .frame(minHeight: 44)
            }.accessibilityValue(sort.label)
        }
        .padding(.top, 8)
    }

    // MARK: Categorii

    private func rows(_ list: [Recipe]) -> some View {
        let days = Set(RecipeText.weekDays(of: Date()).map { RecipeText.dayKey($0) })
        var seen = Set<String>()
        let week = store.plan.filter { days.contains($0.day) }.sorted { $0.day < $1.day }
            .compactMap { e in store.recipe(e.recipeId) }.filter { seen.insert($0.id).inserted }
        return VStack(alignment: .leading, spacing: FamilyLayout.section) {
            if anyFavorite { row("Favorite", list.filter { store.isFavorite($0.id) }, more: Self.favorites) }
            if !week.isEmpty { row("Săptămâna asta", week, more: nil) }
            ForEach(categories + [""], id: \.self) { c in
                let xs = list.filter { $0.category == c }
                if !xs.isEmpty { row(c.isEmpty ? "Fără categorie" : c, xs, more: c.isEmpty ? nil : c) }
            }
        }
    }

    private func row(_ title: String, _ xs: [Recipe], more: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FamilyHeading(title: title) {
                if let more {
                    Button { chosen = more } label: {
                        HStack(spacing: 4) {
                            Text("\(xs.count)").monospacedDigit()
                            Image(systemName: "chevron.right").font(.footnote.bold())
                        }
                        .frame(minWidth: FamilyLayout.target, minHeight: FamilyLayout.target)
                    }
                    .accessibilityLabel("Toate rețetele din \(title)")
                    .accessibilityValue(xs.count.ro("rețetă", "rețete"))
                }
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: FamilyLayout.gap) {
                    ForEach(xs) { recipe in
                        link(recipe, title) {
                            RecipeTile(recipe: recipe)
                                .containerRelativeFrame(.horizontal) { [size] width, _ in
                                    FamilyLayout.tileWidth(in: width, size: size)
                                }
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private var empty: some View {
        if query.isEmpty && chosen == Self.favorites {
            EmptyStateView(symbol: "heart", title: "Nicio rețetă favorită", message: "Apasă pe inimă pentru a salva o rețetă aici.")
        } else if query.isEmpty && chosen == Self.quick {
            EmptyStateView(symbol: "clock", title: "Nicio rețetă rapidă", message: "Aici apar rețetele de cel mult 30 de minute.")
        } else {
            EmptyStateView(symbol: "magnifyingglass", title: query.isEmpty ? "Nicio rețetă aici" : "Nimic găsit",
                           message: query.isEmpty ? "Adaugă una cu +." : "Nicio rețetă nu se potrivește cu „\(query)”.")
                .padding(.top, 40)
        }
    }
}

/// The search field of a category or of Favorite. All recipes are searched from the Caută tab.
private struct SearchInside: ViewModifier {
    @Binding var query: String
    let prompt: String
    let shows: Bool

    func body(content: Content) -> some View {
        if shows {
            content.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        } else {
            content
        }
    }
}

struct RecipeGrid: View {
    let recipes: [Recipe]
    /// Names these photos for the zoom, unique in the navigation stack.
    let place: String
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        LazyVGrid(columns: FamilyLayout.columns(size), alignment: .leading, spacing: 24) {
            ForEach(recipes) { recipe in
                RecipeGridCard(recipe: recipe, place: place)
            }
        }
    }
}

struct RecipeGridCard: View {
    let recipe: Recipe
    let place: String
    @Environment(RecipeStore.self) private var store
    @State private var saving = false

    var body: some View {
        let favorite = store.isFavorite(recipe.id)
        let key = place + "-" + recipe.id
        ZStack(alignment: .topTrailing) {
            NavigationLink(value: RecipeRoute.recipe(recipe.id, from: key)) {
                RecipeTile(recipe: recipe).environment(\.zoomKey, key)
            }
            .buttonStyle(PressableStyle())
            .recipeContextMenu(recipe)
            Button {
                saving = true
                Task {
                    await store.toggleFavorite(recipe.id)
                    saving = false
                }
            } label: {
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .recipeCornerCircle(favorite ? 0x984425 : 0x402619)
            }
            .padding(4)
            .buttonStyle(PressableStyle())
            .disabled(saving)
            .accessibilityLabel((favorite ? "Scoate din favorite, " : "Adaugă la favorite, ") + recipe.title)
            .sensoryFeedback(.selection, trigger: favorite)
        }
    }
}

extension View {
    /// The small ivory circle in the corner of a recipe photo (heart, plus), with a 44 pt target.
    func recipeCornerCircle(_ ink: UInt32 = 0x402619) -> some View {
        self.font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Color(hex: ink))
            .frame(width: 36, height: 36)
            .background(FamilyPalette.coverIvory, in: Circle())
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

/// A recipe photo with its name (at most two lines) and, when known, the cooking time.
struct RecipeTile: View {
    let recipe: Recipe
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear.aspectRatio(1.15, contentMode: .fit)
                .overlay { RecipePhoto(recipe: recipe, cornerRadius: Theme.Radius.card) }
                .zoomPicture(cornerRadius: Theme.Radius.card)
            Text(recipe.title)
                .font(.system(.headline, weight: .bold))
                .foregroundStyle(Theme.text)
                .lineLimit(size.isAccessibilitySize ? nil : 2)
                .multilineTextAlignment(.leading)
            if let time = Self.time(recipe) {
                HStack(spacing: 4) {
                    Image(systemName: "clock").accessibilityHidden(true)
                    Text(time)
                }
                .font(.subheadline).foregroundStyle(Theme.text)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "1 h 30", or nil for a recipe without a time.
    static func time(_ r: Recipe) -> String? {
        guard let minutes = r.minutes, minutes > 0 else { return nil }
        return RecipeText.formatMinutes(minutes)
    }
}

/// One reading target for the photograph and title, followed by separate actions.
struct RecipeMagazineCard: View {
    let recipe: Recipe
    @Environment(RecipeStore.self) private var store
    @Environment(KitchenModel.self) private var kitchen
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let key = "magazine-" + recipe.id
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: RecipeRoute.recipe(recipe.id, from: key)) {
                VStack(alignment: .leading, spacing: 8) {
                    Color.clear.aspectRatio(1.6, contentMode: .fit)
                        .overlay { RecipePhoto(recipe: recipe, cornerRadius: Theme.Radius.card) }
                        .recipeZoomSource(key, cornerRadius: Theme.Radius.card)
                        .softShadow()
                        .padding(.bottom, 4)
                    if !recipe.category.isEmpty {
                        Text(recipe.category).font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    Text(recipe.title).font(.ktTitle2).foregroundStyle(Theme.text)
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(PressableStyle())
            .recipeContextMenu(recipe)
            .accessibilityHint("Deschide rețeta")
            .accessibilityIdentifier("magazine.recipe." + recipe.id)
            FamilyLayout.row(size) {
                let meta = [recipe.minutes.map(RecipeText.formatMinutes), recipe.servings.map { $0.ro("porție", "porții") }]
                    .compactMap { $0 }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.ktFootnote).foregroundStyle(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                actions
            }
        }
    }

    private var actions: some View {
        HStack(spacing: FamilyLayout.gap) {
            PlanDayMenu(recipe: recipe) { round("calendar") }
                .accessibilityLabel("Pune \(recipe.title) în săptămână")
            if !recipe.ingredients.isEmpty {
                Button {
                    Task {
                        let n = await store.addToShopping(recipe, servings: recipe.servings)
                        kitchen.say(n.map { $0 > 0 ? "Am pus \($0) \($0 == 1 ? "ingredient" : "ingrediente") în listă" : "Sunt deja în listă" } ?? "Nu am putut pune în listă.")
                    }
                } label: { round("basket") }
                .accessibilityLabel("Pune ingredientele pentru \(recipe.title) în listă")
            }
        }
    }

    private func round(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Theme.surface2))
    }
}

/// A row: the photo, the title and "Ciorbe și supe · 1 h 30 · 4 porții".
struct RecipeRow: View {
    let recipe: Recipe
    @Environment(\.dynamicTypeSize) private var size
    @Environment(RecipeStore.self) private var store

    var body: some View {
        HStack(spacing: 16) {
            if !size.isAccessibilitySize {
                RecipePhoto(recipe: recipe, cornerRadius: 12)
                    .frame(width: 64, height: 64)
                    .zoomPicture(cornerRadius: 12)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(recipe.title)
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(size.isAccessibilitySize ? nil : 2)
                    if store.isFavorite(recipe.id) {
                        Image(systemName: "heart.fill").font(.footnote).foregroundStyle(Theme.accent)
                            .accessibilityLabel("Favorită")
                    }
                }
                Text(detail)
                    .font(.ktFootnote)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(size.isAccessibilitySize ? nil : 1)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.muted.opacity(0.6))
        }
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.border).frame(height: 0.5).padding(.leading, size.isAccessibilitySize ? 0 : 80)
        }
        .contentShape(Rectangle())
    }

    private var detail: String {
        var parts: [String] = []
        if !recipe.mine, let name = recipe.spaceName { parts.append("De la \(name)") }
        if !recipe.category.isEmpty { parts.append(recipe.category) }
        if let m = recipe.minutes { parts.append(RecipeText.formatMinutes(m)) }
        if let s = recipe.servings { parts.append(s.ro("porție", "porții")) }
        return parts.joined(separator: " · ")
    }
}
