import SwiftUI

/// Start in the current section. Only adults reach this cross-library search.
struct SearchView: View {
    enum Scope: String, CaseIterable {
        case recipes = "Rețete", stories = "Povești", all = "Toate"
    }
    @State private var scope: Scope

    init(scope: Scope = .recipes) {
        _scope = State(initialValue: scope)
    }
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
        let recipes = words && scope != .stories ? store.search(query, category: nil).sorted { $0.title.compare($1.title, locale: Locale(identifier: "ro")) == .orderedAscending } : []
        let found = words && scope != .recipes ? stories.stories.filter { RecipeText.matches($0.title, query: query) } : []
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                FamilySections(palette: palette, items: Scope.allCases, selection: scope, label: { $0.rawValue }) {
                    scope = $0
                }
                .padding(.top, 12)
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
                    if !recipes.isEmpty {
                        heading(recipes.count.ro("rețetă", "rețete"))
                        LazyVStack(spacing: 0) {
                            ForEach(recipes) { r in
                                NavigationLink(value: RecipeRoute.recipe(r.id)) { RecipeRow(recipe: r) }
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
                if scope != .stories {
                    Button { focused = false; fridge = true } label: {
                        FamilyShortcut(icon: "sparkles", title: "Ce pot găti?", subtitle: "Idei cu ce ai în frigider")
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, FamilyLayout.section)
                }
            }
            .padding(.horizontal, FamilyLayout.gutter)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .background { FamilyPaper(palette: palette).ignoresSafeArea() }
        .tint(palette.accent)
        .navigationTitle("Caută")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: scope == .stories ? "Titlul poveștii" : scope == .recipes ? "Rețetă sau ingredient" : "Rețetă, ingredient sau poveste")
        .searchFocused($focused)
        .onAppear {
            if !didFocus && LaunchOptions.screen == nil { focused = true }
            didFocus = true
        }
        .fullScreenCover(isPresented: $fridge) {
            RecipeEditorScreen(recipe: nil, server: store.server, startMode: .ai) { _ in fridge = false }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.ktTitle2).foregroundStyle(palette.ink)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, FamilyLayout.section).padding(.bottom, 10)
    }
}
