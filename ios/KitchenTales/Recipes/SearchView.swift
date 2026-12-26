import SwiftUI

/// The Caută tab: one search for both sides, starting with the side it was opened from.
struct SearchTabRoot: View {
    @Environment(AreaModel.self) private var area

    var body: some View {
        NavigationStack {
            SearchView(scope: SearchView.Scope(area.current))
                .recipeDestinations()
                .storyDetailDestination()
        }
        .recipeZoomSpace()
        // No `tabBarForPages`: the search field lives in the tab bar, and hiding it for a recipe made
        // the field jump on the way back.
    }
}

/// Only adults reach this cross-library search.
struct SearchView: View {
    enum Scope: String, CaseIterable {
        case recipes = "Rețete", stories = "Povești", all = "Toate"

        init(_ area: AppArea) { self = area == .stories ? .stories : .recipes }
    }
    @State private var scope: Scope

    init(scope: Scope = .recipes) {
        _scope = State(initialValue: scope)
    }
    @Environment(AreaModel.self) private var area
    @Environment(RecipeStore.self) private var store
    @Environment(StoryStore.self) private var stories
    @State private var query = LaunchOptions.screen == "search-results" ? "cartofi" : ""
    @State private var fridge = false
    @FocusState private var focused: Bool
    @State private var didFocus = false
    private var palette: FamilyPalette { scope == .stories ? .stories : .kitchen }
    private var words: Bool { !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var complete: Bool {
        (scope == .stories || store.recipeState == .ready) && (scope == .recipes || stories.storyState == .ready)
    }

    var body: some View {
        let recipes = foundRecipes
        let found = foundStories
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                FamilySections(palette: palette, items: Scope.allCases, selection: scope, label: { $0.rawValue }) {
                    scope = $0
                }
                .padding(.top, 16)
                if scope != .stories {
                    FamilyLoadNotice(state: store.recipeState, subject: "rețetele") { await store.refresh() }
                }
                if scope != .recipes {
                    FamilyLoadNotice(state: stories.storyState, subject: "poveștile", palette: .stories) { await stories.refresh() }
                }
                if !words && scope == .stories && stories.storyState.canDisplay {
                    EmptyStateView(symbol: "headphones", title: "Caută o poveste", message: "Scrie câteva cuvinte din titlu.", palette: .stories)
                } else if !words && scope != .stories {
                    if !store.categoryNames.isEmpty {
                        heading("Categorii")
                        WrapLayout(spacing: 8) {
                            ForEach(store.categoryNames.sorted { $0.compare($1, locale: Locale(identifier: "ro")) == .orderedAscending }, id: \.self) { c in
                                FamilyFilter(title: c, selected: false) { query = c; focused = false }
                            }
                        }
                    }
                } else if words && recipes.isEmpty && found.isEmpty && complete {
                    Text("Nimic nu se potrivește cu „\(query)”.")
                        .font(.ktCallout).foregroundStyle(palette.muted)
                        .frame(maxWidth: .infinity).padding(.top, 40)
                } else {
                    results(recipes, found)
                }
                if scope != .stories {
                    Button { focused = false; fridge = true } label: {
                        FamilyShortcut(icon: "sparkles", title: "Ce pot găti?", subtitle: "Idei cu ce ai în frigider")
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, FamilyLayout.section)
                }
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .paperGround(palette)
        .tint(palette.accent)
        .navigationTitle("Caută")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: prompt)
        .searchFocused($focused)
        .onAppear {
            // iOS 26 does this itself (`tabViewSearchActivation`).
            if #unavailable(iOS 26.0), !didFocus, LaunchOptions.screen == nil { focused = true }
            didFocus = true
        }
        .onChange(of: area.current) { _, now in scope = Scope(now) }
        .fullScreenCover(isPresented: $fridge) {
            RecipeEditorScreen(recipe: nil, server: store.server, startMode: .ai) { _ in fridge = false }
        }
    }

    private var foundRecipes: [Recipe] {
        guard words, scope != .stories else { return [] }
        let romanian = Locale(identifier: "ro")
        return store.search(query, category: nil).sorted { $0.title.compare($1.title, locale: romanian) == .orderedAscending }
    }

    private var foundStories: [Story] {
        guard words, scope != .recipes else { return [] }
        return stories.stories.filter { RecipeText.matches($0.title, query: query) }
    }

    private var prompt: String {
        switch scope {
        case .recipes: "Rețetă sau ingredient"
        case .stories: "Titlul poveștii"
        case .all: "Rețetă, ingredient sau poveste"
        }
    }

    @ViewBuilder private func results(_ recipes: [Recipe], _ found: [Story]) -> some View {
        if !recipes.isEmpty {
            heading(recipes.count.ro("rețetă", "rețete"))
            LazyVStack(spacing: 0) {
                ForEach(recipes) { r in
                    NavigationLink(value: RecipeRoute.recipe(r.id, from: "search-" + r.id)) {
                        RecipeRow(recipe: r).environment(\.zoomKey, "search-" + r.id)
                    }
                        .buttonStyle(.plain)
                        .recipeContextMenu(r)
                }
            }
        }
        if !found.isEmpty {
            heading(found.count.ro("poveste", "povești"))
            LazyVStack(spacing: 0) {
                ForEach(found) { story in
                    StoryRow(story: story, queue: found)
                    Divider()
                }
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.ktTitle2).foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, FamilyLayout.section).padding(.bottom, 8)
    }
}
