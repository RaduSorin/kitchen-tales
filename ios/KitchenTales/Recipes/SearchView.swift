import SwiftUI

/// "Caută" on the recipes side: recipes by name, category or ingredient. Empty, it shows the categories and "Nu știi ce să gătești?".
struct SearchView: View {
    /// Shown as the search tab rather than pushed from Acasă.
    var inTab = false
    @Environment(RecipeStore.self) private var store
    @State private var query = LaunchOptions.screen == "search-results" ? "cartofi" : ""
    @State private var fridge = false
    @FocusState private var focused: Bool

    private var words: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        let recipes = words ? store.search(query, category: nil).sorted { $0.title.compare($1.title, locale: Locale(identifier: "ro")) == .orderedAscending } : []
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !words {
                    if !store.categoryNames.isEmpty {
                        heading("Categorii")
                        WrapLayout(spacing: 8) {
                            ForEach(store.categoryNames.sorted { $0.compare($1, locale: Locale(identifier: "ro")) == .orderedAscending }, id: \.self) { c in
                                NavigationLink(value: RecipeRoute.category(c)) {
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
                                Text("Nu știi ce să gătești?").font(.ktTitle3).foregroundStyle(Theme.text)
                                Text("Spune ce ai în frigider și primești idei de rețete").font(.ktFootnote).foregroundStyle(Theme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.accent)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surface2))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 22)
                } else if recipes.isEmpty {
                    Text("Nimic nu se potrivește cu „\(query)”.")
                        .font(.ktCallout).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity).padding(.top, 40)
                } else {
                    heading("Rețete", count: recipes.count)
                    LazyVStack(spacing: 0) {
                        ForEach(recipes) { r in
                            NavigationLink(value: RecipeRoute.recipe(r.id)) { RecipeRow(recipe: r) }
                                .buttonStyle(.plain)
                                .recipeContextMenu(r)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.immediately)
        .ktKitchenBackground()
        .navigationTitle("Caută")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rețetă sau ingredient")
        .searchFocused($focused)
        .onAppear { if LaunchOptions.screen == nil { focused = true } }
        .fullScreenCover(isPresented: $fridge) {
            RecipeEditorScreen(recipe: nil, server: store.server, startMode: .ai) { _ in fridge = false }
        }
    }

    private func heading(_ title: String, count: Int? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title).font(.system(.title2, design: .serif, weight: .semibold)).foregroundStyle(Theme.text)
            if let count { Text("\(count)").font(.ktFootnote).foregroundStyle(Theme.muted) }
        }
        .padding(.top, 24).padding(.bottom, 10)
    }
}
