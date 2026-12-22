import SwiftUI

/// "Caută", like the web: one search for everything, recipes by name, category or ingredient,
/// and stories by title. Empty, it shows the categories and "Nu știi ce să gătești?".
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
    @Environment(StoryPlayer.self) private var player
    @State private var query = LaunchOptions.screen == "search-results" ? "cartofi" : ""
    @State private var fridge = false
    @FocusState private var focused: Bool

    private var words: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let recipes = words && scope != .stories ? store.search(query, category: nil).sorted { $0.title.compare($1.title, locale: Locale(identifier: "ro")) == .orderedAscending } : []
        let found = words && scope != .recipes ? stories.stories.filter { RecipeText.matches($0.title, query: query) } : []
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Picker("Caută în", selection: $scope) {
                    ForEach(Scope.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 12)
                if !words && scope == .stories {
                    EmptyStateView(symbol: "headphones", title: "Caută o poveste", message: "Scrie câteva cuvinte din titlu.")
                } else if !words {
                    if !store.categoryNames.isEmpty {
                        heading("Categorii")
                        WrapLayout(spacing: 8) {
                            ForEach(store.categoryNames.sorted { $0.compare($1, locale: Locale(identifier: "ro")) == .orderedAscending }, id: \.self) { c in
                                Button { query = c } label: {
                                    Text(c)
                                        .font(.system(.callout))
                                        .foregroundStyle(Theme.text)
                                        .padding(.horizontal, 14).frame(minHeight: 44)
                                        .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.14)))
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                    }
                    Button { fridge = true } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Nu știi ce să gătești?").font(.ktBodyEmphasis).foregroundStyle(Theme.text)
                                Text("Spune ce ai în frigider și primești idei de rețete").font(.ktFootnote).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent)
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.ink.opacity(0.07)))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 22)
                } else if recipes.isEmpty && found.isEmpty {
                    Text("Nimic nu se potrivește cu „\(query)”.")
                        .font(.ktCallout).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity).padding(.top, 40)
                } else {
                    if !recipes.isEmpty {
                        heading("Rețete", count: recipes.count)
                        LazyVStack(spacing: 0) {
                            ForEach(recipes) { r in
                                NavigationLink(value: RecipeRoute.recipe(r.id)) { RecipeRow(recipe: r) }
                                    .buttonStyle(.plain)
                                    .recipeContextMenu(r)
                            }
                        }
                    }
                    if !found.isEmpty {
                        heading("Povești", count: found.count)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                            ForEach(found) { s in
                                Button { Task { await player.play(s, queue: found, store: stories) } } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        StoryCover(story: s, cornerRadius: 16).aspectRatio(1, contentMode: .fit)
                                        Text(s.title).font(.system(.subheadline, weight: .semibold))
                                            .foregroundStyle(Theme.text).lineLimit(2).multilineTextAlignment(.leading)
                                    }
                                }
                                .buttonStyle(PressableStyle())
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .background { FamilyPaper(palette: scope == .stories ? .stories : .kitchen).ignoresSafeArea() }
        .navigationTitle("Caută")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: scope == .stories ? "Titlul poveștii" : scope == .recipes ? "Rețetă sau ingredient" : "Rețetă, ingredient sau poveste")
        .searchFocused($focused)
        .onAppear { if LaunchOptions.screen == nil { focused = true } }
        .fullScreenCover(isPresented: $fridge) {
            RecipeEditorScreen(recipe: nil, server: store.server, startMode: .ai) { _ in fridge = false }
        }
    }

    private func heading(_ title: String, count: Int? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.ktTitle2).foregroundStyle(Theme.text)
            if let count { Text("\(count)").font(.ktFootnote).foregroundStyle(Theme.muted) }
        }
        .padding(.top, 24).padding(.bottom, 10)
    }
}
